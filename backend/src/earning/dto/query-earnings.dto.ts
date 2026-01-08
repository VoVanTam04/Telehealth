// src/earnings/dto/query-earnings.dto.ts
import { IsOptional, IsString } from 'class-validator';

export class QueryEarningsDto {
  @IsOptional() @IsString() from?: string; // 'YYYY-MM-DD'
  @IsOptional() @IsString() to?: string;   // 'YYYY-MM-DD'
}
