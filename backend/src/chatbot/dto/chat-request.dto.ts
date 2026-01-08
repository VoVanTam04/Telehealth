import { ApiProperty } from '@nestjs/swagger';
import { IsString, IsNotEmpty, IsOptional } from 'class-validator';

export class ChatRequestDto {
  @ApiProperty({
    description: 'Tin nhắn từ người dùng',
    example: 'Tôi bị đau đầu',
  })
  @IsString()
  @IsNotEmpty()
  message: string;

  @ApiProperty({
    description: 'Session ID của conversation (tự động tạo nếu không có)',
    example: 'session_1234567890_abc123',
    required: false,
  })
  @IsString()
  @IsOptional()
  sessionId?: string;
}

