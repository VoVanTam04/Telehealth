import {
  Injectable, BadRequestException, NotFoundException, Logger,
} from '@nestjs/common';
import { Cron, CronExpression } from '@nestjs/schedule';
import { InjectRepository } from '@nestjs/typeorm';
import { Repository, In, Between, MoreThan } from 'typeorm';
import { Appointment } from './appointment.entity';
import { UsersService } from '../user/users.service';
import { MailService } from '../mail/mail.service';
import { RealtimeGateway } from '../realtime/realtime.gateway';
import { FcmService } from '../notifications/fcm.service';
import { getDatabase } from 'firebase-admin/database';
import { ensureFirebaseAdmin } from '../core/firebase-admin';
import { CreateAppointmentDto } from './dto/create-appointment.dto';
import { UpdateStatusDto } from './dto/update-status.dto';
import { ListPendingQueryDto } from './dto/list-pending.query.dto';
import { ListHistoryQueryDto } from './dto/list-history.query.dto';
import { ApproveAppointmentDto } from './dto/approve-appointment.dto';
import { RejectAppointmentDto } from './dto/reject-appointment.dto';

// Bank map (giữ nguyên)
const BANK_BIN: Record<string, string> = {
  vietcombank: '970436',
  bidv: '970418',
  vietinbank: '970415',
  agribank: '970405',
  techcombank: '970407',
  sacombank: '970403',
  tpbank: '970423',
  mbbank: '970422',
  vpbank: '970432',
  acb: '970416',
  hdbank: '970437',
  vib: '970441',
  ocb: '970448',
  seabank: '970440',
};

function normalizeBankKey(bank?: string | null) {
  return (bank ?? '')
    .toLowerCase()
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')
    .replace(/\s+/g, '');
}

@Injectable()
export class AppointmentsService {
  private readonly logger = new Logger(AppointmentsService.name);

  constructor(
    @InjectRepository(Appointment)
    private readonly repo: Repository<Appointment>,
    private readonly usersService: UsersService,
    private readonly mailService: MailService,
    private readonly rt: RealtimeGateway,
    private readonly fcm: FcmService,
  ) {}

  /** -------------------- Helpers: Mirror Realtime DB -------------------- */
  private async mirrorToPatient(appt: Appointment) {
  try {
    const patientId = Number(appt.patientId ?? 0);
    if (!patientId) return;
    ensureFirebaseAdmin();
    const db = getDatabase();
    const ref = db.ref(`rt/appts/patient/${patientId}/${appt.id}`);
    await ref.update({
      status: appt.status,
      paymentStatus: appt.paymentStatus ?? 'UNPAID',
      time: appt.appointmentTime ? new Date(appt.appointmentTime).getTime() : null,
      amount: appt.amount ?? null,
      doctorId: appt.doctorId ?? null,
      doctorComment: appt.doctorComment ?? null,
      rejectReason: appt.rejectReason ?? null,
    });
  } catch (err) {
    this.logger.warn(`mirrorToPatient failed for appt ${appt.id}: ${err}`);
  }
}

  private async removeMirrorFromPatient(appt: Appointment) {
  try {
    const patientId = Number(appt.patientId ?? 0);
    if (!patientId) return;
    ensureFirebaseAdmin(); // ✅ THÊM DÒNG NÀY
    const db = getDatabase();
    await db.ref(`rt/appts/patient/${patientId}/${appt.id}`).remove();
  } catch (err) {
    this.logger.warn(`removeMirrorFromPatient failed for appt ${appt.id}: ${err}`);
  }
}

  /** -------------------- CRUD cơ bản -------------------- */
  async findOne(id: number) {
    return this.repo.findOne({ where: { id } });
  }

  async remove(id: number) {
    const appt = await this.repo.findOne({ where: { id } });
    if (!appt) return { affected: 0 };
    await this.repo.remove(appt);
    await this.removeMirrorFromPatient(appt);
    return { affected: 1 };
  }

  /** -------------------- Create (save reason/symptoms/attachments) -------------------- */
  async create(dto: CreateAppointmentDto) {
    const at = new Date(dto.appointmentTime);
    const now = new Date();
    
    // Log để debug timezone issue
    console.log(`[CreateAppointment] Received appointmentTime: ${dto.appointmentTime}`);
    console.log(`[CreateAppointment] Parsed Date: ${at.toISOString()}`);
    console.log(`[CreateAppointment] Date milliseconds: ${at.getTime()}`);
    console.log(`[CreateAppointment] Current time: ${now.toISOString()}`);
    console.log(`[CreateAppointment] Current milliseconds: ${now.getTime()}`);
    console.log(`[CreateAppointment] Is in future: ${at.getTime() >= now.getTime()}`);
    
    // Kiểm tra hợp lệ: appointmentTime phải là tương lai
    // Cho phép buffer 1 phút để tránh lỗi do timezone hoặc clock skew
    const bufferMs = 60 * 1000; // 1 phút
    if (isNaN(at.getTime()) || at.getTime() < (now.getTime() - bufferMs)) {
      throw new BadRequestException(
        `appointmentTime must be in the future. Received: ${at.toISOString()}, Now: ${now.toISOString()}`
      );
    }

    const conflict = await this.repo.findOne({
      where: {
        doctorId: dto.doctorId,
        appointmentTime: at,
        status: In(['PENDING', 'CONFIRMED']),
      },
    });
    if (conflict) {
      throw new BadRequestException('This time slot is already booked');
    }

    const doctor = await this.usersService.findOne(dto.doctorId);
    if (!doctor) throw new NotFoundException('Doctor not found');
    if (!doctor.bank || !doctor.bankAccount) {
      throw new BadRequestException('Doctor has no bank info');
    }
    const amount = dto.amount ?? Number(doctor.fee ?? 0);

    const created = this.repo.create({
      patientId: dto.patientId,
      doctorId: dto.doctorId,
      appointmentTime: at,
      note: dto.note ?? null,
      reason: dto.reason ?? null,
      symptoms: dto.symptoms ?? null,
      attachments: dto.attachments ? JSON.stringify(dto.attachments) : null,
      status: 'PENDING',
      amount,
      doctorBank: doctor.bank,
      doctorBankAccount: doctor.bankAccount,
      rescheduleRequested: false,
    });
    const saved = await this.repo.save(created);

    this.rt.emitToDoctor(dto.doctorId, 'appointment.created', {
      id: saved.id,
      time: saved.appointmentTime,
      patientId: saved.patientId,
      doctorId: saved.doctorId,
      status: saved.status,
      amount: saved.amount,
      paymentStatus: saved.paymentStatus ?? 'UNPAID',
    });

    await this.mirrorToPatient(saved);

    try {
      const patient = dto.patientId ? await this.usersService.findOne(dto.patientId) : null;
      const vnTime = saved.appointmentTime
        ? new Date(saved.appointmentTime).toLocaleString('vi-VN', { hour12: false })
        : '';
      await this.fcm.sendToUser(
        Number(doctor.id),
        {
          title: 'Lịch hẹn mới',
          body: `Bệnh nhân ${patient?.name ?? 'khách hàng'} đặt lịch${vnTime ? ' lúc ' + vnTime : ''}.`,
        },
        {
          type: 'appointment_created',
          appointmentId: String(saved.id),
        },
      );
    } catch (e) { 
      this.logger.debug(`FCM notify doctor ${doctor.id} failed: ${e}`);
    }

    return saved;
  }

