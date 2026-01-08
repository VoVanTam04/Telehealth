import { Injectable, Logger, NotFoundException, BadRequestException, Inject, forwardRef } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { Repository } from 'typeorm';
import { ChatHistory } from './chat-history.entity';
import { GeminiChatbotClient, ChatMessage } from '../ai/gemini-chatbot.client';
import { UsersService } from '../user/users.service';
import { MedicalRecordService } from '../medical-record/medical-record.service';
import { AppointmentsService } from '../appointment/appointments.service';
import { ChatRequestDto } from './dto/chat-request.dto';
import { ChatResponseDto } from './dto/chat-response.dto';
import { CreateAppointmentFromChatbotDto } from './dto/create-appointment-from-chatbot.dto';
import { CreateAppointmentDto } from '../appointment/dto/create-appointment.dto';

@Injectable()
export class ChatbotService {
  private readonly logger = new Logger(ChatbotService.name);
  
  // Cache medical history để tối ưu performance (5 phút)
  private medicalHistoryCache = new Map<number, { text: string; timestamp: number }>();
  private readonly CACHE_TTL = 5 * 60 * 1000; // 5 phút

  constructor(
    @InjectRepository(ChatHistory)
    private readonly chatRepo: Repository<ChatHistory>,
    private readonly geminiClient: GeminiChatbotClient,
    private readonly usersService: UsersService,
    private readonly medicalRecordService: MedicalRecordService,
    @Inject(forwardRef(() => AppointmentsService))
    private readonly appointmentsService: AppointmentsService, // ✅ Thêm để tạo appointment
  ) {}

  /**
   * Xử lý tin nhắn từ user và trả về response từ AI
   */
  async chat(userId: number | string, dto: ChatRequestDto): Promise<ChatResponseDto> {
    // Convert userId to number if needed
    const userIdNumber = typeof userId === 'string' ? parseInt(userId, 10) : userId;
    if (isNaN(userIdNumber)) {
      throw new Error('Invalid user ID');
    }

    // Tạo hoặc lấy sessionId
    const sessionId = dto.sessionId || this.generateSessionId();

    // Lấy conversation history (10 messages gần nhất)
    const history = await this.getConversationHistory(userIdNumber, sessionId, 10);

    // Lấy thông tin user (KHÔNG hard-code!)
    const user = await this.usersService.findOne(userIdNumber);
    const calculatedAge = this.calculateAge(user?.birthday || null);
    
    // ✅ Lấy medical history
    const medicalHistoryText = await this.getUserMedicalHistory(userIdNumber);
    
    const userContext = user
      ? {
          age: calculatedAge ?? undefined,
          gender: user.gender || undefined,
          medicalHistory: medicalHistoryText, // ✅ Thêm medical history
        }
      : undefined;

    // Build messages array cho Gemini
    const messages: ChatMessage[] = history.map((h) => ({
      role: h.role,
      content: h.message,
    }));

    // Thêm message hiện tại
    messages.push({ role: 'user', content: dto.message });

    // Gọi Gemini
    const aiResponse = await this.geminiClient.chat(messages, userContext);

    // Lưu vào database
    await this.saveMessage(userIdNumber, sessionId, 'user', dto.message);
    
    // Lưu metadata nếu có
    const metadata = aiResponse.metadata ? JSON.stringify(aiResponse.metadata) : null;
    await this.saveMessage(userIdNumber, sessionId, 'assistant', aiResponse.message, metadata);

    return {
      message: aiResponse.message,
      sessionId,
      shouldEvaluate: aiResponse.shouldEvaluate || false,
      metadata: aiResponse.metadata,
    };
  }

  /**
   * Lấy greeting message khi bắt đầu conversation
   */
  async startConversation(userId: number | string, sessionId?: string): Promise<ChatResponseDto> {
    const userIdNumber = typeof userId === 'string' ? parseInt(userId, 10) : userId;
    if (isNaN(userIdNumber)) {
      throw new Error('Invalid user ID');
    }
    const currentSessionId = sessionId || this.generateSessionId();
    const greeting = this.geminiClient.getGreeting();

    // Lưu greeting vào database
    await this.saveMessage(userIdNumber, currentSessionId, 'assistant', greeting);

    return {
      message: greeting,
      sessionId: currentSessionId,
      shouldEvaluate: false,
    };
  }

