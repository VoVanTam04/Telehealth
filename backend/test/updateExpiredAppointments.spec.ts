import * as dotenv from 'dotenv';
dotenv.config();

import { Test, TestingModule } from '@nestjs/testing';
import { AppointmentsService } from '../src/appointment/appointments.service';
import { TypeOrmModule } from '@nestjs/typeorm';
import { Appointment } from '../src/appointment/appointment.entity';
import { Repository } from 'typeorm';
import { getRepositoryToken } from '@nestjs/typeorm';
import { MailService } from '../src/mail/mail.service';

const mockMailService = {
  sendMail: jest.fn(),
};

describe('AppointmentsService - updateExpiredAppointments', () => {
  let service: AppointmentsService;
  let repo: Repository<Appointment>;

  beforeEach(async () => {
    const module: TestingModule = await Test.createTestingModule({
      imports: [
        TypeOrmModule.forRoot({
          type: 'mssql',
          host: process.env.DB_HOST,
          port: parseInt(process.env.DB_PORT || '1433', 10),
          username: process.env.DB_USER,
          password: process.env.DB_PASS,
          database: process.env.DB_NAME,
          entities: [Appointment],
          synchronize: true,
          options: {
            encrypt: false, // Set to true if using Azure SQL
          },
        }),
        TypeOrmModule.forFeature([Appointment]),
      ],
      providers: [
        AppointmentsService,
        {
          provide: MailService,
          useValue: mockMailService,
        },
      ],
    }).compile();

    service = module.get<AppointmentsService>(AppointmentsService);
    repo = module.get<Repository<Appointment>>(getRepositoryToken(Appointment));

    // Seed the database with test data
    await repo.save([
      {
        patientId: 1,
        doctorId: 2,
        appointmentTime: new Date(Date.now() - 2 * 3600 * 1000), // 2 hours ago
        status: 'PENDING',
      },
      {
        patientId: 3,
        doctorId: 4,
        appointmentTime: new Date(Date.now() - 30 * 60 * 1000), // 30 minutes ago
        status: 'CONFIRMED',
      },
    ]);
  });

  it('should update expired appointments to CANCELLED', async () => {
    const result = await service.updateExpiredAppointments();

    expect(result.updated).toBe(1);

    const updatedAppointments = await repo.find({ where: { status: 'CANCELLED' } });
    expect(updatedAppointments.length).toBe(1);
    expect(updatedAppointments[0].cancelReason).toBe('Automatically cancelled due to expiration');
  });
});