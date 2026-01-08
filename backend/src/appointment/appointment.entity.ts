import { Entity, PrimaryGeneratedColumn, Column } from 'typeorm';

@Entity({ name: 'Appointments' })
export class Appointment {
  @PrimaryGeneratedColumn() id: number;

  @Column({ type: 'int', nullable: true }) patientId: number | null;
  @Column({ type: 'int', nullable: true }) doctorId: number | null;

  @Column({ type: 'datetime2', nullable: true }) appointmentTime: Date | null;

  // Thông tin BN nhập khi đặt lịch
  @Column({ type: 'nvarchar', length: 500, nullable: true })
  reason: string | null;

  @Column({ type: 'nvarchar', length: 'MAX', nullable: true })
  symptoms: string | null;

  @Column({ type: 'nvarchar', length: 'MAX', nullable: true })
  note: string | null;

  // Danh sách file đính kèm (lưu JSON string)
  @Column({ type: 'nvarchar', length: 'MAX', nullable: true })
  attachments: string | null;

  @Column({ type: 'int', nullable: true })
  amount: number | null;

  @Column({ type: 'nvarchar', length: 20, default: 'UNPAID' })
  paymentStatus: string;

  @Column({ type: 'nvarchar', length: 100, nullable: true })
  paymentRef: string | null;

  @Column({ type: 'nvarchar', length: 20, default: 'PENDING' })
  status: string;

  // Ghi chú của bác sĩ khi duyệt
  @Column({ type: 'nvarchar', length: 'MAX', nullable: true })
  doctorComment: string | null;

  @Column({ type: 'nvarchar', length: 255, nullable: true })
  cancelReason: string | null;

  @Column({ type: 'nvarchar', length: 255, nullable: true })
  rejectReason: string | null;

  @Column({ type: 'nvarchar', length: 36, nullable: true })
  triageId: string | null;

  @Column({ type: 'nvarchar', length: 50, nullable: true })
  doctorBank: string | null;

  @Column({ type: 'nvarchar', length: 50, nullable: true })
  doctorBankAccount: string | null;

  // Thời gian thực tế hoàn thành ca khám
  @Column({ type: 'datetime2', nullable: true })
  realEndTime: Date | null;

  @Column({ type: 'datetime2', default: () => 'SYSUTCDATETIME()' })
  createdAt: Date;

  @Column({ type: 'datetime2', default: () => 'SYSUTCDATETIME()' })
  updatedAt: Date;

  //Thông tin yêu cầu dời lịch
  @Column({ 
    type: 'bit', 
    default: false,
    transformer: { 
      to: (value: boolean | null | undefined) => value === true ? 1 : 0, 
      from: (value: number | boolean | null | undefined) => {
        if (value === null || value === undefined) return false;
        if (typeof value === 'boolean') return value;
        return value === 1;
      }
    } 
  })
  rescheduleRequested: boolean;

  @Column({ type: 'varchar', nullable: true })
  reschedulePatientResponse: 'PENDING' | 'ACCEPTED' | 'DECLINED';

  @Column({ type: 'datetime', nullable: true })
  rescheduleRequestedAt: Date;

  @Column({ type: 'datetime2', nullable: true })
  rescheduleExpiresAt: Date | null; // Thời gian hết hạn đề xuất (5 phút sau khi đề xuất)

  // Thời gian đã gửi thông báo nhắc lịch (để tránh gửi nhiều lần)
  @Column({ type: 'datetime2', nullable: true })
  reminderSentAt: Date | null;
}
