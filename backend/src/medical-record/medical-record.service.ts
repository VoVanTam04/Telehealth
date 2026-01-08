import { Injectable, NotFoundException, Logger, ForbiddenException } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { Repository } from 'typeorm';
import { MedicalRecord } from './medical-record.entity';
import { CreateMedicalRecordDto } from './dto/create-medical-record.dto';
import { ListMedicalRecordsDto } from './dto/list-medical-records.dto';
import { Inject, forwardRef } from '@nestjs/common';
import { AppointmentsService } from '../appointment/appointments.service';
import { UsersService } from '../user/users.service';

@Injectable()
export class MedicalRecordService {
  private readonly logger = new Logger(MedicalRecordService.name);

  constructor(
    @InjectRepository(MedicalRecord)
    private repo: Repository<MedicalRecord>,
    @Inject(forwardRef(() => AppointmentsService))
    private appointmentsService: AppointmentsService,
    private usersService: UsersService,
  ) {}

  /**
   * Tạo hồ sơ từ lịch khám đã hoàn thành
   */
  async createFromAppointment(appointmentId: number, dto: CreateMedicalRecordDto) {
    // Lấy thông tin lịch khám
    const appointment = await this.appointmentsService.findOne(appointmentId);
    if (!appointment) {
      throw new NotFoundException('Appointment not found');
    }

    // Cho phép tạo medical record ngay cả khi chưa COMPLETED
    // Vì form Post-Consultation sẽ complete appointment sau khi submit
    // if (appointment.status !== 'COMPLETED') {
    //   throw new Error('Can only create medical record for completed appointments');
    // }

    const patientId = Number(appointment.patientId);
    const doctorId = Number(appointment.doctorId);

    if (!patientId || !doctorId) {
      throw new Error('Invalid appointment: missing patient or doctor');
    }

    // Lấy thông tin bác sĩ
    const doctor = await this.usersService.findOne(doctorId);
    if (!doctor) {
      throw new NotFoundException('Doctor not found');
    }

    // ✅ LOGIC MỚI: Mỗi appointment có một hồ sơ riêng
    // Kiểm tra xem đã có hồ sơ cho appointment này chưa
    let existing = await this.repo.findOne({
      where: { appointmentId },
    });

    if (existing) {
      // Nếu đã có hồ sơ cho appointment này, cập nhật hồ sơ đó
      // Cập nhật thông tin từ appointment mới (lý do khám, triệu chứng)
      existing.chiefComplaint = appointment.reason ?? existing.chiefComplaint;
      existing.symptoms = appointment.symptoms ?? existing.symptoms;
      existing.attachments = appointment.attachments ?? existing.attachments;
      // Cập nhật thông tin từ form bác sĩ
      if (dto.diagnosis !== undefined) existing.diagnosis = dto.diagnosis ?? null;
      if (dto.treatment !== undefined) existing.treatment = dto.treatment ?? null;
      // Xử lý prescription: nếu là array thì convert sang JSON string
      if (dto.prescription) {
        if (Array.isArray(dto.prescription)) {
          existing.prescription = JSON.stringify(dto.prescription);
        } else {
          existing.prescription = dto.prescription as any;
        }
      }
      // Xử lý follow-up date: lưu vào notes nếu có
      if (dto.followUpDate) {
        const followUpStr = `[Lịch tái khám: ${new Date(dto.followUpDate).toLocaleDateString('vi-VN')}]`;
        existing.notes = existing.notes 
          ? `${existing.notes}\n\n${followUpStr}`
          : followUpStr;
      } else if (dto.notes !== undefined && dto.notes !== null) {
        // Nếu có notes mới và không có follow-up date, cập nhật notes
        existing.notes = dto.notes;
      }
      // Cập nhật visitDate từ appointment mới
      if (appointment.appointmentTime) {
        existing.visitDate = appointment.appointmentTime;
      }
      // Cập nhật thông tin bác sĩ hiện tại (người đang cập nhật)
      existing.doctorId = doctorId;
      existing.doctorName = doctor.name;
      existing.doctorSpecialty = (doctor as any).specialty || null;
      existing.updatedAt = new Date();
      this.logger.log(`Updated medical record ${existing.id} for appointment ${appointmentId}`);
      return await this.repo.save(existing);
    }

    // Nếu chưa có hồ sơ cho appointment này, tạo hồ sơ MỚI
    // ✅ LOGIC MỚI: Mỗi appointment có một hồ sơ riêng, không cập nhật hồ sơ cũ
    // Xử lý prescription: nếu là array thì convert sang JSON string
    let prescriptionStr: string | null = null;
    if (dto.prescription) {
      if (Array.isArray(dto.prescription)) {
        prescriptionStr = JSON.stringify(dto.prescription);
      } else {
        prescriptionStr = dto.prescription as any;
      }
    }

    // Xử lý follow-up date: lưu vào notes nếu có
    let notesStr: string | null = dto.notes ?? null;
    if (dto.followUpDate) {
      const followUpStr = `[Lịch tái khám: ${new Date(dto.followUpDate).toLocaleDateString('vi-VN')}]`;
      notesStr = notesStr 
        ? `${notesStr}\n\n${followUpStr}`
        : followUpStr;
    }

    const record = this.repo.create({
      patientId,
      doctorId,
      appointmentId,
      chiefComplaint: appointment.reason,
      symptoms: appointment.symptoms,
      diagnosis: dto.diagnosis ?? null,
      treatment: dto.treatment ?? null,
      prescription: prescriptionStr,
      notes: notesStr,
      attachments: appointment.attachments,
      visitDate: appointment.appointmentTime || new Date(),
      visitType: 'CONSULTATION',
      doctorName: doctor.name,
      doctorSpecialty: (doctor as any).specialty || null,
    });

    const saved = await this.repo.save(record);
    this.logger.log(`Created new medical record ${saved.id} for appointment ${appointmentId}`);
    return saved;
  }

