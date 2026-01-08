import {
  Injectable,
  BadRequestException,
  NotFoundException,
  Logger,
} from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import {
  Repository,
  MoreThan,
  IsNull,
  Between,
  In,
} from 'typeorm';
import * as bcrypt from 'bcryptjs';
import { User } from './entities/user.entity';
import { PasswordReset } from './entities/password_reset.entity';
import { MailService } from '../mail/mail.service';
import { ListDoctorsQueryDto } from './dto/list-doctors.query.dto';
import { Appointment } from '../appointment/appointment.entity';
import { Review } from '../review/review.entity';
import { DashboardStatsDto } from './dto/dashboard-stats.dto';
import { DashboardRevenueDto, RevenueDataPoint } from './dto/dashboard-revenue.dto';

@Injectable()
export class UsersService {
  constructor(
    @InjectRepository(User) private repo: Repository<User>,
    @InjectRepository(User) private readonly userRepo: Repository<User>,
    @InjectRepository(PasswordReset) private readonly prRepo: Repository<PasswordReset>,
    @InjectRepository(Appointment) private readonly appointmentRepo: Repository<Appointment>,
    @InjectRepository(Review) private readonly reviewRepo: Repository<Review>,
    private readonly mailService: MailService,
  ) {}
  private readonly logger = new Logger(UsersService.name);

  /**
   * Helper: Hash password với bcrypt
   */
  private async hashPassword(password: string): Promise<string> {
    const saltRounds = 10;
    return await bcrypt.hash(password, saltRounds);
  }

  /**
   * Helper: Verify password (hỗ trợ cả plain-text cũ và hash mới)
   * - Nếu password trong DB là hash (bắt đầu bằng $2a$ hoặc $2b$) → dùng bcrypt.compare
   * - Nếu password trong DB là plain-text → so sánh trực tiếp (tương thích dữ liệu cũ)
   */
  async verifyPassword(plainPassword: string, storedPassword: string | null): Promise<boolean> {
    if (!storedPassword) return false;
    
    // Nếu password đã được hash (bcrypt hash bắt đầu bằng $2a$ hoặc $2b$)
    if (storedPassword.startsWith('$2a$') || storedPassword.startsWith('$2b$')) {
      return await bcrypt.compare(plainPassword, storedPassword);
    }
    
    // Tương thích với dữ liệu cũ (plain-text)
    return plainPassword === storedPassword;
  }

  /**
   * Helper: Check xem password đã được hash chưa
   */
  private isPasswordHashed(password: string | null): boolean {
    if (!password) return false;
    return password.startsWith('$2a$') || password.startsWith('$2b$');
  }

  /**
   * Migrate password từ plain-text sang hash (tự động khi login)
   */
  async migratePasswordToHash(userId: number, plainPassword: string): Promise<void> {
    const user = await this.userRepo.findOne({ where: { id: userId } });
    if (!user) return;
    
    // Chỉ migrate nếu password chưa được hash
    if (user.password && !this.isPasswordHashed(user.password)) {
      user.password = await this.hashPassword(plainPassword);
      await this.userRepo.save(user);
      this.logger.log(`Migrated password to hash for user ${userId}`);
    }
  }
  // Lấy tất cả người dùng (demo/dev)
  findAll(): Promise<User[]> {
    return this.userRepo.find();
  }

  // Lấy 1 user theo id
  findOne(id: number): Promise<User | null> {
    return this.userRepo.findOne({ where: { id } });
  }

  // Lấy 1 user theo email
  findByEmail(email: string): Promise<User | null> {
    return this.userRepo.findOne({ where: { email } });
  }

  // Tạo user mới - hash password trước khi lưu
  async create(userData: Partial<User>): Promise<User> {
    try {
      // Hash password nếu có
      if (userData.password) {
        userData.password = await this.hashPassword(userData.password);
      }
      
      const user = this.userRepo.create(userData);
      return await this.userRepo.save(user);
    } catch (e: any) {
      // Bắt lỗi unique email để trả message dễ hiểu
      if (
        e?.code === '23505' ||
        `${e?.message}`.includes('UNIQUE') ||
        `${e?.message}`.includes('unique')
      ) {
        throw new BadRequestException('Email đã tồn tại');
      }
      throw e;
    }
  }

