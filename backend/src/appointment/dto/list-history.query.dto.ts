import { IsOptional, IsDateString, IsInt, Min } from 'class-validator';
import { Type } from 'class-transformer';

export class ListHistoryQueryDto {
  @IsOptional()
  @IsDateString()
  fromDate?: string; // YYYY-MM-DD

  @IsOptional()
  @IsDateString()
  toDate?: string; // YYYY-MM-DD

  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(1)
  page?: number;

  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(1)
  limit?: number;
}

