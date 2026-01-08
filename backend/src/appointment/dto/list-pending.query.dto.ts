import { IsInt, IsOptional } from 'class-validator';

export class ListPendingQueryDto {
  @IsInt()
  doctorId!: number;

  @IsOptional()
  page?: number;

  @IsOptional()
  limit?: number;
}