  async updateFcmToken(userId: number, token: string) {
    await this.repo.update(userId, { fcmToken: token });
    this.logger.debug(`updateFcmToken user=${userId} saved.len=${token.length}`);
  }

  async clearFcmToken(userId: number) {
    await this.repo.update(userId, { fcmToken: null });
    this.logger.debug(`clearFcmToken user=${userId}`);
  }

  async findById(id: number) {
    return this.repo.findOne({ where: { id } });
  }
  // Cập nhật profile (bệnh nhân/bác sĩ dùng chung)
 async updateUserProfile(id: number, data: any): Promise<User> {
  const user = await this.userRepo.findOne({ where: { id } });
  if (!user) throw new NotFoundException('Không tìm thấy người dùng');

  const trim = (v: any) => (typeof v === 'string' ? v.trim() : v);

  user.name = trim(data.name) ?? user.name;
  user.email = trim(data.email) ?? user.email;
  user.avatar = trim(data.avatar) ?? user.avatar;
  user.gender = trim(data.gender) ?? user.gender;
  user.birthday = data.birthday ? new Date(data.birthday) : user.birthday;
  user.phone = trim(data.phone) ?? user.phone;
  user.address = trim(data.address) ?? user.address;
  user.specialty = trim(data.specialty) ?? user.specialty;
  user.fee = data.fee ?? user.fee;
  user.bank = trim(data.bank) ?? user.bank;
  user.bankAccount = trim(data.bankAccount) ?? user.bankAccount;
  user.city = trim(data.city) ?? user.city;

  // ====== NEW: giờ làm việc & bước slot ======
  const normHHMM = (v?: any) => {
    if (typeof v !== 'string') return undefined;
    const m = v.trim().match(/^(\d{1,2}):(\d{2})$/);
    if (!m) return undefined;
    const h = Math.max(0, Math.min(23, parseInt(m[1], 10)));
    const mm = Math.max(0, Math.min(59, parseInt(m[2], 10)));
    return `${String(h).padStart(2, '0')}:${String(mm).padStart(2, '0')}`;
  };

  const wsRaw = data.workStart;
  const weRaw = data.workEnd;

  if (wsRaw !== undefined) {
    const ws = normHHMM(wsRaw);
    if (!ws) throw new BadRequestException('workStart phải dạng HH:mm');
    user.workStart = ws;
  }
  if (weRaw !== undefined) {
    const we = normHHMM(weRaw);
    if (!we) throw new BadRequestException('workEnd phải dạng HH:mm');
    user.workEnd = we;
  }

  // Chỉ check khi 2 giá trị đều hiện hữu (sau khi cập nhật)
  if (user.workStart && user.workEnd) {
    const toMin = (s: string) => parseInt(s.slice(0, 2), 10) * 60 + parseInt(s.slice(3, 5), 10);
    if (toMin(user.workStart) >= toMin(user.workEnd)) {
      throw new BadRequestException('workStart phải nhỏ hơn workEnd');
    }
  }

  if (data.slotIntervalMin !== undefined) {
    const step = Number(data.slotIntervalMin);
    if (!Number.isFinite(step)) {
      throw new BadRequestException('slotIntervalMin phải là số');
    }
    user.slotIntervalMin = Math.max(10, Math.min(180, Math.trunc(step)));
  }

  // ====== NEW: Thông tin bổ sung cho hồ sơ bác sĩ ======
  if (data.bio !== undefined) {
    user.bio = trim(data.bio);
  }
  if (data.experienceYears !== undefined) {
    const exp = Number(data.experienceYears);
    if (Number.isFinite(exp) && exp >= 0) {
      user.experienceYears = Math.trunc(exp);
    }
  }
  if (data.qualifications !== undefined) {
    user.qualifications = trim(data.qualifications);
  }

  try {
    return await this.userRepo.save(user);
  } catch (e: any) {
    // Bắt lỗi unique email cho dễ hiểu
    const msg = `${e?.message ?? ''}`.toLowerCase();
    if (e?.code === '23505' || msg.includes('unique') || msg.includes('duplicate')) {
      throw new BadRequestException('Email đã tồn tại');
    }
    throw e;
  }
}