  /** -------------------- Danh sách của tôi -------------------- */
  async findMine(role: 'patient' | 'doctor', userId: number, status?: string) {
    const qb = this.repo
      .createQueryBuilder('a')
      .leftJoin('users', 'u', 'a.doctorId = u.id')
      .select([
        'a.id AS a_id',
        'a.patientId AS a_patientId',
        'a.doctorId AS a_doctorId',
        'a.appointmentTime AS a_appointmentTime',
        'a.reason AS a_reason',
        'a.symptoms AS a_symptoms',
        'a.note AS a_note',
        'a.attachments AS a_attachments',
        'a.amount AS a_amount',
        'a.paymentStatus AS a_paymentStatus',
        'a.paymentRef AS a_paymentRef',
        'a.status AS a_status',
        'a.createdAt AS a_createdAt',
        'a.updatedAt AS a_updatedAt',
        'a.cancelReason AS a_cancelReason',
        'a.rejectReason AS a_rejectReason',
        'a.triageId AS a_triageId',
        'a.doctorBank AS a_doctorBank',
        'a.doctorBankAccount AS a_doctorBankAccount',
        'a.doctorComment AS a_doctorComment',   // ✅ bạn đã select sẵn
        'u.name AS u_name',
        'u.specialty AS u_specialty',
        'u.city AS u_city',
        'u.fee AS u_fee',
        'u.bank AS u_bank',
        'u.bankAccount AS u_bankAccount',
      ]);

    if (role === 'patient') qb.where('a.patientId = :uid', { uid: userId });
    else if (role === 'doctor') qb.where('a.doctorId = :uid', { uid: userId });
    else throw new BadRequestException('role must be patient|doctor');

    if (status) qb.andWhere('a.status = :st', { st: status });
    qb.orderBy('a.appointmentTime', 'DESC');

    const raw = await qb.getRawMany<any>();

    return raw.map((r: any) => {
      const bank = (r.a_doctorBank ?? r.u_bank ?? '').toString().trim();
      const bankAccount = (r.a_doctorBankAccount ?? r.u_bankAccount ?? '')
        .toString().trim();
      const bankKey = normalizeBankKey(bank);
      const bankBin = BANK_BIN[bankKey] ?? null;

      return {
        id: r.a_id,
        patientId: r.a_patientId,
        doctorId: r.a_doctorId,
        appointmentTime: r.a_appointmentTime,
        reason: r.a_reason ?? null,
        symptoms: r.a_symptoms ?? null,
        note: r.a_note ?? null,
        attachments: r.a_attachments ? JSON.parse(r.a_attachments) : [],
        amount: r.a_amount ?? null,
        paymentStatus: r.a_paymentStatus ?? 'UNPAID',
        paymentRef: r.a_paymentRef ?? null,
        status: r.a_status,
        createdAt: r.a_createdAt ?? null,
        updatedAt: r.a_updatedAt ?? null,
        cancelReason: r.a_cancelReason ?? null,
        rejectReason: r.a_rejectReason ?? null,
        triageId: r.a_triageId ?? null,

        // ✅ TRẢ RA CHO FE
        doctorComment: r.a_doctorComment ?? null,

        doctorName: r.u_name ?? '',
        doctorSpecialty: r.u_specialty ?? '',
        doctorCity: r.u_city ?? '',
        doctorFee: Number(r.u_fee ?? 0),

        doctorBank: bank,
        doctorBankAccount: bankAccount,
        bankBin,
      };
    });
  }

  /** -------------------- Lịch sử khám (COMPLETED) với filter theo ngày -------------------- */
  async findHistory(role: 'patient' | 'doctor', userId: number, dto: ListHistoryQueryDto) {
    const qb = this.repo
      .createQueryBuilder('a')
      .leftJoin('users', 'doctor', 'a.doctorId = doctor.id')
      .leftJoin('users', 'patient', 'a.patientId = patient.id')
      .select([
        'a.id AS a_id',
        'a.patientId AS a_patientId',
        'a.doctorId AS a_doctorId',
        'a.appointmentTime AS a_appointmentTime',
        'a.reason AS a_reason',
        'a.symptoms AS a_symptoms',
        'a.note AS a_note',
        'a.attachments AS a_attachments',
        'a.amount AS a_amount',
        'a.paymentStatus AS a_paymentStatus',
        'a.paymentRef AS a_paymentRef',
        'a.status AS a_status',
        'a.createdAt AS a_createdAt',
        'a.updatedAt AS a_updatedAt',
        'a.cancelReason AS a_cancelReason',
        'a.rejectReason AS a_rejectReason',
        'a.triageId AS a_triageId',
        'a.doctorBank AS a_doctorBank',
        'a.doctorBankAccount AS a_doctorBankAccount',
        'a.doctorComment AS a_doctorComment',
        'a.realEndTime AS a_realEndTime',
        'doctor.name AS doctor_name',
        'doctor.specialty AS doctor_specialty',
        'doctor.city AS doctor_city',
        'doctor.fee AS doctor_fee',
        'doctor.bank AS doctor_bank',
        'doctor.bankAccount AS doctor_bankAccount',
        'doctor.avatar AS doctor_avatar',
        'patient.name AS patient_name',
        'patient.avatar AS patient_avatar',
      ]);

    if (role === 'patient') qb.where('a.patientId = :uid', { uid: userId });
    else if (role === 'doctor') qb.where('a.doctorId = :uid', { uid: userId });
    else throw new BadRequestException('role must be patient|doctor');

    // Chỉ lấy COMPLETED
    qb.andWhere('a.status = :st', { st: 'COMPLETED' });

    // Filter theo ngày
    if (dto.fromDate) {
      const fromDate = new Date(dto.fromDate);
      fromDate.setHours(0, 0, 0, 0);
      qb.andWhere('a.appointmentTime >= :fromDate', { fromDate });
    }
    if (dto.toDate) {
      const toDate = new Date(dto.toDate);
      toDate.setHours(23, 59, 59, 999);
      qb.andWhere('a.appointmentTime <= :toDate', { toDate });
    }

    // Phân trang
    const page = Math.max(1, Number(dto.page ?? 1));
    const limit = Math.max(1, Math.min(100, Number(dto.limit ?? 50)));
    const skip = (page - 1) * limit;

    qb.orderBy('a.appointmentTime', 'DESC');
    qb.skip(skip).take(limit);

    const [raw, total] = await Promise.all([
      qb.getRawMany<any>(),
      qb.getCount(),
    ]);

    const items = raw.map((r: any) => {
      const bank = (r.a_doctorBank ?? r.doctor_bank ?? '').toString().trim();
      const bankAccount = (r.a_doctorBankAccount ?? r.doctor_bankAccount ?? '')
        .toString().trim();
      const bankKey = normalizeBankKey(bank);
      const bankBin = BANK_BIN[bankKey] ?? null;

      return {
        id: r.a_id,
        patientId: r.a_patientId,
        doctorId: r.a_doctorId,
        appointmentTime: r.a_appointmentTime,
        reason: r.a_reason ?? null,
        symptoms: r.a_symptoms ?? null,
        note: r.a_note ?? null,
        attachments: r.a_attachments ? JSON.parse(r.a_attachments) : [],
        amount: r.a_amount ?? null,
        paymentStatus: r.a_paymentStatus ?? 'UNPAID',
        paymentRef: r.a_paymentRef ?? null,
        status: r.a_status,
        createdAt: r.a_createdAt ?? null,
        updatedAt: r.a_updatedAt ?? null,
        cancelReason: r.a_cancelReason ?? null,
        rejectReason: r.a_rejectReason ?? null,
        triageId: r.a_triageId ?? null,
        doctorComment: r.a_doctorComment ?? null,
        realEndTime: r.a_realEndTime ?? null,
        doctorName: r.doctor_name ?? '',
        doctorSpecialty: r.doctor_specialty ?? '',
        doctorCity: r.doctor_city ?? '',
        doctorFee: Number(r.doctor_fee ?? 0),
        doctorAvatar: r.doctor_avatar ?? null,
        patientName: r.patient_name ?? '',
        patientAvatar: r.patient_avatar ?? null,
        doctorBank: bank,
        doctorBankAccount: bankAccount,
        bankBin,
      };
    });

    return {
      items,
      total,
      page,
      limit,
      totalPages: Math.ceil(total / limit),
    };
  }

