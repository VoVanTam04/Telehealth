import { Entity, PrimaryGeneratedColumn, Column } from 'typeorm';

@Entity({ name: 'AuditLogs' })
export class AuditLog {
  @PrimaryGeneratedColumn()
  id: number;

  @Column({ type: 'int', nullable: true })
  userId: number | null; // Người thực hiện (nullable nếu là guest)

  @Column({ type: 'nvarchar', length: 100, nullable: false })
  action: string; // 'VIEW_PATIENT_RECORD' | 'DOWNLOAD_FILE' | 'VIEW_NOTE' | 'CHANGE_APPOINTMENT_STATUS' | 'VIEW_APPOINTMENT' | ...

  @Column({ type: 'nvarchar', length: 50, nullable: false })
  resourceType: string; // 'appointment' | 'patient' | 'file' | 'note' | 'medical_record'

  @Column({ type: 'int', nullable: true })
  resourceId: number | null; // ID của resource

  @Column({ type: 'nvarchar', length: 45, nullable: true })
  ipAddress: string | null; // IP của request

  @Column({ type: 'nvarchar', length: 500, nullable: true })
  userAgent: string | null; // Browser/device info

  @Column({ type: 'nvarchar', length: 'MAX', nullable: true })
  metadata: string | null; // JSON: thông tin bổ sung

  @Column({ type: 'datetime2', default: () => 'SYSUTCDATETIME()' })
  createdAt: Date;
}


