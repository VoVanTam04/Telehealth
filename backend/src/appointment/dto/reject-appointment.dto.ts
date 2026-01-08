import { IsNotEmpty, IsString } from 'class-validator';

export class RejectAppointmentDto {
  @IsNotEmpty()
  @IsString()
  rejectReason!: string;
}