  /** -------------------- Slots (giữ nguyên) -------------------- */
  async getDoctorSlots(doctorId: number, dateISO: string) {
  // Parse ngày dạng YYYY-MM-DD thủ công để tránh lệch UTC
  const m = (dateISO || '').match(/^(\d{4})-(\d{2})-(\d{2})$/);
  if (!m) throw new BadRequestException('Invalid date (expect YYYY-MM-DD)');
  const y = parseInt(m[1], 10), mo = parseInt(m[2], 10) - 1, d = parseInt(m[3], 10);
  const day = new Date(y, mo, d); // local date

  const doctor: any = await this.usersService.findOne(doctorId);
  if (!doctor) throw new NotFoundException('Doctor not found');

  const startStr = (doctor.workStart ?? '08:00').toString();
  const endStr   = (doctor.workEnd   ?? '17:00').toString();

  let step = Number(doctor.slotIntervalMin ?? 30);
  if (!Number.isFinite(step)) step = 30;
  step = Math.max(10, Math.min(180, Math.trunc(step)));

  const [sh, sm] = startStr.split(':').map((x: string) => parseInt(x, 10) || 0);
  const [eh, em] = endStr.split(':').map((x: string) => parseInt(x, 10) || 0);

  const start = new Date(day); start.setHours(sh, sm, 0, 0);
  const end   = new Date(day); end.setHours(eh, em, 0, 0);

  if (end.getTime() <= start.getTime()) {
    start.setHours(8, 0, 0, 0);
    end.setHours(17, 0, 0, 0);
  }

  // Sinh slot
  const allSlots: Date[] = [];
  for (let t = start.getTime(); t <= end.getTime(); t += step * 60_000) {
    allSlots.push(new Date(t));
  }

  // Chặn slot quá khứ nếu hôm nay (+ buffer 5’)
  const dayStart = new Date(day); dayStart.setHours(0, 0, 0, 0);
  const dayEnd   = new Date(day); dayEnd.setHours(23, 59, 59, 999);
  const now = new Date();
  const isToday = now >= dayStart && now <= dayEnd;
  const bufferMs = 5 * 60 * 1000;

  // Slot đã đặt (PENDING/CONFIRMED) trong ngày
  const booked = await this.repo.find({
    where: {
      doctorId,
      appointmentTime: Between(dayStart, dayEnd),
      status: In(['PENDING', 'CONFIRMED']),
    },
    select: ['appointmentTime'],
  });
  const bookedTs = new Set(
    booked
      .map(b => b.appointmentTime)
      .filter((d): d is Date => !!d)
      .map(d => d.getTime()),
  );

  // Trả về tất cả slots với thông tin available/booked
  const result = allSlots.map(slot => {
    const slotTime = slot.getTime();
    const isPast = isToday && slotTime <= now.getTime() + bufferMs;
    const isBooked = bookedTs.has(slotTime);
    const isAvailable = !isPast && !isBooked;
    
    return {
      time: slot.toISOString(),
      available: isAvailable,
      booked: isBooked,
      past: isPast,
    };
  });

  return result;
}

  /** -------------------- Update status (giữ các case chung) -------------------- */
  async updateStatus(id: number, dto: UpdateStatusDto) {
    const appt = await this.repo.findOne({ where: { id } });
    if (!appt) throw new NotFoundException('Appointment not found');

    const from = appt.status;
    const to = dto.status;
    if (from === to) return appt;

    // Cho phép chuyển từ PENDING:
    // - CONFIRMED: BS xác nhận
    // - REJECTED: BS từ chối
    // - CANCELLED: BN hủy (hoặc BS hủy)
    // - COMPLETED: BS hoàn thành trực tiếp
    if (from === 'PENDING' && !(to === 'CONFIRMED' || to === 'REJECTED' || to === 'CANCELLED' || to === 'COMPLETED')) {
      throw new BadRequestException('Invalid transition from PENDING');
    }
    if (
      from === 'CONFIRMED' &&
      !(to === 'CANCELLED' || to === 'COMPLETED' || to === 'NO_SHOW')
    ) {
      throw new BadRequestException('Invalid transition from CONFIRMED');
    }

    if (to === 'REJECTED') appt.rejectReason = dto.reason ?? null;
    
    // ✅ VALIDATION: Kiểm tra thời hạn hủy lịch
    if (to === 'CANCELLED') {
      // Không cho hủy trong vòng 2 giờ trước giờ khám
      if (appt.appointmentTime) {
        const now = new Date();
        const appointmentTime = new Date(appt.appointmentTime);
        const hoursUntilAppointment = (appointmentTime.getTime() - now.getTime()) / (1000 * 60 * 60);
        
        // Nếu còn ít hơn 2 giờ trước giờ khám, không cho hủy
        if (hoursUntilAppointment < 2 && hoursUntilAppointment > 0) {
          throw new BadRequestException(
            `Không thể hủy lịch trong vòng 2 giờ trước giờ khám. Lịch khám của bạn là ${appointmentTime.toLocaleString('vi-VN')}`
          );
        }
        
        // Nếu đã quá giờ khám, vẫn cho phép hủy (có thể là hủy sau khi quá hạn)
        // Nhưng nếu đã COMPLETED hoặc REJECTED thì không cho hủy
        if (appt.status === 'COMPLETED' || appt.status === 'REJECTED') {
          throw new BadRequestException(`Không thể hủy lịch với trạng thái: ${appt.status}`);
        }
      }
      
      appt.cancelReason = dto.reason ?? null;
    }
    
    // Nếu chuyển sang COMPLETED => gọi logic dồn lịch luôn ở đây
    if (to === 'COMPLETED') {
      const realEndTime = new Date();
      return this.completeAppointment(id, realEndTime);
    }

    appt.status = to;
    const saved = await this.repo.save(appt);

    this.rt.emitToDoctor(Number(saved.doctorId ?? 0), 'appointment.status_updated', {
      id: saved.id,
      status: saved.status,
      reason: dto.reason ?? null,
    });

    await this.mirrorToPatient(saved);
    
    // 🔔 Push FCM notifications
      const patientId = Number(saved.patientId ?? 0);
    const doctorId = Number(saved.doctorId ?? 0);
    
    try {
      // Thông báo cho bệnh nhân khi bác sĩ cập nhật trạng thái
      if (patientId && (saved.status === 'CONFIRMED' || saved.status === 'REJECTED')) {
        let title = 'Lịch hẹn được cập nhật';
        let body = 'Trạng thái mới: ' + String(saved.status);
        if (saved.status === 'CONFIRMED') {
          title = 'Bác sĩ đã xác nhận lịch hẹn';
          body = 'Vui lòng chuẩn bị đúng giờ.';
        } else if (saved.status === 'REJECTED') {
          title = 'Lịch hẹn bị từ chối';
          body = dto.reason && dto.reason.trim().length
            ? `Lý do: ${dto.reason}`
            : 'Lịch hẹn đã bị từ chối.';
        }
        await this.fcm.sendToUser(patientId, { title, body }, {
          type: 'appointment_status',
          appointmentId: String(saved.id),
          status: String(saved.status),
        });
      }
      
      // Thông báo cho bác sĩ khi bệnh nhân hủy lịch
      if (doctorId && saved.status === 'CANCELLED') {
        const patient = patientId ? await this.usersService.findOne(patientId) : null;
        const patientName = patient?.name ?? 'Bệnh nhân';
        const title = 'Bệnh nhân đã hủy lịch hẹn';
        const body = dto.reason && dto.reason.trim().length
          ? `${patientName} đã hủy lịch hẹn. Lý do: ${dto.reason}`
          : `${patientName} đã hủy lịch hẹn.`;
        
        await this.fcm.sendToUser(doctorId, { title, body }, {
          type: 'appointment_status',
          appointmentId: String(saved.id),
          status: String(saved.status),
        });
      }
      
      // Thông báo cho bệnh nhân khi bác sĩ hủy lịch (nếu cần)
      if (patientId && saved.status === 'CANCELLED' && from === 'CONFIRMED') {
        const title = 'Lịch hẹn đã bị huỷ';
        const body = dto.reason && dto.reason.trim().length
            ? `Lý do: ${dto.reason}`
            : 'Lịch hẹn đã được huỷ.';
        await this.fcm.sendToUser(patientId, { title, body }, {
          type: 'appointment_status',
          appointmentId: String(saved.id),
          status: String(saved.status),
        });
      }
    } catch (e) {
      this.logger.debug(`FCM notify update status failed: ${e}`);
    }
    return saved;
  }