  // Lọc user theo role (vd: tất cả bác sĩ)
  findByRole(role: string): Promise<User[]> {
    return this.userRepo.find({ where: { role } });
  }

  // Đổi mật khẩu tức thời (yêu cầu nhập oldPassword) - hash password mới
  async changePassword(email: string, oldPassword: string, newPassword: string) {
    const user = await this.userRepo.findOne({ where: { email } });
    if (!user) throw new NotFoundException('Người dùng không tồn tại');

    // Verify password cũ (hỗ trợ cả plain-text và hash)
    const isOldPasswordValid = await this.verifyPassword(oldPassword, user.password);
    if (!isOldPasswordValid) {
      throw new BadRequestException('Mật khẩu cũ không đúng');
    }

    // Hash password mới trước khi lưu
    user.password = await this.hashPassword(newPassword);
    await this.userRepo.save(user);

    // Gửi email thông báo (không chặn flow khi mail lỗi)
    try {
      await this.mailService.sendPasswordReset(
        email,
        'Mật khẩu của bạn đã được thay đổi thành công.',
      );
    } catch {
      // bỏ qua lỗi mail để tránh ảnh hưởng trải nghiệm
    }

    return { message: 'Đổi mật khẩu thành công' };
  }

  // B1: Yêu cầu mã reset (gửi mail code 4–6 số). Không lộ sự tồn tại email.
  async requestPasswordReset(email: string, ip?: string) {
    const user = await this.userRepo.findOne({ where: { email } });
    if (!user) return; // tránh lộ email

    // Sinh mã 6 số (có thể đổi thành 4–6 tuỳ ý)
    const code = ('' + Math.floor(100000 + Math.random() * 900000)).slice(-6);
    const codeHash = await bcrypt.hash(code, 10);

    // Tạo bản ghi password_resets (hạn 10 phút)
    const pr = this.prRepo.create({
      userId: user.id,
      codeHash,
      expiresAt: new Date(Date.now() + 10 * 60 * 1000),
      requestIp: ip,
    });
    await this.prRepo.save(pr);

    // Gửi email code (tái dùng sendPasswordReset cho nội dung mã)
    try {
      await this.mailService.sendPasswordReset(
        email,
        `Mã xác nhận đổi mật khẩu của bạn là ${code}. Mã có hiệu lực trong 10 phút.`,
      );
    } catch {
      // tránh làm fail cả flow nếu SMTP chưa cấu hình
    }
  }

  // B2: Đổi mật khẩu bằng code (verify code hợp lệ & chưa hết hạn), sau đó invalidate
  async resetPassword(email: string, code: string, newPassword: string) {
    const user = await this.userRepo.findOne({ where: { email } });
    if (!user) throw new BadRequestException('Invalid code');

    // Lấy reset record mới nhất còn hạn & chưa dùng
    const pr = await this.prRepo.findOne({
      where: {
        userId: user.id,
        usedAt: IsNull(),
        expiresAt: MoreThan(new Date()),
      },
      order: { createdAt: 'DESC' },
    });
    if (!pr) throw new BadRequestException('Invalid or expired code');

    // So sánh code người dùng nhập với codeHash
    const ok = await bcrypt.compare(code, pr.codeHash);
    if (!ok) {
      // tăng attempt_count để theo dõi brute-force (dùng QB để tránh lỗi cú pháp)
      await this.prRepo
        .createQueryBuilder()
        .update(PasswordReset)
        .set({ attemptCount: () => 'attempt_count + 1' })
        .where('id = :id', { id: pr.id })
        .execute();

      throw new BadRequestException('Invalid code');
    }

    // Hash password mới trước khi lưu
    user.password = await this.hashPassword(newPassword);
    await this.userRepo.save(user);

    // Invalidate mã (đánh dấu đã dùng)
    await this.prRepo.update(pr.id, { usedAt: new Date() });
  }

