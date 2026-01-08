import { IsInt, IsOptional, IsString, IsDateString, IsNotEmpty, IsArray, ValidateNested } from 'class-validator';
import { Type } from 'class-transformer';

export class PrescriptionItemDto {
  @IsString()
  @IsNotEmpty()
  name: string; // Tên thuốc

  @IsString()
  @IsOptional()
  dosage?: string; // Liều lượng (ví dụ: "500mg", "1 viên")

  @IsString()
  @IsOptional()
  frequency?: string; // Tần suất (ví dụ: "2 lần/ngày", "sau ăn")

  @IsString()
  @IsOptional()
  duration?: string; // Thời gian dùng (ví dụ: "7 ngày", "2 tuần")

  @IsString()
  @IsOptional()
  note?: string; // Ghi chú
}

export class CreateMedicalRecordDto {
  @IsInt()
  @IsNotEmpty()
  appointmentId: number;

  @IsOptional()
  @IsString()
  diagnosis?: string; // Chẩn đoán

  @IsOptional()
  @IsString()
  icd10Code?: string; // Mã ICD-10 (optional)

  @IsOptional()
  @IsString()
  treatment?: string; // Điều trị

  @IsOptional()
  @IsArray()
  @ValidateNested({ each: true })
  @Type(() => PrescriptionItemDto)
  prescription?: PrescriptionItemDto[]; // Đơn thuốc structured

  @IsOptional()
  @IsString()
  notes?: string; // Ghi chú

  @IsOptional()
  @IsDateString()
  followUpDate?: string; // Lịch tái khám (ISO date string)
}