  /** -------------------- NEW: Pending list cho bác sĩ -------------------- */
  async listPending(q: ListPendingQueryDto) {
    const page = Math.max(1, Number(q.page ?? 1));
    const limit = Math.max(1, Math.min(50, Number(q.limit ?? 20)));
    const [items, total] = await this.repo.findAndCount({
      where: { doctorId: q.doctorId, status: 'PENDING' },
      order: { appointmentTime: 'ASC' },
      skip: (page - 1) * limit,
      take: limit,
    });

    // Lấy mini patient snapshot (từ UsersService)
    const enriched = await Promise.all(items.map(async (a) => {
      const p = a.patientId ? await this.usersService.findOne(a.patientId) : null;
      return {
        id: a.id,
        appointmentTime: a.appointmentTime,
        reason: a.reason,
        symptoms: a.symptoms,
        note: a.note,
        createdAt: a.createdAt,
        patient: p ? {
          id: p.id,
          name: p.name,
          gender: p.gender,
          birthday: p.birthday,
          phone: p.phone,
          avatarUrl: p.avatar,
        } : null,
      };
    }));

    return { total, page, limit, items: enriched };
  }

  /** -------------------- NEW: Chi tiết phiếu cho bác sĩ -------------------- */
  async getDetailForDoctor(id: number) {
    const a = await this.repo.findOne({ where: { id } });
    if (!a) throw new NotFoundException('Appointment not found');

    const p = a.patientId ? await this.usersService.findOne(a.patientId) : null;

    return {
      id: a.id,
      appointmentTime: a.appointmentTime,
      amount: a.amount,
      status: a.status,
      reason: a.reason,
      cancelReason: a.cancelReason,
      symptoms: a.symptoms,
      note: a.note,
      attachments: a.attachments ? JSON.parse(a.attachments) : [],
      patient: p ? {
        id: p.id,
        name: p.name,
        gender: p.gender,
        birthday: p.birthday,
        phone: p.phone,
        avatarUrl: p.avatar,
        // nếu sau có thêm allergies/conditions/medications thì gắn ở đây
      } : null,
    };
  }

  /** -------------------- NEW: Approve -------------------- */
  async approve(id: number, dto: ApproveAppointmentDto) {
    const appt = await this.repo.findOne({ where: { id } });
    if (!appt) throw new NotFoundException('Appointment not found');
    
    // Cho phép approve lịch PENDING hoặc đã CONFIRMED (idempotent)
    if (appt.status !== 'PENDING' && appt.status !== 'CONFIRMED') {
      throw new BadRequestException(`Cannot approve appointment with status: ${appt.status}. Only PENDING or CONFIRMED appointments can be approved.`);
    }
    
    // Nếu đã CONFIRMED rồi, chỉ cập nhật doctorComment nếu có
    if (appt.status === 'CONFIRMED') {
      if (dto.doctorComment != null) {
        appt.doctorComment = dto.doctorComment;
        await this.repo.save(appt);
      }
      return { status: appt.status, message: 'Appointment already confirmed' };
    }
    
    // Approve lịch PENDING
    appt.status = 'CONFIRMED';
    appt.doctorComment = dto.doctorComment ?? null;
    const saved = await this.repo.save(appt);

    // Realtime + mirror
    this.rt.emitToDoctor(Number(saved.doctorId ?? 0), 'appointment.status_updated', {
      id: saved.id, status: saved.status, doctorComment: saved.doctorComment ?? null,
    });
    await this.mirrorToPatient(saved);

    // 🔔 Push FCM cho bệnh nhân
    try {
      const patientId = Number(saved.patientId ?? 0);
      if (patientId) {
        await this.fcm.sendToUser(patientId, {
          title: 'Lịch hẹn đã được xác nhận',
          body: 'Bác sĩ đã xác nhận lịch hẹn của bạn. Vui lòng chuẩn bị đúng giờ.',
        }, {
          type: 'appointment_status',
          appointmentId: String(saved.id),
          status: 'CONFIRMED',
        });
      }
    } catch (e) {
      this.logger.debug(`FCM notify patient approve failed: ${e}`);
    }
    return { status: saved.status };
  }

  /** -------------------- NEW: Reject -------------------- */
  async reject(id: number, dto: RejectAppointmentDto) {
    const appt = await this.repo.findOne({ where: { id } });
    if (!appt) throw new NotFoundException('Appointment not found');
    if (appt.status !== 'PENDING') {
      throw new BadRequestException('Only PENDING appointments can be rejected');
    }
    appt.status = 'REJECTED';
    appt.rejectReason = dto.rejectReason;
    const saved = await this.repo.save(appt);

    this.rt.emitToDoctor(Number(saved.doctorId ?? 0), 'appointment.status_updated', {
      id: saved.id, status: saved.status, reason: saved.rejectReason ?? null,
    });
    await this.mirrorToPatient(saved);
    // 🔔 Push FCM cho bệnh nhân
    try {
      const patientId = Number(saved.patientId ?? 0);
      if (patientId) {
        await this.fcm.sendToUser(patientId, {
          title: 'Lịch hẹn bị từ chối',
          body: dto.rejectReason?.trim()?.length ? `Lý do: ${dto.rejectReason}` : 'Lịch hẹn của bạn đã bị từ chối.',
        }, {
          type: 'appointment_status',
          appointmentId: String(saved.id),
          status: 'REJECTED',
        });
      }
    } catch (e) {
      this.logger.debug(`FCM notify patient reject failed: ${e}`);
    }

    return { status: saved.status };
  }

