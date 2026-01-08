import { IsISO8601, IsIn, IsNotEmpty, IsOptional } from 'class-validator';

export class RequestRescheduleDto {
  @IsNotEmpty()
  @IsISO8601()
  newTime: string;

  @IsOptional()
  @IsIn(['patient', 'doctor'])
  actor?: 'patient' | 'doctor';
}




