import { IsOptional, IsString } from 'class-validator';

export class ApproveAppointmentDto {
  @IsOptional()
  @IsString()
  doctorComment?: string;
}