  /**
   * Lấy lịch sử conversation
   */
  async getHistory(
    userId: number | string,
    sessionId?: string,
    limit: number = 50,
  ): Promise<ChatHistory[]> {
    const userIdNumber = typeof userId === 'string' ? parseInt(userId, 10) : userId;
    if (isNaN(userIdNumber)) {
      throw new Error('Invalid user ID');
    }
    const query = this.chatRepo
      .createQueryBuilder('chat')
      .where('chat.userId = :userId', { userId: userIdNumber })
      .orderBy('chat.createdAt', 'ASC');

    if (sessionId) {
      query.andWhere('chat.sessionId = :sessionId', { sessionId });
    }

    return query.limit(limit).getMany();
  }

  /**
   * Lấy danh sách sessions của user
   */
  async getSessions(userId: number | string): Promise<Array<{ sessionId: string; lastMessage: string; createdAt: Date }>> {
    const userIdNumber = typeof userId === 'string' ? parseInt(userId, 10) : userId;
    if (isNaN(userIdNumber)) {
      throw new Error('Invalid user ID');
    }
    const sessions = await this.chatRepo
      .createQueryBuilder('chat')
      .select('chat.sessionId', 'sessionId')
      .addSelect('MAX(chat.createdAt)', 'createdAt')
      .addSelect(
        '(SELECT TOP 1 message FROM ChatHistory WHERE sessionId = chat.sessionId ORDER BY createdAt DESC)',
        'lastMessage',
      )
      .where('chat.userId = :userId', { userId: userIdNumber })
      .groupBy('chat.sessionId')
      .orderBy('MAX(chat.createdAt)', 'DESC')
      .getRawMany();

    return sessions.map((s) => ({
      sessionId: s.sessionId,
      lastMessage: s.lastMessage,
      createdAt: s.createdAt,
    }));
  }

  /**
   * Xóa một session
   */
  async deleteSession(userId: number | string, sessionId: string): Promise<void> {
    const userIdNumber = typeof userId === 'string' ? parseInt(userId, 10) : userId;
    if (isNaN(userIdNumber)) {
      throw new Error('Invalid user ID');
    }
    const result = await this.chatRepo.delete({
      userId: userIdNumber,
      sessionId,
    });

    if (result.affected === 0) {
      throw new NotFoundException('Session không tồn tại');
    }
  }

