import {
  Controller,
  Post,
  Get,
  Delete,
  Body,
  Param,
  Query,
  Req,
  UseGuards,
  HttpCode,
  ParseIntPipe,
} from '@nestjs/common';
import { ApiTags, ApiBearerAuth, ApiOperation, ApiResponse } from '@nestjs/swagger';
import { ChatbotService } from './chatbot.service';
import { ChatRequestDto } from './dto/chat-request.dto';
import { ChatResponseDto } from './dto/chat-response.dto';
import { CreateAppointmentFromChatbotDto } from './dto/create-appointment-from-chatbot.dto';
import { JwtAuthGuard } from '../auth/jwt-auth.guard';

@ApiTags('Chatbot')
@ApiBearerAuth()
@Controller('chatbot')
@UseGuards(JwtAuthGuard)
export class ChatbotController {
  constructor(private readonly chatbotService: ChatbotService) {}

  @Post('start')
  @HttpCode(200)
  @ApiOperation({ summary: 'Bắt đầu conversation mới' })
  @ApiResponse({ type: ChatResponseDto })
  async startConversation(@Req() req: any, @Query('sessionId') sessionId?: string) {
    const userId = req.user.id;
    return this.chatbotService.startConversation(userId, sessionId);
  }

  @Post('chat')
  @HttpCode(200)
  @ApiOperation({ summary: 'Gửi tin nhắn cho chatbot' })
  @ApiResponse({ type: ChatResponseDto })
  async chat(@Body() dto: ChatRequestDto, @Req() req: any) {
    const userId = req.user.id;
    return this.chatbotService.chat(userId, dto);
  }

  @Get('history')
  @ApiOperation({ summary: 'Lấy lịch sử conversation' })
  @ApiResponse({ type: [ChatResponseDto] })
  async getHistory(
    @Query('sessionId') sessionId: string,
    @Query('limit') limit: number,
    @Req() req: any,
  ) {
    const userId = req.user.id;
    return this.chatbotService.getHistory(userId, sessionId, limit || 50);
  }

  @Get('sessions')
  @ApiOperation({ summary: 'Lấy danh sách sessions của user' })
  async getSessions(@Req() req: any) {
    const userId = req.user.id;
    return this.chatbotService.getSessions(userId);
  }

  @Delete('sessions/:sessionId')
  @ApiOperation({ summary: 'Xóa một session' })
  async deleteSession(@Param('sessionId') sessionId: string, @Req() req: any) {
    const userId = req.user.id;
    await this.chatbotService.deleteSession(userId, sessionId);
    return { message: 'Session đã được xóa' };
  }

  @Post('create-appointment')
  @HttpCode(200)
  @ApiOperation({ summary: 'Tạo appointment từ chatbot conversation' })
  @ApiResponse({ description: 'Appointment đã được tạo thành công' })
  async createAppointment(@Body() dto: CreateAppointmentFromChatbotDto, @Req() req: any) {
    const userId = req.user.id;
    return this.chatbotService.createAppointmentFromChatbot(userId, dto);
  }

  @Get('suggest-doctors')
  @ApiOperation({ summary: 'Lấy danh sách bác sĩ gợi ý từ AI (theo specialty)' })
  async suggestDoctors(
    @Req() req: any,
    @Query('specialty') specialty?: string,
    @Query('sessionId') sessionId?: string,
  ) {
    const userId = req.user.id;
    return this.chatbotService.suggestDoctors(userId, specialty, sessionId);
  }

  @Get('check-doctor-availability')
  @ApiOperation({ summary: 'Kiểm tra bác sĩ có lịch trống không' })
  async checkDoctorAvailability(
    @Query('doctorId', ParseIntPipe) doctorId: number,
    @Query('date') date: string,
    @Query('time') time?: string,
  ) {
    return this.chatbotService.checkDoctorAvailability(doctorId, date, time);
  }
}