  /** -------------------- Payment (giữ) -------------------- */
  async updatePayment(
    id: number,
    dto: { paymentStatus: 'UNPAID' | 'PAID'; paymentRef?: string },
  ) {
    const appt = await this.repo.findOne({ where: { id } });
    if (!appt) throw new NotFoundException('Appointment not found');

    if (appt.paymentStatus === 'PAID' && dto.paymentStatus === 'UNPAID') {
      throw new BadRequestException('Cannot revert a paid appointment');
    }

    appt.paymentStatus = dto.paymentStatus;
    appt.paymentRef = dto.paymentRef ?? appt.paymentRef;

    const saved = await this.repo.save(appt);

    const payload = {
      id: saved.id,
      doctorId: saved.doctorId,
      patientId: saved.patientId,
      paymentStatus: saved.paymentStatus as 'UNPAID' | 'PAID',
      paymentRef: saved.paymentRef ?? null,
      status: saved.status ?? null,
      amount: saved.amount ?? null,
    };

    // Emit tới cả 3 rooms: doctor, patient, và appointment
    const doctorId = Number(saved.doctorId ?? 0);
    const patientId = Number(saved.patientId ?? 0);
    const apptId = saved.id;

    if (doctorId > 0) {
      this.rt.emitToDoctor(doctorId, 'appointment.payment_updated', payload);
    }
    if (patientId > 0) {
      this.rt.emitToUser(patientId, 'appointment.payment_updated', payload);
    }
    if (apptId > 0) {
      this.rt.emitToAppt(apptId, 'appointment.payment_updated', payload);
    }

    await this.mirrorToPatient(saved);
    return saved;
  }

  /** -------------------- Cron: Gửi thông báo nhắc lịch 10 phút trước giờ khám -------------------- */
  @Cron(CronExpression.EVERY_MINUTE) // Chạy mỗi phút
  async cronSendAppointmentReminders() {
    const now = new Date();
    // Tính thời điểm 10 phút trước giờ khám (window: 10-11 phút trước)
    const reminderWindowStart = new Date(now.getTime() + 10 * 60 * 1000); // 10 phút nữa
    const reminderWindowEnd = new Date(now.getTime() + 11 * 60 * 1000); // 11 phút nữa

    // Tìm các appointments:
    // - Status = CONFIRMED
    // - appointmentTime trong khoảng 10-11 phút nữa
    // - Chưa gửi reminder (reminderSentAt IS NULL)
    const appointmentsToRemind = await this.repo
      .createQueryBuilder('a')
      .where('a.status = :st', { st: 'CONFIRMED' })
      .andWhere('a.appointmentTime >= :start', { start: reminderWindowStart })
      .andWhere('a.appointmentTime < :end', { end: reminderWindowEnd })
      .andWhere('a.reminderSentAt IS NULL')
      .getMany();

    if (appointmentsToRemind.length === 0) {
      return; // Không có lịch nào cần nhắc
    }

    this.logger.log(`[Cron Reminder] Found ${appointmentsToRemind.length} appointments to remind`);

    for (const appt of appointmentsToRemind) {
      try {
        const patientId = Number(appt.patientId ?? 0);
        const doctorId = Number(appt.doctorId ?? 0);
        const appointmentTime = appt.appointmentTime as Date;

        if (!appointmentTime) continue;

        // Gửi thông báo cho bệnh nhân
        if (patientId) {
          await this.fcm.sendAppointmentReminder({
            userId: patientId,
            apptId: appt.id,
            appointmentTime,
            role: 'patient',
            minutesBefore: 10,
          });
        }

        // Gửi thông báo cho bác sĩ
        if (doctorId) {
          await this.fcm.sendAppointmentReminder({
            userId: doctorId,
            apptId: appt.id,
            appointmentTime,
            role: 'doctor',
            minutesBefore: 10,
          });
        }

        // Đánh dấu đã gửi reminder
        appt.reminderSentAt = now;
        await this.repo.save(appt);

        this.logger.log(`[Cron Reminder] Sent reminder for appointment ${appt.id} (patient=${patientId}, doctor=${doctorId})`);
      } catch (e) {
        this.logger.error(`[Cron Reminder] Failed to send reminder for appointment ${appt.id}: ${e}`);
      }
    }
  }

  /** -------------------- Cron (giữ) -------------------- */
  async cronCancelOverdue() {
  const now = new Date();

  // ✅ EXPIRED: start + 10' < now  <=>  appointmentTime < now - 10'
  const nowMinus10 = new Date(now.getTime() - 10 * 60 * 1000);

  const expiredList = await this.repo
    .createQueryBuilder('a')
    .where('a.status = :st', { st: 'CONFIRMED' })
    .andWhere('a.appointmentTime < :nowMinus10', { nowMinus10 })
    .getMany();

  for (const a of expiredList) {
    a.status = 'EXPIRED';
    a.cancelReason = 'Join window closed (+10m)';
    await this.repo.save(a);
    this.rt.emitToDoctor(Number(a.doctorId ?? 0), 'appointment.status_updated', {
      id: a.id, status: a.status, reason: a.cancelReason,
    });
    await this.mirrorToPatient(a);
  }

  // ✅ AUTO-EXPIRE RESCHEDULE PROPOSALS: Hết hạn sau 5 phút
  const expiredReschedules = await this.repo
    .createQueryBuilder('a')
    .where('a.rescheduleRequested = :req', { req: true })
    .andWhere('a.reschedulePatientResponse = :resp', { resp: 'PENDING' })
    .andWhere('a.rescheduleExpiresAt IS NOT NULL')
    .andWhere('a.rescheduleExpiresAt < :now', { now })
    .getMany();

  for (const a of expiredReschedules) {
    a.rescheduleRequested = false;
    a.reschedulePatientResponse = 'DECLINED';
    await this.repo.save(a);
    
    // Thông báo cho bệnh nhân và bác sĩ
    const patientId = Number(a.patientId ?? 0);
    const doctorId = Number(a.doctorId ?? 0);
    
    if (patientId) {
      await this.fcm.sendToUser(patientId, {
        title: 'Đề xuất dời lịch đã hết hạn',
        body: 'Bạn chưa phản hồi trong 5 phút. Lịch khám giữ nguyên thời gian ban đầu.',
      }, {
        type: 'reschedule_expired',
        appointmentId: String(a.id),
      });
    }
    
    if (doctorId) {
      await this.fcm.sendToUser(doctorId, {
        title: 'Đề xuất dời lịch đã hết hạn',
        body: 'Bệnh nhân chưa phản hồi đề xuất dời lịch. Lịch giữ nguyên thời gian ban đầu.',
      }, {
        type: 'reschedule_expired',
        appointmentId: String(a.id),
      });
    }
    
    this.logger.log(`[Cron] Auto-expired reschedule proposal for appointment ${a.id}`);
  }

  // CANCELLED >60'
  const threshold = new Date(now.getTime() - 60 * 60 * 1000);
  const toCancel = await this.repo
    .createQueryBuilder('a')
    .where('a.status IN (:...st)', { st: ['PENDING', 'CONFIRMED'] })
    .andWhere('a.appointmentTime < :t', { t: threshold })
    .andWhere('a.status <> :exp', { exp: 'EXPIRED' })
    .getMany();

  for (const a of toCancel) {
    a.status = 'CANCELLED';
    a.cancelReason = 'Expired by cron (>60m)';
    await this.repo.save(a);
    this.rt.emitToDoctor(Number(a.doctorId ?? 0), 'appointment.status_updated', {
      id: a.id, status: a.status, reason: a.cancelReason,
    });
    await this.mirrorToPatient(a);
  }

  return { 
    expired: expiredList.length, 
    cancelled: toCancel.length,
    expiredReschedules: expiredReschedules.length,
  };
}


  async updateExpiredAppointments() {
    return this.cronCancelOverdue();
  }