  /**
   * Tạo appointment từ chatbot conversation
   */
  async createAppointmentFromChatbot(
    userId: number | string,
    dto: CreateAppointmentFromChatbotDto,
  ): Promise<any> {
    const userIdNumber = typeof userId === 'string' ? parseInt(userId, 10) : userId;
    if (isNaN(userIdNumber)) {
      throw new Error('Invalid user ID');
    }

    // Lấy conversation history để extract symptoms và risk assessment
    const history = await this.getHistory(userIdNumber, dto.sessionId, 50);
    
    // Tìm message có risk assessment (metadata)
    let riskAssessment: any = null;
    let collectedSymptoms: string[] = [];
    
    // Reverse để tìm từ message mới nhất
    const reversedHistory = [...history].reverse();
    for (const msg of reversedHistory) {
      if (msg.role === 'assistant' && msg.metadata) {
        try {
          const metadata = typeof msg.metadata === 'string' 
            ? JSON.parse(msg.metadata) 
            : msg.metadata;
          
          if (metadata && metadata.riskAssessment) {
            riskAssessment = metadata.riskAssessment;
          }
          if (metadata && metadata.collectedSymptoms) {
            collectedSymptoms = Array.isArray(metadata.collectedSymptoms)
              ? metadata.collectedSymptoms
              : [];
          }
          
          if (riskAssessment) break; // Đã tìm thấy, dừng lại
        } catch (e) {
          this.logger.warn('Failed to parse metadata:', e);
        }
      }
    }

    // Extract symptoms từ conversation nếu chưa có
    if (collectedSymptoms.length === 0) {
      const userMessages = history
        .filter(m => m.role === 'user')
        .map(m => m.message)
        .join(' ');
      // Extract symptoms keywords
      const symptomsKeywords = ['đau đầu', 'sốt', 'ho', 'mệt', 'buồn nôn', 'nôn', 'chóng mặt', 'khó thở', 'đau bụng'];
      collectedSymptoms = symptomsKeywords.filter(keyword => 
        userMessages.toLowerCase().includes(keyword)
      );
    }

    // Tạo reason và symptoms text
    const reason = collectedSymptoms.length > 0 
      ? `Tư vấn từ AI Chatbot: ${collectedSymptoms.join(', ')}`
      : 'Tư vấn từ AI Chatbot';
    
    const symptoms = collectedSymptoms.length > 0
      ? collectedSymptoms.join(', ')
      : null;

    // Tìm doctor nếu có specialty gợi ý
    let doctorId = dto.doctorId;
    if (!doctorId && dto.specialty) {
      // Tìm doctor theo specialty
      const doctors = await this.usersService.findDoctorsPaginated({
        specialty: dto.specialty,
        page: 1,
        size: 1,
      });
      if (doctors.data && doctors.data.length > 0) {
        doctorId = doctors.data[0].id;
        this.logger.log(`Tự động chọn doctor ${doctorId} theo specialty: ${dto.specialty}`);
      }
    }

    // Nếu vẫn chưa có doctor, tìm doctor đầu tiên có sẵn
    if (!doctorId) {
      const doctors = await this.usersService.findDoctorsPaginated({
        page: 1,
        size: 1,
      });
      if (doctors.data && doctors.data.length > 0) {
        doctorId = doctors.data[0].id;
        this.logger.log(`Tự động chọn doctor ${doctorId} (doctor đầu tiên)`);
      } else {
        throw new NotFoundException('Không tìm thấy bác sĩ nào');
      }
    }

    // Kiểm tra doctor có tồn tại không
    const doctor = await this.usersService.findOne(doctorId);
    if (!doctor || doctor.role !== 'doctor') {
      throw new NotFoundException('Bác sĩ không tồn tại');
    }

    // Tạo appointment time (nếu không có, dùng ngày mai 9:00 AM)
    let appointmentTime: Date;
    if (dto.appointmentTime) {
      appointmentTime = new Date(dto.appointmentTime);
    } else {
      // Mặc định: Ngày mai 9:00 AM
      appointmentTime = new Date();
      appointmentTime.setDate(appointmentTime.getDate() + 1);
      appointmentTime.setHours(9, 0, 0, 0);
    }

    // Tạo note từ risk assessment nếu có
    let note = dto.note || '';
    if (riskAssessment) {
      const riskNote = `\n[Đánh giá từ AI Chatbot]\n` +
        `Mức độ nguy cơ: ${riskAssessment.riskLevel}\n` +
        `Khuyến nghị: ${riskAssessment.suggestion}`;
      note = note ? `${note}\n\n${riskNote}` : riskNote;
    }

    // Tạo appointment DTO
    const appointmentDto: CreateAppointmentDto = {
      patientId: userIdNumber,
      doctorId: doctorId,
      appointmentTime: appointmentTime.toISOString(),
      reason: reason,
      symptoms: symptoms || undefined,
      note: note || undefined,
    };

    // Tạo appointment
    const appointment = await this.appointmentsService.create(appointmentDto);

    this.logger.log(`Created appointment ${appointment.id} from chatbot session ${dto.sessionId}`);

    return {
      appointment,
      message: 'Đã tạo lịch hẹn thành công từ chatbot',
      riskAssessment: riskAssessment ? {
        riskLevel: riskAssessment.riskLevel,
        suggestion: riskAssessment.suggestion,
        specialty: riskAssessment.specialty,
      } : null,
    };
  }

