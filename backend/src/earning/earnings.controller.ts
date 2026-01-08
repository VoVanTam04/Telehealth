// src/earnings/earnings.controller.ts
import { Controller, Get, Param, Query } from '@nestjs/common';
import { EarningsService } from './earnings.service';
import { QueryEarningsDto } from './dto/query-earnings.dto';
import { DoctorEarningsDto } from './dto/doctor-earnings.dto';

@Controller('earnings')
export class EarningsController {
  constructor(private readonly service: EarningsService) {}

  @Get('doctor/:doctorId')
  async byDoctor(
    @Param('doctorId') doctorId: string,
    @Query() q: QueryEarningsDto,
  ): Promise<DoctorEarningsDto> {
    const id = Number(doctorId) || 0;
    const from = q.from ? new Date(q.from + 'T00:00:00.000Z') : undefined;
    const to   = q.to   ? new Date(q.to   + 'T23:59:59.999Z') : undefined;
    return this.service.getDoctorEarnings(id, { from, to });
  }
}
