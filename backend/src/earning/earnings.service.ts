// src/earning/earnings.service.ts  (hoặc src/earnings/earnings.service.ts)
import { Injectable } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { Repository } from 'typeorm';
import { Appointment } from '../appointment/appointment.entity';
import { DoctorEarningsDto, DoctorTransactionDto } from './dto/doctor-earnings.dto';

type Range = { from?: Date; to?: Date };

@Injectable()
export class EarningsService {
  constructor(@InjectRepository(Appointment) private repo: Repository<Appointment>) {}

  private applyRange(qb: any, range?: Range, column: 'appointmentTime' | 'updatedAt' = 'appointmentTime') {
    if (!range) return;
    if (range.from) qb.andWhere(`a.${column} >= :from`, { from: range.from });
    if (range.to) qb.andWhere(`a.${column} <= :to`, { to: range.to });
  }

  async getDoctorEarnings(doctorId: number, range?: Range): Promise<DoctorEarningsDto> {
    // === List giao dịch ===
    // Sửa: join trực tiếp với bảng Users thay vì relation (vì Appointment không có relation patient)
    const qbList = this.repo
      .createQueryBuilder('a')
      .leftJoin('Users', 'p', 'p.id = a.patientId') // Join với bảng Users
      .select([
        'a.id AS id',
        'a.appointmentTime AS at',
        'a.updatedAt AS updatedAt', // Dùng updatedAt thay vì paidAt
        'a.amount AS amount',
        'a.paymentStatus AS paymentStatus',
        'p.name AS patientName',
      ])
      .where('a.doctorId = :doctorId', { doctorId })
      .orderBy('a.appointmentTime', 'DESC'); // Sắp xếp theo appointmentTime

    this.applyRange(qbList, range, 'appointmentTime');

    const raw = await qbList.getRawMany<{
      id: number;
      at: Date;
      updatedAt: Date;
      amount: number | null;
      paymentStatus: string;
      patientName: string | null;
    }>();

    const transactions: DoctorTransactionDto[] = raw.map((r) => ({
      id: r.id,
      // Nếu đã thanh toán, dùng updatedAt (khi paymentStatus được update), nếu không dùng appointmentTime
      date: (r.paymentStatus === 'PAID' ? r.updatedAt : r.at).toISOString(),
      amount: r.amount ?? 0,
      paymentStatus: (r.paymentStatus as any) ?? 'PENDING',
      patientName: r.patientName ?? 'Bệnh nhân',
    }));

    // === Tổng doanh thu (PAID) ===
    const qbSum = this.repo
      .createQueryBuilder('a')
      .select('COALESCE(SUM(a.amount),0)', 'sum')
      .where('a.doctorId = :doctorId', { doctorId })
      .andWhere('a.paymentStatus = :ps', { ps: 'PAID' });

    this.applyRange(qbSum, range, 'appointmentTime');

    const sumRow = await qbSum.getRawOne<{ sum: string }>();
    const total = Number(sumRow?.sum ?? 0); // ✅ safe

    // === Đếm đã khám (COMPLETED) ===
    const qbCompleted = this.repo
      .createQueryBuilder('a')
      .select('COUNT(1)', 'c')
      .where('a.doctorId = :doctorId', { doctorId })
      .andWhere('a.status = :st', { st: 'COMPLETED' });
    this.applyRange(qbCompleted, range, 'appointmentTime');
    const completedRow = await qbCompleted.getRawOne<{ c: string }>();
    const completedCount = Number(completedRow?.c ?? 0); // ✅ safe

    // === Đếm chờ thanh toán (tất cả các trường hợp chưa thanh toán: UNPAID, PENDING, hoặc bất kỳ giá trị nào khác PAID) ===
    const qbPending = this.repo
      .createQueryBuilder('a')
      .select('COUNT(1)', 'c')
      .where('a.doctorId = :doctorId', { doctorId })
      .andWhere('a.paymentStatus != :ps', { ps: 'PAID' }); // Đếm tất cả các trường hợp chưa thanh toán
    this.applyRange(qbPending, range, 'appointmentTime');
    const pendingRow = await qbPending.getRawOne<{ c: string }>();
    const pendingCount = Number(pendingRow?.c ?? 0); // ✅ safe

    return { total, completedCount, pendingCount, transactions };
  }
}