  /** -------------------- Bank info (giữ) -------------------- */
  async getDoctorBankInfo(doctorId: number) {
    const doctor = await this.usersService.findOne(doctorId);
    if (!doctor) throw new NotFoundException('Doctor not found');

    const bank = String(doctor.bank ?? '').trim();
    const bankAccount = String(doctor.bankAccount ?? '')
      .replace(/\D/g, '')
      .slice(0, 19);

    const bankKey = normalizeBankKey(bank);
    const bankBin = BANK_BIN[bankKey] ?? null;

    return { bank, bankAccount, bankBin };
  }

// ===== 1. ĐÁNH DẤU HOÀN THÀNH VÀ TỰ ĐỘNG ĐỀ XUẤT DỜI LỊCH =====
  async completeAppointment(appointmentId: number, realEndTime: Date) {
    const appt = await this.repo.findOne({ where: { id: appointmentId } });
    if (!appt) throw new NotFoundException('Appointment not found');
    appt.status = 'COMPLETED';
    appt.realEndTime = realEndTime;
    await this.repo.save(appt);

    // Lấy các lịch còn lại cùng ngày, sau ca vừa hoàn thành
    const doctorId = Number(appt.doctorId);
    const apptTime = appt.appointmentTime as Date;
    
    if (!apptTime) {
      this.logger.warn(`[CompleteAppointment] Appointment ${appointmentId} has no appointmentTime. Skipping reschedule check.`);
      return {
        message: 'Appointment completed',
        canReschedule: [],
      };
    }
    
    const dayStart = new Date(apptTime); dayStart.setHours(0, 0, 0, 0);
    const dayEnd = new Date(apptTime); dayEnd.setHours(23, 59, 59, 999);
    
    this.logger.log(`[CompleteAppointment] Looking for appointments after ${apptTime.toISOString()} for doctor ${doctorId}`);
    
    const sameDayAppointments = await this.repo.find({
      where: {
        doctorId,
        status: In(['PENDING', 'CONFIRMED']),
        appointmentTime: Between(dayStart, dayEnd),
      },
      order: { appointmentTime: 'ASC' },
    });
    
    this.logger.log(`[CompleteAppointment] Found ${sameDayAppointments.length} appointments on the same day with PENDING/CONFIRMED status.`);
    
    // Tìm các lịch sau thời gian thực tế hoàn thành (realEndTime), không phải sau appointmentTime
    // Vì nếu lịch hoàn thành sớm, ta có thể dời các lịch sau đó lên sớm
    // ⚠️ QUAN TRỌNG: Loại bỏ các lịch đã được đề xuất dời rồi (để tránh đề xuất lại)
    const afterCurrent = sameDayAppointments.filter(
      x => {
        if (!x.appointmentTime) return false;
        
        // Bỏ qua nếu lịch này đã được đề xuất dời rồi (có rescheduleRequestedAt nghĩa là đã từng được đề xuất)
        // Dù đã accept/reject hay đang pending, không nên đề xuất lại
        if (x.rescheduleRequestedAt != null) {
          this.logger.log(`[CompleteAppointment] Skipping appointment ${x.id} - already has reschedule proposal (requestedAt: ${x.rescheduleRequestedAt}, response: ${x.reschedulePatientResponse})`);
          return false;
        }
        
        // So sánh với realEndTime để tìm lịch sau khi hoàn thành thực tế
        return x.appointmentTime.getTime() > realEndTime.getTime();
      }
    );

    this.logger.log(`[CompleteAppointment] Appointment ${appointmentId} completed.`);
    this.logger.log(`  - Appointment time: ${apptTime.toISOString()}`);
    this.logger.log(`  - Real end time: ${realEndTime.toISOString()}`);
    this.logger.log(`  - Found ${sameDayAppointments.length} appointments on same day`);
    this.logger.log(`  - Found ${afterCurrent.length} appointments after realEndTime`);

    // Nếu có lịch sau đó, tự động gửi thông báo cho BS hỏi có muốn dời không
    if (afterCurrent.length > 0) {
      this.logger.log(`[CompleteAppointment] Processing reschedule options for ${afterCurrent.length} appointments.`);
      const doctor: any = await this.usersService.findOne(doctorId);
      const workEndStr = (doctor?.workEnd ?? '17:00').toString();
      const [endHour, endMinute] = workEndStr.split(':').map((x: string) => parseInt(x, 10) || 0);
      const workEnd = new Date(dayEnd); workEnd.setHours(endHour, endMinute, 0, 0);
      let slotIntervalMin = Number(doctor?.slotIntervalMin ?? 30);
      if (!Number.isFinite(slotIntervalMin) || slotIntervalMin < 1) slotIntervalMin = 30;

      let lastEnd = new Date(realEndTime);
      const bufferMinutes = 5;
      const rescheduleOptions: any[] = [];

      this.logger.log(`[CompleteAppointment] realEndTime: ${realEndTime.toISOString()}, workEnd: ${workEnd.toISOString()}, slotInterval: ${slotIntervalMin} minutes`);

      for (const nextAppt of afterCurrent) {
        if (!nextAppt.appointmentTime) {
          this.logger.warn(`[CompleteAppointment] Skipping appointment ${nextAppt.id} - no appointmentTime`);
          continue;
        }
        const oldDate = nextAppt.appointmentTime;
        
        // Tính thời gian mới: realEndTime + buffer + slotInterval cho các lịch trước đó
        let newStart = new Date(lastEnd.getTime() + bufferMinutes * 60000);
        
        // Đảm bảo newStart cùng ngày với oldDate
        newStart.setFullYear(oldDate.getFullYear(), oldDate.getMonth(), oldDate.getDate());
        
        // Chỉ dời nếu thời gian mới sớm hơn thời gian cũ (có lợi cho bệnh nhân)
        // Nếu thời gian mới muộn hơn hoặc bằng thời gian cũ, thì không cần dời
        if (newStart.getTime() >= oldDate.getTime()) {
          this.logger.log(`[CompleteAppointment] Skipping appointment ${nextAppt.id} - newStart (${newStart.toISOString()}) is not earlier than oldTime (${oldDate.toISOString()}). No benefit to reschedule.`);
          // Vẫn cập nhật lastEnd để tính cho lịch tiếp theo, nhưng dùng thời gian cũ
          lastEnd = new Date(oldDate.getTime() + slotIntervalMin * 60000);
          continue;
        }
        
        this.logger.log(`[CompleteAppointment] Processing appointment ${nextAppt.id}: oldTime=${oldDate.toISOString()}, newStart=${newStart.toISOString()}, workEnd=${workEnd.toISOString()}`);
        
        if (newStart.getTime() > workEnd.getTime()) {
          this.logger.log(`[CompleteAppointment] Skipping appointment ${nextAppt.id} - newStart (${newStart.toISOString()}) exceeds workEnd (${workEnd.toISOString()})`);
          break;
        }

        const oldTimeStr = `${oldDate.getHours().toString().padStart(2, '0')}:${oldDate.getMinutes().toString().padStart(2, '0')}`;
        const newTimeStr = `${newStart.getHours().toString().padStart(2, '0')}:${newStart.getMinutes().toString().padStart(2, '0')}`;
        
        rescheduleOptions.push({
          appointmentId: nextAppt.id,
          oldTime: oldTimeStr,
          newTime: newTimeStr,
          proposedTime: newStart.toISOString(),
        });

        lastEnd = new Date(newStart.getTime() + slotIntervalMin * 60000);
      }

      // Gửi thông báo cho BS hỏi có muốn dời các lịch này không
      if (rescheduleOptions.length > 0) {
        this.logger.log(`[CompleteAppointment] Found ${rescheduleOptions.length} reschedule options. Preparing notification for doctor ${doctorId}.`);
        
        const patientNames = await Promise.all(
          afterCurrent.slice(0, rescheduleOptions.length).map(async (a) => {
            if (!a.patientId) return 'Bệnh nhân';
            const patient = await this.usersService.findOne(a.patientId);
            return patient?.name ?? 'Bệnh nhân';
          })
        );

        const summary = rescheduleOptions
          .map((opt, idx) => `${patientNames[idx]}: ${opt.oldTime} → ${opt.newTime}`)
          .join('\n');

        try {
          // Tính thời gian hết hạn (5 phút từ bây giờ)
          const proposalExpiresAt = new Date(new Date().getTime() + 5 * 60 * 1000);
          
          await this.fcm.sendToUser(doctorId, {
            title: `Có ${rescheduleOptions.length} lịch có thể dời lên sớm`,
            body: `Bạn có muốn đề xuất dời các lịch sau lên sớm không? (Còn 5 phút)\n\n${summary}`,
          }, {
            type: 'reschedule_proposal',
            appointmentIds: JSON.stringify(rescheduleOptions.map(opt => String(opt.appointmentId))),
            options: JSON.stringify(rescheduleOptions),
            realEndTime: realEndTime.toISOString(),
            expiresAt: proposalExpiresAt.toISOString(),
          });
          this.logger.log(`[CompleteAppointment] Successfully sent reschedule proposal notification to doctor ${doctorId}.`);
        } catch (fcmError) {
          this.logger.error(`[CompleteAppointment] Failed to send FCM notification to doctor ${doctorId}:`, fcmError);
        }
      } else {
        this.logger.log(`[CompleteAppointment] No reschedule options found (all appointments would exceed work end time or other conditions).`);
      }
    }

    return {
      message: 'Appointment completed',
      canReschedule: afterCurrent.map(appt => ({
        id: appt.id,
        time: appt.appointmentTime,
        patientId: appt.patientId,
      })),
    };
  }

