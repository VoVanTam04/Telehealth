import {
  IsInt, IsDateString, IsOptional, IsString, Min, IsNotEmpty, IsArray, ValidateNested,
} from 'class-validator';
import { Type } from 'class-transformer';

class AttachmentDto {
  @IsString() name!: string;
  @IsString() url!: string;
  @IsOptional() @IsString() type?: string;
}

export class CreateAppointmentDto {
  @IsInt()
  patientId!: number;

  @IsInt()
  doctorId!: number;

  // Expect ISO date string from client (e.g. 2025-10-21T08:30:00)
  @IsNotEmpty()
  @IsDateString()
  appointmentTime!: string | Date;

  // ❗ Lý do khám (bắt buộc)
  @IsNotEmpty()
  @IsString()
  reason!: string;

  // Tuỳ chọn
  @IsOptional() @IsString()
  symptoms?: string;

  @IsOptional() @IsString()
  note?: string;

  @IsOptional() @IsInt() @Min(0)
  amount?: number;

  @IsOptional() @IsString()
  triageId?: string;

  // Đính kèm
  @IsOptional() @IsArray() @ValidateNested({ each: true }) @Type(() => AttachmentDto)
  attachments?: AttachmentDto[];
}
