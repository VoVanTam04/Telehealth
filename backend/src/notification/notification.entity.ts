import { Entity, PrimaryGeneratedColumn, Column, Index } from 'typeorm';

@Index('idx_notification_user', ['userId'])
@Index('idx_notification_read', ['isRead'])
@Index('idx_notification_created', ['createdAt'])
@Entity({ name: 'Notifications' })
export class Notification {
  @PrimaryGeneratedColumn()
  id: number;

  @Column({ type: 'int' })
  userId: number; // User nhận thông báo

  @Column({ type: 'nvarchar', length: 200 })
  title: string; // Tiêu đề thông báo

  @Column({ type: 'nvarchar', length: 'MAX', nullable: true })
  body: string | null; // Nội dung thông báo

  @Column({ type: 'nvarchar', length: 50, nullable: true })
  type: string | null; // Loại: 'appointment_status', 'appointment_early_join', 'message', 'system', etc.

  @Column({ type: 'nvarchar', length: 'MAX', nullable: true })
  data: string | null; // JSON string chứa metadata (appointmentId, status, etc.)

  @Column({ type: 'bit', default: false })
  isRead: boolean; // Đã đọc chưa

  @Column({ 
    type: 'datetime2', 
    default: () => 'DATEADD(HOUR, 7, GETUTCDATE())',
  })
  createdAt: Date;

  @Column({ 
    type: 'datetime2', 
    nullable: true,
  })
  readAt: Date | null;
}