  /**
   * Phân trang + tìm kiếm/bộ lọc danh sách bác sĩ.
   * Trả về { data: User[], meta: { page, size, total, totalPages, sort, order, filters } }
   */
  async findDoctorsPaginated(qp: ListDoctorsQueryDto) {
    const {
      q,
      city,
      specialty,
      minFee,
      maxFee,
      sort = 'id',
      order = 'DESC',
      page,
      size,
    } = qp;

    // QueryBuilder lọc theo role = doctor
    const qb = this.userRepo
      .createQueryBuilder('u')
      .where('u.role = :role', { role: 'doctor' });

    // Tìm kiếm full-text đơn giản trên name/specialty/city
    if (q && q.trim()) {
      qb.andWhere(
        '(LOWER(u.name) LIKE LOWER(:kw) OR LOWER(u.specialty) LIKE LOWER(:kw) OR LOWER(u.city) LIKE LOWER(:kw))',
        { kw: `%${q.trim()}%` },
      );
    }

    // Lọc city
    if (city && city.trim()) {
      qb.andWhere('LOWER(u.city) = LOWER(:city)', { city: city.trim() });
    }

    // Lọc chuyên khoa
    if (specialty && specialty.trim()) {
      qb.andWhere('LOWER(u.specialty) = LOWER(:spec)', { spec: specialty.trim() });
    }

    // Khoảng phí
    if (minFee != null) {
      qb.andWhere('u.fee >= :minFee', { minFee });
    }
    if (maxFee != null) {
      qb.andWhere('u.fee <= :maxFee', { maxFee });
    }

    // Map sort an toàn
    const sortMap: Record<string, string> = {
      id: 'u.id',
      name: 'u.name',
      fee: 'u.fee',
    };
    qb.orderBy(sortMap[sort] ?? 'u.id', (order as 'ASC' | 'DESC') ?? 'DESC');

    // Tính tổng & phân trang
    const total = await qb.getCount();
    const pageNum = Number(page) && Number(page) > 0 ? Number(page) : 1;
    const sizeNum =
      Number(size) && Number(size) > 0 ? Number(size) : total || 10;
    const skip = (pageNum - 1) * sizeNum;

    const data = await qb.skip(skip).take(sizeNum).getMany();

    return {
      data,
      meta: {
        page: pageNum,
        size: sizeNum,
        total,
        totalPages: Math.max(1, Math.ceil(total / sizeNum)),
        sort,
        order,
        filters: { q, city, specialty, minFee, maxFee },
      },
    };
  }

