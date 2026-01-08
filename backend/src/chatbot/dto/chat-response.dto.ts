import { ApiProperty } from '@nestjs/swagger';

export class RiskAssessmentDto {
  @ApiProperty({ example: 'trung bình', enum: ['thấp', 'trung bình', 'cao'] })
  riskLevel: 'thấp' | 'trung bình' | 'cao';

  @ApiProperty({ example: 0.6, description: 'Điểm nguy cơ từ 0-1' })
  riskScore: number;

  @ApiProperty({ example: 'Nên khám bác sĩ trong 24h' })
  suggestion: string;

  @ApiProperty({ example: 'Nội khoa', required: false })
  specialty?: string;

  @ApiProperty({
    example: 'không khẩn cấp',
    enum: ['không khẩn cấp', 'khẩn cấp', 'cấp cứu'],
    required: false,
  })
  urgency?: 'không khẩn cấp' | 'khẩn cấp' | 'cấp cứu';
}

export class ChatMetadataDto {
  @ApiProperty({ example: ['đau đầu', 'sốt'], required: false })
  collectedSymptoms?: string[];

  @ApiProperty({ type: RiskAssessmentDto, required: false })
  riskAssessment?: RiskAssessmentDto;
}

export class ChatResponseDto {
  @ApiProperty({ example: 'Đau đầu của bạn bắt đầu từ khi nào?' })
  message: string;

  @ApiProperty({ example: 'session_1234567890_abc123' })
  sessionId: string;

  @ApiProperty({ example: false, description: 'AI đã đánh giá nguy cơ chưa' })
  shouldEvaluate: boolean;

  @ApiProperty({ type: ChatMetadataDto, required: false })
  metadata?: ChatMetadataDto;
}

