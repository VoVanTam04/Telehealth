import { Module, forwardRef } from '@nestjs/common';
import { TypeOrmModule } from '@nestjs/typeorm';
import { HttpModule } from '@nestjs/axios';
import { ChatHistory } from './chat-history.entity';
import { ChatbotService } from './chatbot.service';
import { ChatbotController } from './chatbot.controller';
import { GeminiChatbotClient } from '../ai/gemini-chatbot.client';
import { UsersModule } from '../user/users.module';
import { MedicalRecordModule } from '../medical-record/medical-record.module';
import { AppointmentsModule } from '../appointment/appointments.module';

@Module({
  imports: [
    TypeOrmModule.forFeature([ChatHistory]),
    UsersModule,
    MedicalRecordModule, // ✅ Thêm để dùng MedicalRecordService
    forwardRef(() => AppointmentsModule), // ✅ Thêm để tạo appointment từ chatbot
    HttpModule, // Cần để dùng HttpService
  ],
  controllers: [ChatbotController],
  providers: [ChatbotService, GeminiChatbotClient],
  exports: [ChatbotService],
})
export class ChatbotModule {}

