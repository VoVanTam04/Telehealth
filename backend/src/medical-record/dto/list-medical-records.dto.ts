import { IsInt, IsOptional, Min } from 'class-validator';

export class ListMedicalRecordsDto {
  @IsInt()
  @IsOptional()
  patientId?: number;

  @IsInt()
  @IsOptional()
  doctorId?: number;

  @IsInt()
  @IsOptional()
  @Min(1)
  page?: number = 1;

  @IsInt()
  @IsOptional()
  @Min(1)
  limit?: number = 20;
}

