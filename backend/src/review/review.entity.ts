import { Entity, PrimaryGeneratedColumn, Column, Index } from 'typeorm';

@Entity({ name: 'Reviews' })
@Index('idx_reviews_doctor', ['doctorId'])
@Index('idx_reviews_patient', ['patientId'])
@Index('idx_reviews_appointment', ['appointmentId'])
export class Review {
  @PrimaryGeneratedColumn()
  id: number;

  @Column({ type: 'int', nullable: true })
  appointmentId: number | null;

  @Column({ type: 'int' })
  doctorId: number;

  @Column({ type: 'int' })
  patientId: number;

  @Column({ type: 'int' })
  rating: number; // 1-5

  @Column({ type: 'nvarchar', length: 'MAX', nullable: true })
  comment: string | null;

  @Column({ type: 'datetime2', default: () => 'SYSUTCDATETIME()' })
  createdAt: Date;

  @Column({ type: 'datetime2', default: () => 'SYSUTCDATETIME()' })
  updatedAt: Date;
}