  // ===== 2. BÁC SĨ ĐỒNG Ý DỜI LỊCH – GỬI NOTI CHO BỆNH NHÂN =====
  async doctorAcceptReschedule(appointmentIds: number[], realEndTime: Date) {
    const appointments = await this.repo.find({
      where: { id: In(appointmentIds) },
      order: { appointmentTime: 'ASC' },
    });

    if (appointments.length === 0) {
      throw new NotFoundException('No appointments found');
    }

    const doctorId = Number(appointments[0].doctorId);
    const doctor: any = await this.usersService.findOne(doctorId);
    const workEndStr = (doctor?.workEnd ?? '17:00').toString();
    const [endHour, endMinute] = workEndStr.split(':').map((x: string) => parseInt(x, 10) || 0);
    const apptTime = appointments[0].appointmentTime as Date;
    const dayEnd = new Date(apptTime); dayEnd.setHours(23, 59, 59, 999);
    const workEnd = new Date(dayEnd); workEnd.setHours(endHour, endMinute, 0, 0);
    let slotIntervalMin = Number(doctor?.slotIntervalMin ?? 30);
    if (!Number.isFinite(slotIntervalMin) || slotIntervalMin < 1) slotIntervalMin = 30;

    let lastEnd = new Date(realEndTime);
    const bufferMinutes = 5;
    const notifications: any[] = [];

    for (const nextAppt of appointments) {
      if (!nextAppt.appointmentTime) continue;
      if (nextAppt.status !== 'PENDING' && nextAppt.status !== 'CONFIRMED') continue;

      const oldDate = nextAppt.appointmentTime;
      let newStart = new Date(lastEnd.getTime() + bufferMinutes * 60000);
      newStart.setFullYear(oldDate.getFullYear(), oldDate.getMonth(), oldDate.getDate());
      if (newStart.getTime() > workEnd.getTime()) break;

      // Đánh dấu đã đề xuất dời lịch
      const requestedAt = new Date();
      const expiresAt = new Date(requestedAt.getTime() + 5 * 60 * 1000); // 5 phút
      nextAppt.rescheduleRequested = true;
      nextAppt.reschedulePatientResponse = 'PENDING';
      nextAppt.rescheduleRequestedAt = requestedAt;
      nextAppt.rescheduleExpiresAt = expiresAt;
      await this.repo.save(nextAppt);

      // Gửi thông báo cho bệnh nhân để hỏi ý kiến
      const patientId = Number(nextAppt.patientId ?? 0);
      if (patientId) {
        const newTimeStr = `${newStart.getHours().toString().padStart(2, '0')}:${newStart.getMinutes().toString().padStart(2, '0')}`;
        const oldTimeStr = `${oldDate.getHours().toString().padStart(2, '0')}:${oldDate.getMinutes().toString().padStart(2, '0')}`;
        
        await this.fcm.sendToUser(patientId, {
          title: 'Bác sĩ đề xuất dời lịch khám',
          body: `Bác sĩ muốn dời lịch của bạn từ ${oldTimeStr} lên ${newTimeStr}. Bạn có đồng ý không? (Còn 5 phút)`,
        }, {
          type: 'reschedule_proposed',
          appointmentId: String(nextAppt.id),
          proposedTime: newStart.toISOString(),
          oldTime: oldTimeStr,
          newTime: newTimeStr,
          expiresAt: expiresAt.toISOString(),
        });
        
        notifications.push({ 
          appointmentId: nextAppt.id, 
          patientId, 
          proposedTime: newStart,
          oldTime: oldTimeStr,
          newTime: newTimeStr,
        });
      }
      lastEnd = new Date(newStart.getTime() + slotIntervalMin * 60000);
    }

    return {
      message: 'Đã gửi đề xuất dời lịch cho các bệnh nhân',
      notifications,
    };
  }

  // ===== 3. BỆNH NHÂN ĐỒNG Ý – DỜI LỊCH THẬT SỰ & GỬI NOTI CHO CẢ 2 =====
  async acceptReschedule(appointmentId: number, newTime: Date) {
    const appt = await this.repo.findOne({ where: { id: appointmentId } });
    if (!appt) throw new NotFoundException('Appointment not found');

    // Kiểm tra xem đề xuất đã hết hạn chưa
    if (appt.rescheduleExpiresAt && appt.rescheduleExpiresAt < new Date()) {
      throw new BadRequestException('Đề xuất dời lịch đã hết hạn. Vui lòng liên hệ bác sĩ.');
    }

    if (appt.reschedulePatientResponse !== 'PENDING') {
      throw new BadRequestException('Đề xuất này đã được xử lý rồi.');
    }

    const oldTime = appt.appointmentTime;
    appt.appointmentTime = newTime;
    appt.rescheduleRequested = false;
    appt.reschedulePatientResponse = 'ACCEPTED';
    appt.rescheduleExpiresAt = null; // Clear expiration
    await this.repo.save(appt);

    // Gửi noti cho cả 2 bên
    const patientId = Number(appt.patientId ?? 0);
    const doctorId = Number(appt.doctorId ?? 0);
    const newTimeStr = `${newTime.getHours().toString().padStart(2, '0')}:${newTime.getMinutes().toString().padStart(2, '0')}`;
    const oldTimeStr = oldTime ? `${oldTime.getHours().toString().padStart(2, '0')}:${oldTime.getMinutes().toString().padStart(2, '0')}` : '';

    // Thông báo cho bệnh nhân
    if (patientId) {
      await this.fcm.sendToUser(patientId, {
        title: 'Lịch khám đã được dời thành công',
        body: `Thời gian mới: ${newTimeStr}${oldTimeStr ? ` (từ ${oldTimeStr})` : ''}`,
      }, { 
        type: 'reschedule_success', 
        appointmentId: String(appt.id), 
        newTime: newTime.toISOString(),
        oldTime: oldTimeStr,
      });
    }

    // Thông báo cho bác sĩ
    if (doctorId) {
      const patient = await this.usersService.findOne(patientId);
      const patientName = patient?.name ?? 'Bệnh nhân';
      await this.fcm.sendToUser(doctorId, {
        title: 'Lịch khám đã được dời thành công',
        body: `${patientName} đã đồng ý dời lịch từ ${oldTimeStr || 'thời gian cũ'} sang ${newTimeStr}`,
      }, { 
        type: 'reschedule_success', 
        appointmentId: String(appt.id), 
        newTime: newTime.toISOString(),
        oldTime: oldTimeStr,
      });
    }

    return { message: 'Lịch đã dời thành công', id: appt.id, oldTime, newTime };
  }