  /**
   * Lấy danh sách hồ sơ của bệnh nhân
   */
  async listByPatient(patientId: number, dto: ListMedicalRecordsDto) {
    const page = Math.max(1, Number(dto.page ?? 1));
    const limit = Math.max(1, Math.min(50, Number(dto.limit ?? 20)));

    const [records, total] = await this.repo.findAndCount({
      where: { patientId },
      order: { visitDate: 'DESC', createdAt: 'DESC' },
      skip: (page - 1) * limit,
      take: limit,
    });

    return {
      records,
      total,
      page,
      limit,
    };
  }

  /**
   * Lấy danh sách hồ sơ mà bác sĩ đã khám
   */
  async listByDoctor(doctorId: number, dto: ListMedicalRecordsDto) {
    const page = Math.max(1, Number(dto.page ?? 1));
    const limit = Math.max(1, Math.min(50, Number(dto.limit ?? 20)));

    const [records, total] = await this.repo.findAndCount({
      where: { doctorId },
      order: { visitDate: 'DESC', createdAt: 'DESC' },
      skip: (page - 1) * limit,
      take: limit,
    });

    return {
      records,
      total,
      page,
      limit,
    };
  }

  /**
   * Lấy hồ sơ của bệnh nhân cho bác sĩ xem (bất kỳ bác sĩ nào cũng có thể xem)
   */
  async getPatientRecords(patientId: number, dto: ListMedicalRecordsDto) {
    return this.listByPatient(patientId, dto);
  }

  /**
   * Lấy chi tiết một hồ sơ
   */
  async findOne(id: number) {
    console.log(`[MedicalRecordService] Finding record with id: ${id}`);
    const record = await this.repo.findOne({ where: { id } });
    if (!record) {
      console.log(`[MedicalRecordService] Record with id ${id} not found`);
      throw new NotFoundException('Medical record not found');
    }
    console.log(`[MedicalRecordService] Found record:`, JSON.stringify(record, null, 2));
    return record;
  }

  /**
   * Lấy danh sách file đính kèm (attachments) dạng array
   */
  getAttachments(record: MedicalRecord): any[] {
    if (!record.attachments) return [];
    try {
      const parsed = JSON.parse(record.attachments);
      return Array.isArray(parsed) ? parsed : [];
    } catch (e) {
      this.logger.error(
        `[getAttachments] Failed to parse attachments for record ${record.id}: ${e}`,
      );
      return [];
    }
  }

  /**
   * Cập nhật lại attachments cho hồ sơ
   */
  async saveAttachments(recordId: number, attachments: any[]) {
    const record = await this.findOne(recordId);
    record.attachments = JSON.stringify(attachments);
    record.updatedAt = new Date();
    return this.repo.save(record);
  }

  /**
   * Thêm một file đính kèm vào hồ sơ
   */
  async addAttachment(
    recordId: number,
    fileMeta: {
      id: string;
      url: string;
      originalName: string;
      mimeType: string;
      size: number;
      uploadedBy: number;
      uploadedAt: string;
    },
    currentUser: { id: number; role: string },
  ) {
    const record = await this.findOne(recordId);

    // Quyền truy cập:
    // - Bệnh nhân chỉ được upload vào hồ sơ của chính mình
    // - Bác sĩ có thể upload vào bất kỳ hồ sơ nào
    if (
      currentUser.role === 'patient' &&
      Number(record.patientId) !== Number(currentUser.id)
    ) {
      throw new ForbiddenException('Bạn chỉ có thể upload file cho hồ sơ của chính mình');
    }

    const attachments = this.getAttachments(record);
    attachments.push(fileMeta);

    record.attachments = JSON.stringify(attachments);
    record.updatedAt = new Date();
    return this.repo.save(record);
  }

  /**
   * Tìm hồ sơ theo appointmentId
   */
  async findByAppointmentId(appointmentId: number) {
    const record = await this.repo.findOne({ 
      where: { appointmentId },
      order: { createdAt: 'DESC' }, // Lấy record mới nhất nếu có nhiều
    });
    return record;
  }

  /**
   * Cập nhật hồ sơ
   */
  async update(id: number, dto: Partial<CreateMedicalRecordDto>) {
    const record = await this.findOne(id);
    
    if (dto.diagnosis !== undefined) record.diagnosis = dto.diagnosis;
    if (dto.treatment !== undefined) record.treatment = dto.treatment;
    // Xử lý prescription: nếu là array thì convert sang JSON string
    if (dto.prescription !== undefined) {
      if (Array.isArray(dto.prescription)) {
        record.prescription = JSON.stringify(dto.prescription);
      } else {
        record.prescription = dto.prescription as any;
      }
    }
    if (dto.notes !== undefined) record.notes = dto.notes;
    
    record.updatedAt = new Date();
    return await this.repo.save(record);
  }
}

