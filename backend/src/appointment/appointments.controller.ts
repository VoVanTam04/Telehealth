import { Controller, Get, Post, Patch, Body, Param, Query, ParseIntPipe } from '@nestjs/common';
import { AppointmentsService } from './appointments.service';
import { CreateAppointmentDto } from './dto/create-appointment.dto';
import { UpdateStatusDto } from './dto/update-status.dto';
import { ListPendingQueryDto } from './dto/list-pending.query.dto';
import { ApproveAppointmentDto } from './dto/approve-appointment.dto';
import { RejectAppointmentDto } from './dto/reject-appointment.dto';
import { ProposeRescheduleDto } from './dto/propose-reschedule.dto';
import { AcceptRescheduleDto } from './dto/accept-reschedule.dto';
import { RequestRescheduleDto } from './dto/request-reschedule.dto';
import { DoctorAcceptRescheduleDto } from './dto/doctor-accept-reschedule.dto';
import { RejectRescheduleDto } from './dto/reject-reschedule.dto';
import { ListHistoryQueryDto } from './dto/list-history.query.dto';
import { AuditLog } from '../audit/audit-log.interceptor';

@Controller('appointments')
export class AppointmentsController {
  constructor(private readonly appointmentsService: AppointmentsService) {}

  // Lấy slot rảnh của bác sĩ
  @Get('doctor/:doctorId/slots')
  async getDoctorSlots(
    @Param('doctorId', ParseIntPipe) doctorId: number,
    @Query('date') date: string,
  ) {
    return this.appointmentsService.getDoctorSlots(doctorId, date);
  }

  @Post()
  create(@Body() dto: CreateAppointmentDto) {
    return this.appointmentsService.create(dto);
  }

  @Get('mine')
  findMine(
    @Query('role') role: 'patient'|'doctor',
    @Query('userId', ParseIntPipe) userId: number,
    @Query('status') status?: string,
  ) {
    return this.appointmentsService.findMine(role, userId, status);
  }

  @Get('history')
  findHistory(
    @Query('role') role: 'patient'|'doctor',
    @Query('userId', ParseIntPipe) userId: number,
    @Query() dto: ListHistoryQueryDto,
  ) {
    return this.appointmentsService.findHistory(role, userId, dto);
  }

  @Patch(':id/status')
  @AuditLog('CHANGE_APPOINTMENT_STATUS', 'appointment')
  updateStatus(
    @Param('id', ParseIntPipe) id: number,
    @Body() dto: UpdateStatusDto
  ) {
    return this.appointmentsService.updateStatus(id, dto);
  }

  @Get('pending')
  listPending(@Query() q: ListPendingQueryDto) {
    return this.appointmentsService.listPending(q);
  }

  @Get(':id/detail')
  @AuditLog('VIEW_APPOINTMENT', 'appointment')
  getDetailForDoctor(@Param('id', ParseIntPipe) id: number) {
    return this.appointmentsService.getDetailForDoctor(id);
  }

  @Patch(':id/approve')
  approve(
    @Param('id', ParseIntPipe) id: number,
    @Body() dto: ApproveAppointmentDto,
  ) {
    return this.appointmentsService.approve(id, dto);
  }

  @Patch(':id/reject')
  reject(
    @Param('id', ParseIntPipe) id: number,
    @Body() dto: RejectAppointmentDto,
  ) {
    return this.appointmentsService.reject(id, dto);
  }

  @Get('cron')
  updateExpiredAppointments() {
    return this.appointmentsService.updateExpiredAppointments();
  }

  @Get('doctor-bank-info/:doctorId')
  getDoctorBankInfo(@Param('doctorId', ParseIntPipe) doctorId: number) {
    return this.appointmentsService.getDoctorBankInfo(doctorId);
  }

  @Patch(':id/payment')
  updatePayment(
    @Param('id', ParseIntPipe) id: number,
    @Body() body: { paymentStatus: 'UNPAID' | 'PAID'; paymentRef?: string },
  ) {
    return this.appointmentsService.updatePayment(id, body);
  }

  // === HOÀN THÀNH CA KHÁM ===
  @Post(':id/complete')
  completeAppointment(
    @Param('id', ParseIntPipe) id: number,
    @Body('realEndTime') realEndTime: string,
  ) {
    return this.appointmentsService.completeAppointment(id, new Date(realEndTime));
  }

  // === BÁC SĨ ĐỒNG Ý DỜI LỊCH (gửi thông báo cho bệnh nhân) ===
  @Post('doctor-accept-reschedule')
  doctorAcceptReschedule(@Body() dto: DoctorAcceptRescheduleDto) {
    return this.appointmentsService.doctorAcceptReschedule(
      dto.appointmentIds,
      new Date(dto.realEndTime),
    );
  }

  // === BỆNH NHÂN CHẤP NHẬN DỜI ===
  @Post(':id/accept-reschedule')
  acceptReschedule(
    @Param('id', ParseIntPipe) id: number,
    @Body() dto: AcceptRescheduleDto,
  ) {
    return this.appointmentsService.acceptReschedule(id, new Date(dto.newTime));
  }

  // === BỆNH NHÂN TỪ CHỐI DỜI ===
  @Post(':id/reject-reschedule')
  rejectReschedule(
    @Param('id', ParseIntPipe) id: number,
    @Body() dto: RejectRescheduleDto,
  ) {
    return this.appointmentsService.rejectReschedule(id, dto.actor ?? 'patient');
  }

  // === BỆNH NHÂN ĐỀ XUẤT ĐỔI LỊCH ===
  @Post(':id/request-reschedule')
  requestReschedule(
    @Param('id', ParseIntPipe) id: number,
    @Body() dto: RequestRescheduleDto,
  ) {
    return this.appointmentsService.requestReschedule(
      id,
      new Date(dto.newTime),
      dto.actor ?? 'patient',
    );
  }
}
