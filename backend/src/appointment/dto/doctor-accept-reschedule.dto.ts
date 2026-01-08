import { IsArray, IsInt, IsNotEmpty, IsDateString } from 'class-validator';

export class DoctorAcceptRescheduleDto {
  @IsArray()
  @IsInt({ each: true })
  @IsNotEmpty()
  appointmentIds!: number[];

  @IsNotEmpty()
  @IsDateString()
  realEndTime!: string;
}

