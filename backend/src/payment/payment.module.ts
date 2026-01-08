import { Module } from '@nestjs/common';
import { TypeOrmModule } from '@nestjs/typeorm';
import { HttpModule } from '@nestjs/axios';
import { PaymentController } from './payment.controller';
import { PaymentService } from './payment.service';
import { Appointment } from '../appointment/appointment.entity';
import { AppointmentsModule } from '../appointment/appointments.module';

@Module({
  imports: [
    TypeOrmModule.forFeature([Appointment]),
    AppointmentsModule, // Để sử dụng AppointmentsService
    HttpModule, // Để gọi API payOS
  ],
  controllers: [PaymentController],
  providers: [PaymentService],
  exports: [PaymentService],
})
export class PaymentModule {}

