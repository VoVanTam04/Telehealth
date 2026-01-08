import { IsISO8601, IsNotEmpty } from 'class-validator';

export class AcceptRescheduleDto {
  @IsNotEmpty()
  @IsISO8601()
  newTime: string;
}
