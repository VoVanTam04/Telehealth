import { Module } from '@nestjs/common';
import { TypeOrmModule } from '@nestjs/typeorm';
import { TriageLog } from './triage-log.entity';
import { TriageService } from './triage.service';
import { TriageController } from './triage.controller';
import { GeminiClient } from '../ai/gemini.client';

@Module({
  imports: [TypeOrmModule.forFeature([TriageLog])],
  controllers: [TriageController],
  providers: [TriageService, GeminiClient],
  exports: [TriageService],
})
export class TriageModule {}
