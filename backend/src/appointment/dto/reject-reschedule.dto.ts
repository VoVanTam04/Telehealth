import { IsIn, IsOptional } from 'class-validator';

export class RejectRescheduleDto {
  @IsOptional()
  @IsIn(['doctor', 'patient'])
  actor?: 'doctor' | 'patient';
}

