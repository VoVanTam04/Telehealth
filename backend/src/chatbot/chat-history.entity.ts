import { Entity, Column, PrimaryGeneratedColumn, CreateDateColumn, ManyToOne, JoinColumn, Index } from 'typeorm';
import { User } from '../user/entities/user.entity';

@Entity('ChatHistory')
@Index(['userId'])
@Index(['sessionId'])
@Index(['sessionId', 'createdAt'])
export class ChatHistory {
  @PrimaryGeneratedColumn('uuid')
  id: string;

  @Column({ type: 'int' })
  userId: number;

  @Column({ length: 100 })
  sessionId: string;

  @Column({ length: 20 })
  role: 'user' | 'assistant';

  @Column({ type: 'nvarchar', length: 'MAX' })
  message: string;

  @Column({ type: 'nvarchar', length: 'MAX', nullable: true })
  metadata?: string; // JSON string: { collectedSymptoms, riskAssessment, etc }

  @CreateDateColumn()
  createdAt: Date;

  @ManyToOne(() => User)
  @JoinColumn({ name: 'userId' })
  user: User;
}