  /**
   * Lấy danh sách bác sĩ gợi ý từ AI (theo specialty)
   */
  async suggestDoctors(
    userId: number | string,
    specialty?: string,
    sessionId?: string,
  ): Promise<any> {
    const userIdNumber = typeof userId === 'string' ? parseInt(userId, 10) : userId;
    if (isNaN(userIdNumber)) {
      throw new Error('Invalid user ID');
    }

    // Nếu có sessionId, lấy specialty từ risk assessment
    if (!specialty && sessionId) {
      const history = await this.getHistory(userIdNumber, sessionId, 50);
      const reversedHistory = [...history].reverse();
      for (const msg of reversedHistory) {
        if (msg.role === 'assistant' && msg.metadata) {
          try {
            const metadata = typeof msg.metadata === 'string' 
              ? JSON.parse(msg.metadata) 
              : msg.metadata;
            if (metadata && metadata.riskAssessment && metadata.riskAssessment.specialty) {
              specialty = metadata.riskAssessment.specialty;
              break;
            }
          } catch (e) {
            this.logger.warn('Failed to parse metadata:', e);
          }
        }
      }
    }

    // Lấy danh sách doctors theo specialty
    const query: any = {
      page: 1,
      size: 10, // Lấy 10 doctors đầu tiên
    };
    if (specialty) {
      query.specialty = specialty;
    }

    const result = await this.usersService.findDoctorsPaginated(query);

    return {
      doctors: result.data || [],
      specialty: specialty || null,
      message: specialty 
        ? `Đã tìm thấy ${result.meta.total} bác sĩ chuyên khoa ${specialty}`
        : `Đã tìm thấy ${result.meta.total} bác sĩ`,
    };
  }

  /**
   * Kiểm tra bác sĩ có lịch trống không
   */
  async checkDoctorAvailability(
    doctorId: number,
    date: string, // YYYY-MM-DD
    time?: string, // ISO string hoặc HH:mm
  ): Promise<any> {
    // Lấy slots của doctor trong ngày
    const slots = await this.appointmentsService.getDoctorSlots(doctorId, date);

    // Nếu có time, kiểm tra slot cụ thể
    if (time) {
      let targetTime: Date;
      if (time.includes('T')) {
        // ISO string
        targetTime = new Date(time);
      } else {
        // HH:mm format
        const [hours, minutes] = time.split(':').map(Number);
        const dateObj = new Date(date);
        dateObj.setHours(hours, minutes || 0, 0, 0);
        targetTime = dateObj;
      }

      const targetSlot = slots.find(s => {
        const slotTime = new Date(s.time);
        return slotTime.getTime() === targetTime.getTime();
      });

      if (!targetSlot) {
        return {
          available: false,
          message: 'Không tìm thấy slot này',
          reason: 'not_found',
        };
      }

      if (!targetSlot.available) {
        return {
          available: false,
          message: targetSlot.booked 
            ? 'Slot này đã được đặt' 
            : 'Slot này không khả dụng',
          reason: targetSlot.booked ? 'booked' : 'unavailable',
          slot: targetSlot,
        };
      }

      return {
        available: true,
        message: 'Slot này khả dụng',
        slot: targetSlot,
      };
    }

    // Trả về tất cả available slots
    const availableSlots = slots.filter(s => s.available);
    return {
      available: availableSlots.length > 0,
      message: availableSlots.length > 0 
        ? `Có ${availableSlots.length} slot khả dụng trong ngày`
        : 'Không có slot khả dụng trong ngày',
      slots: availableSlots,
      allSlots: slots,
    };
  }

  // ========== Private Methods ==========

  private async getConversationHistory(userId: number, sessionId: string, limit: number): Promise<ChatHistory[]> {
    return this.chatRepo.find({
      where: { userId, sessionId },
      order: { createdAt: 'ASC' },
      take: limit,
    });
  }

  private async saveMessage(
    userId: number,
    sessionId: string,
    role: 'user' | 'assistant',
    message: string,
    metadata?: string | null,
  ): Promise<ChatHistory> {
    const chatData: Partial<ChatHistory> = {
      userId,
      sessionId,
      role,
      message,
    };
    if (metadata != null) {
      chatData.metadata = metadata;
    }
    const chat = this.chatRepo.create(chatData);
    const saved = await this.chatRepo.save(chat);
    // TypeORM save() can return array if passed array, but we pass single entity
    return Array.isArray(saved) ? saved[0] : saved;
  }

