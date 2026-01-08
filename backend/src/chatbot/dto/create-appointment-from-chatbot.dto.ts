import { ApiProperty } from '@nestjs/swagger';
import { IsString, IsNotEmpty, IsOptional, IsInt, IsDateString } from 'class-validator';

export class CreateAppointmentFromChatbotDto {
  @ApiProperty({ description: 'ID của session chat hiện tại' })
  @IsString()
  @IsNotEmpty()
  sessionId: string;

  @ApiProperty({ description: 'ID của bác sĩ muốn đặt lịch (nếu có)', required: false })
  @IsInt()
  @IsOptional()
  doctorId?: number;

  @ApiProperty({ description: 'Chuyên khoa gợi ý từ AI (nếu có)', required: false })
  @IsString()
  @IsOptional()
  specialty?: string;

  @ApiProperty({ description: 'Mức độ khẩn cấp (nếu có)', required: false })
  @IsString()
  @IsOptional()
  urgency?: 'không khẩn cấp' | 'khẩn cấp' | 'cấp cứu';

  @ApiProperty({ description: 'Thời gian đặt lịch (ISO date string)', required: false })
  @IsDateString()
  @IsOptional()
  appointmentTime?: string;

  @ApiProperty({ description: 'Ghi chú thêm (nếu có)', required: false })
  @IsString()
  @IsOptional()
  note?: string;
}