  // ===== 4.1. ĐỀ XUẤT ĐỔI LỊCH – GỬI NOTIFICATION CHO BÊN CÒN LẠI =====
  async requestReschedule(
    appointmentId: number,
    newTime: Date,
    actor: 'patient' | 'doctor' = 'patient',
  ) {
    const appt = await this.repo.findOne({ where: { id: appointmentId } });
    if (!appt) throw new NotFoundException('Appointment not found');
    
    // ✅ Validation: Chỉ cho phép đổi lịch khi status là PENDING hoặc CONFIRMED
    if (appt.status !== 'PENDING' && appt.status !== 'CONFIRMED') {
      throw new BadRequestException(`Không thể đổi lịch với trạng thái: ${appt.status}`);
    }
    
    // ✅ Validation: Không cho đổi về quá khứ
    const now = new Date();
    if (newTime.getTime() <= now.getTime()) {
      throw new BadRequestException('Thời gian mới phải là tương lai');
    }
    
    // ✅ Validation: Phải cách ít nhất 1 giờ
    const hoursUntilNew = (newTime.getTime() - now.getTime()) / (1000 * 60 * 60);
    if (hoursUntilNew < 1) {
      throw new BadRequestException('Thời gian mới phải cách ít nhất 1 giờ so với hiện tại');
    }
    
    // ✅ Validation: Không cho đổi trong vòng 2 giờ trước giờ khám hiện tại
    if (appt.appointmentTime) {
      const hoursUntilOld = (appt.appointmentTime.getTime() - now.getTime()) / (1000 * 60 * 60);
      if (hoursUntilOld < 2 && hoursUntilOld > 0) {
        throw new BadRequestException('Không thể đổi lịch trong vòng 2 giờ trước giờ khám');
      }
    }
    
    // Lưu đề xuất (sử dụng các field reschedule hiện có, nhưng đảo ngược logic)
    // rescheduleRequested = true: có đề xuất
    // reschedulePatientResponse = 'PENDING': chờ bác sĩ phản hồi
    // rescheduleRequestedAt: thời gian đề xuất
    // rescheduleExpiresAt: hết hạn sau 24 giờ (cho bác sĩ phản hồi)
    appt.rescheduleRequested = true;
    appt.reschedulePatientResponse = 'PENDING';
    appt.rescheduleRequestedAt = now;
    appt.rescheduleExpiresAt = new Date(now.getTime() + 24 * 60 * 60 * 1000); // 24 giờ
    
    // Lưu thời gian đề xuất vào một field tạm (hoặc có thể tạo field mới)
    // Tạm thời lưu vào note hoặc tạo field mới. Vì không có field, ta sẽ lưu vào JSON trong note
    // Hoặc tốt hơn: tạo field mới rescheduleProposedTime
    // Nhưng vì không muốn migration, ta sẽ lưu vào một cách khác
    // Thực tế, ta cần lưu thời gian đề xuất để bác sĩ biết. Tạm thời dùng cách này:
    const oldTime = appt.appointmentTime;
    const oldTimeStr = oldTime ? oldTime.toISOString() : '';
    const newTimeStr = newTime.toISOString();
    
    // Lưu thông tin đề xuất vào note tạm (hoặc tạo field mới)
    // Vì không có field riêng, ta sẽ gửi trong notification data
    await this.repo.save(appt);
    
    // Gửi notification cho bác sĩ
    const doctorId = Number(appt.doctorId ?? 0);
    const patientId = Number(appt.patientId ?? 0);
    const expiresAt = appt.rescheduleExpiresAt?.toISOString();
    const payload = {
      appointmentId: String(appt.id),
      oldTime: oldTimeStr,
      newTime: newTimeStr,
      proposedTime: newTimeStr,
      expiresAt,
    };
    
      const patient = await this.usersService.findOne(patientId);
      const patientName = patient?.name ?? 'Bệnh nhân';
      
    const baseMessage = actor === 'patient'
      ? {
        title: 'Bệnh nhân đề xuất đổi lịch',
          body: `${patientName} muốn đổi lịch từ ${this._formatTimeShort(oldTime)} → ${this._formatTimeShort(newTime)}`,
        type: 'patient_reschedule_request',
          targetId: doctorId,
        }
      : {
          title: 'Bác sĩ đề xuất dời lịch',
          body: `Bác sĩ đề xuất dời lịch cho ${patientName} lên ${this._formatTimeShort(newTime)}`,
          type: 'reschedule_proposed',
          targetId: patientId,
        };

    if (actor === 'patient' && doctorId) {
      await this.fcm.sendToUser(doctorId, {
        title: baseMessage.title,
        body: baseMessage.body,
      }, {
        type: baseMessage.type,
        ...payload,
      });
    } else if (actor === 'doctor' && patientId) {
      await this.fcm.sendToUser(patientId, {
        title: baseMessage.title,
        body: baseMessage.body,
      }, {
        type: baseMessage.type,
        ...payload,
      });
    }
    
    return {
      message: actor === 'patient'
        ? 'Đã gửi đề xuất đổi lịch cho bác sĩ'
        : 'Đã gửi đề xuất dời lịch cho bệnh nhân',
      id: appt.id,
      oldTime: oldTimeStr,
      newTime: newTimeStr,
    };
  }

  // ===== 4. BỆNH NHÂN TỪ CHỐI – GỬI NOTI CHO BÁC SĨ =====
  async rejectReschedule(appointmentId: number, actor: 'doctor' | 'patient' = 'patient') {
    const appt = await this.repo.findOne({ where: { id: appointmentId } });
    if (!appt) throw new NotFoundException('Appointment not found');
    
    // Cập nhật trạng thái từ chối
    appt.rescheduleRequested = false;
    appt.reschedulePatientResponse = 'DECLINED';
    await this.repo.save(appt);

    const doctorId = Number(appt.doctorId ?? 0);
    const patientId = Number(appt.patientId ?? 0);
    const payload = { type: 'reschedule_rejected', appointmentId: String(appt.id), actor };

    if (actor === 'doctor' && patientId) {
      await this.fcm.sendToUser(patientId, {
        title: 'Bác sĩ từ chối đổi lịch',
        body: 'Bác sĩ không thể dời lịch. Lịch giữ nguyên thời gian cũ.',
      }, payload);
    } else if (actor === 'patient' && doctorId) {
      const patient = await this.usersService.findOne(patientId);
        const patientName = patient?.name ?? 'Bệnh nhân';
      await this.fcm.sendToUser(doctorId, {
        title: 'Bệnh nhân từ chối dời lịch',
        body: `${patientName} muốn giữ nguyên lịch khám hiện tại.`,
      }, payload);
    }
    
    return {
      message: actor === 'doctor'
        ? 'Đã thông báo bác sĩ từ chối dời lịch cho bệnh nhân'
        : 'Bệnh nhân đã từ chối dời lịch',
      id: appt.id,
    };
  }

  private _formatTimeShort(dt?: Date | null): string {
    if (dt == null) return 'thời gian hiện tại';
    return `${dt.getHours().toString().padStart(2, '0')}:${dt.getMinutes().toString().padStart(2, '0')}`;
  }
}
