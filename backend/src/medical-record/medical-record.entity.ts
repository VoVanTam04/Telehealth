import { Entity, PrimaryGeneratedColumn, Column } from 'typeorm';

@Entity({ name: 'MedicalRecords' })
export class MedicalRecord {
  @PrimaryGeneratedColumn() id: number;

  @Column({ type: 'int', nullable: false }) patientId: number;
  @Column({ type: 'int', nullable: false }) doctorId: number;
  @Column({ type: 'int', nullable: true }) appointmentId: number | null; // Liên kết với lịch khám

  // Thông tin khám bệnh
  @Column({ type: 'nvarchar', length: 500, nullable: true })
  chiefComplaint: string | null; // Lý do khám (từ appointment.reason)

  @Column({ type: 'nvarchar', length: 'MAX', nullable: true })
  symptoms: string | null; // Triệu chứng (từ appointment.symptoms)

  @Column({ type: 'nvarchar', length: 'MAX', nullable: true })
  diagnosis: string | null; // Chẩn đoán

  @Column({ type: 'nvarchar', length: 'MAX', nullable: true })
  treatment: string | null; // Điều trị

  @Column({ type: 'nvarchar', length: 'MAX', nullable: true })
  prescription: string | null; // Đơn thuốc (JSON string hoặc text)

  @Column({ type: 'nvarchar', length: 'MAX', nullable: true })
  notes: string | null; // Ghi chú của bác sĩ

  @Column({ type: 'nvarchar', length: 'MAX', nullable: true })
  attachments: string | null; // File đính kèm (JSON string)

  // Thông tin khám
  @Column({ type: 'datetime2', nullable: false })
  visitDate: Date; // Ngày khám

  @Column({ type: 'nvarchar', length: 50, nullable: true })
  visitType: string | null; // Loại khám: 'CONSULTATION', 'FOLLOW_UP', etc.

  // Thông tin bác sĩ khám
  @Column({ type: 'nvarchar', length: 255, nullable: true })
  doctorName: string | null; // Tên bác sĩ (lưu để dễ truy vấn)

  @Column({ type: 'nvarchar', length: 255, nullable: true })
  doctorSpecialty: string | null; // Chuyên khoa

  @Column({ type: 'datetime2', default: () => 'SYSUTCDATETIME()' })
  createdAt: Date;

  @Column({ type: 'datetime2', default: () => 'SYSUTCDATETIME()' })
  updatedAt: Date;
}