  /**
   * Lấy dashboard stats cho bác sĩ
   */
  async getDashboardStats(doctorId: number): Promise<DashboardStatsDto> {
    const now = new Date();
    const todayStart = new Date(now.getFullYear(), now.getMonth(), now.getDate());
    const todayEnd = new Date(todayStart);
    todayEnd.setHours(23, 59, 59, 999);

    // This week (Monday to Sunday)
    const weekStart = new Date(todayStart);
    const dayOfWeek = weekStart.getDay();
    const diff = weekStart.getDate() - dayOfWeek + (dayOfWeek === 0 ? -6 : 1); // Adjust to Monday
    weekStart.setDate(diff);
    weekStart.setHours(0, 0, 0, 0);
    const weekEnd = new Date(weekStart);
    weekEnd.setDate(weekStart.getDate() + 6);
    weekEnd.setHours(23, 59, 59, 999);

    // This month
    const monthStart = new Date(now.getFullYear(), now.getMonth(), 1);
    const monthEnd = new Date(now.getFullYear(), now.getMonth() + 1, 0, 23, 59, 59, 999);

    // Helper function để tính stats trong khoảng thời gian
    const getStatsInRange = async (from: Date, to: Date) => {
      const [appointments, revenue] = await Promise.all([
        this.appointmentRepo.count({
          where: {
            doctorId,
            appointmentTime: Between(from, to),
            status: 'COMPLETED',
          },
        }),
        this.appointmentRepo
          .createQueryBuilder('a')
          .select('COALESCE(SUM(a.amount), 0)', 'sum')
          .where('a.doctorId = :doctorId', { doctorId })
          .andWhere('a.paymentStatus = :ps', { ps: 'PAID' })
          .andWhere('a.appointmentTime >= :from', { from })
          .andWhere('a.appointmentTime <= :to', { to })
          .getRawOne<{ sum: string }>(),
      ]);
      return {
        appointments,
        revenue: Number(revenue?.sum ?? 0),
      };
    };

    // Total stats
    const totalStats = await getStatsInRange(new Date(0), new Date());

    // Waiting room stats (chỉ dùng status hiện có)
    const [unpaid, pending] = await Promise.all([
      this.appointmentRepo.count({
        where: {
          doctorId,
          paymentStatus: 'UNPAID',
          status: 'CONFIRMED',
        },
      }),
      this.appointmentRepo.count({
        where: {
          doctorId,
          status: 'PENDING',
        },
      }),
    ]);

    // Alerts
    const upcoming30Min = new Date(now.getTime() + 30 * 60 * 1000);
    const [pendingApprovals, pendingPayments, upcomingIn30Min] = await Promise.all([
      this.appointmentRepo.count({
        where: {
          doctorId,
          status: 'PENDING',
        },
      }),
      this.appointmentRepo.count({
        where: {
          doctorId,
          paymentStatus: 'UNPAID',
          status: 'CONFIRMED',
        },
      }),
      this.appointmentRepo.count({
        where: {
          doctorId,
          status: 'CONFIRMED',
          appointmentTime: Between(now, upcoming30Min),
        },
      }),
    ]);

    return {
      today: await getStatsInRange(todayStart, todayEnd),
      thisWeek: await getStatsInRange(weekStart, weekEnd),
      thisMonth: await getStatsInRange(monthStart, monthEnd),
      total: totalStats,
      waitingRoom: {
        checkedIn: 0, // Sẽ thêm sau khi có CHECKED_IN status
        unpaid,
        pending,
      },
      alerts: {
        pendingApprovals,
        pendingPayments,
        upcomingIn30Min,
      },
    };
  }