  private generateSessionId(): string {
    return `session_${Date.now()}_${Math.random().toString(36).substr(2, 9)}`;
  }

  private calculateAge(birthday: Date | string | null): number | null {
    if (!birthday) return null;
    try {
      const today = new Date();
      const birthDate = new Date(birthday);
      let age = today.getFullYear() - birthDate.getFullYear();
      const monthDiff = today.getMonth() - birthDate.getMonth();
      if (monthDiff < 0 || (monthDiff === 0 && today.getDate() < birthDate.getDate())) {
        age--;
      }
      return age;
    } catch {
      return null;
    }
  }

  /**
   * Lấy và format medical history của user thành text để đưa vào AI prompt
   */
  private async getUserMedicalHistory(userId: number): Promise<string> {
    // Kiểm tra cache trước
    const cached = this.medicalHistoryCache.get(userId);
    if (cached && Date.now() - cached.timestamp < this.CACHE_TTL) {
      this.logger.debug(`Using cached medical history for user ${userId}`);
      return cached.text;
    }

    try {
      // Lấy medical records (10 records gần nhất)
      const result = await this.medicalRecordService.listByPatient(userId, {
        page: 1,
        limit: 10,
      });

      if (!result.records || result.records.length === 0) {
        const noHistoryText = 'Bệnh nhân chưa có lịch sử khám bệnh.';
        // Cache cả khi không có history
        this.medicalHistoryCache.set(userId, {
          text: noHistoryText,
          timestamp: Date.now(),
        });
        return noHistoryText;
      }

      // Format medical history thành text dễ hiểu cho AI
      const historyText = result.records
        .map((record, index) => {
          const visitDate = new Date(record.visitDate).toLocaleDateString('vi-VN', {
            year: 'numeric',
            month: 'long',
            day: 'numeric',
          });
          
          let text = `${index + 1}. [Ngày khám: ${visitDate}]`;
          
          if (record.chiefComplaint) {
            text += `\n   - Lý do khám: ${record.chiefComplaint}`;
          }
          
          if (record.symptoms) {
            text += `\n   - Triệu chứng: ${record.symptoms}`;
          }
          
          if (record.diagnosis) {
            text += `\n   - Chẩn đoán: ${record.diagnosis}`;
          }
          
          if (record.treatment) {
            text += `\n   - Điều trị: ${record.treatment}`;
          }
          
          if (record.prescription) {
            try {
              // Thử parse prescription nếu là JSON
              const prescription = JSON.parse(record.prescription);
              if (Array.isArray(prescription)) {
                const medNames = prescription
                  .map((p: any) => p.name || p.medicineName || p)
                  .filter(Boolean)
                  .join(', ');
                if (medNames) {
                  text += `\n   - Thuốc: ${medNames}`;
                }
              } else if (typeof prescription === 'string') {
                text += `\n   - Thuốc: ${prescription}`;
              }
            } catch {
              // Nếu không parse được, dùng trực tiếp
              text += `\n   - Thuốc: ${record.prescription}`;
            }
          }
          
          if (record.doctorName) {
            const doctorInfo = record.doctorName + (record.doctorSpecialty ? ` (${record.doctorSpecialty})` : '');
            text += `\n   - Bác sĩ: ${doctorInfo}`;
          }
          
          return text;
        })
        .join('\n\n');

      const fullText = `Lịch sử khám bệnh của bệnh nhân (tổng cộng ${result.total} lần khám, hiển thị ${result.records.length} lần gần nhất):\n\n${historyText}`;
      
      // Lưu vào cache
      this.medicalHistoryCache.set(userId, {
        text: fullText,
        timestamp: Date.now(),
      });
      
      this.logger.debug(`Loaded medical history for user ${userId}: ${result.total} records`);
      return fullText;
    } catch (error) {
      this.logger.warn(`Failed to get medical history for user ${userId}:`, error);
      const errorText = 'Không thể lấy lịch sử khám bệnh.';
      // Cache error để tránh query liên tục
      this.medicalHistoryCache.set(userId, {
        text: errorText,
        timestamp: Date.now(),
      });
      return errorText;
    }
  }
}