  /**
   * Lấy revenue data cho charts
   */
  async getDashboardRevenue(doctorId: number): Promise<DashboardRevenueDto> {
    const now = new Date();

    // Last 7 days
    const last7Days: RevenueDataPoint[] = [];
    for (let i = 6; i >= 0; i--) {
      const date = new Date(now);
      date.setDate(date.getDate() - i);
      const dayStart = new Date(date.getFullYear(), date.getMonth(), date.getDate());
      const dayEnd = new Date(dayStart);
      dayEnd.setHours(23, 59, 59, 999);

      const [revenue, appointments] = await Promise.all([
        this.appointmentRepo
          .createQueryBuilder('a')
          .select('COALESCE(SUM(a.amount), 0)', 'sum')
          .where('a.doctorId = :doctorId', { doctorId })
          .andWhere('a.paymentStatus = :ps', { ps: 'PAID' })
          .andWhere('a.appointmentTime >= :from', { from: dayStart })
          .andWhere('a.appointmentTime <= :to', { to: dayEnd })
          .getRawOne<{ sum: string }>(),
        this.appointmentRepo.count({
          where: {
            doctorId,
            appointmentTime: Between(dayStart, dayEnd),
            status: 'COMPLETED',
          },
        }),
      ]);

      last7Days.push({
        date: dayStart.toISOString().split('T')[0],
        revenue: Number(revenue?.sum ?? 0),
        appointments,
      });
    }

    // Last 4 weeks
    const byWeek: RevenueDataPoint[] = [];
    for (let i = 3; i >= 0; i--) {
      const weekStart = new Date(now);
      weekStart.setDate(weekStart.getDate() - (i * 7 + weekStart.getDay() - 1));
      weekStart.setHours(0, 0, 0, 0);
      const weekEnd = new Date(weekStart);
      weekEnd.setDate(weekStart.getDate() + 6);
      weekEnd.setHours(23, 59, 59, 999);

      const [revenue, appointments] = await Promise.all([
        this.appointmentRepo
          .createQueryBuilder('a')
          .select('COALESCE(SUM(a.amount), 0)', 'sum')
          .where('a.doctorId = :doctorId', { doctorId })
          .andWhere('a.paymentStatus = :ps', { ps: 'PAID' })
          .andWhere('a.appointmentTime >= :from', { from: weekStart })
          .andWhere('a.appointmentTime <= :to', { to: weekEnd })
          .getRawOne<{ sum: string }>(),
        this.appointmentRepo.count({
          where: {
            doctorId,
            appointmentTime: Between(weekStart, weekEnd),
            status: 'COMPLETED',
          },
        }),
      ]);

      byWeek.push({
        date: `Week ${i + 1}`,
        revenue: Number(revenue?.sum ?? 0),
        appointments,
      });
    }

    // Last 6 months
    const byMonth: RevenueDataPoint[] = [];
    for (let i = 5; i >= 0; i--) {
      const monthStart = new Date(now.getFullYear(), now.getMonth() - i, 1);
      const monthEnd = new Date(now.getFullYear(), now.getMonth() - i + 1, 0, 23, 59, 59, 999);

      const [revenue, appointments] = await Promise.all([
        this.appointmentRepo
          .createQueryBuilder('a')
          .select('COALESCE(SUM(a.amount), 0)', 'sum')
          .where('a.doctorId = :doctorId', { doctorId })
          .andWhere('a.paymentStatus = :ps', { ps: 'PAID' })
          .andWhere('a.appointmentTime >= :from', { from: monthStart })
          .andWhere('a.appointmentTime <= :to', { to: monthEnd })
          .getRawOne<{ sum: string }>(),
        this.appointmentRepo.count({
          where: {
            doctorId,
            appointmentTime: Between(monthStart, monthEnd),
            status: 'COMPLETED',
          },
        }),
      ]);

      byMonth.push({
        date: monthStart.toLocaleDateString('vi-VN', { month: 'short', year: 'numeric' }),
        revenue: Number(revenue?.sum ?? 0),
        appointments,
      });
    }

    return {
      last7Days,
      byWeek,
      byMonth,
    };
  }

  /**
   * Lấy lịch hôm nay cho bác sĩ
   */
  async getTodaySchedule(doctorId: number) {
    const now = new Date();
    const todayStart = new Date(now.getFullYear(), now.getMonth(), now.getDate());
    const todayEnd = new Date(todayStart);
    todayEnd.setHours(23, 59, 59, 999);

    const appointments = await this.appointmentRepo.find({
      where: {
        doctorId,
        appointmentTime: Between(todayStart, todayEnd),
        status: In(['PENDING', 'CONFIRMED', 'COMPLETED']),
      },
      order: {
        appointmentTime: 'ASC',
      },
    });

    return appointments.map((a) => ({
      id: a.id,
      appointmentTime: a.appointmentTime,
      status: a.status,
      paymentStatus: a.paymentStatus,
      amount: a.amount,
      reason: a.reason,
      patientId: a.patientId,
    }));
  }

  /**
   * Lấy thông tin bác sĩ kèm rating và số lượt khám
   */
  async getDoctorWithStats(doctorId: number) {
    const doctor = await this.userRepo.findOne({ where: { id: doctorId, role: 'doctor' } });
    if (!doctor) {
      throw new NotFoundException('Doctor not found');
    }

    // Tính số lượt khám đã hoàn thành
    const completedCount = await this.appointmentRepo.count({
      where: { doctorId, status: 'COMPLETED' },
    });

    // Tính rating trung bình
    const reviews = await this.reviewRepo.find({
      where: { doctorId },
      select: ['rating'],
    });

    let averageRating = 0;
    let totalReviews = 0;
    if (reviews.length > 0) {
      const totalRating = reviews.reduce((sum, r) => sum + r.rating, 0);
      averageRating = Math.round((totalRating / reviews.length) * 10) / 10;
      totalReviews = reviews.length;
    }

    return {
      ...doctor,
      completedAppointments: completedCount,
      averageRating,
      totalReviews,
    };
  }
}
