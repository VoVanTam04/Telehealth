// src/notifications/fcm.service.ts
import { Injectable, Logger, Inject, forwardRef } from '@nestjs/common';
import * as admin from 'firebase-admin';
import { UsersService } from '../user/users.service';
import { ensureFirebaseAdmin } from '../core/firebase-admin';
import { NotificationService } from '../notification/notification.service';

@Injectable()
export class FcmService {
  private readonly logger = new Logger(FcmService.name);
  constructor(
    private users: UsersService,
    @Inject(forwardRef(() => NotificationService))
    private notificationService?: NotificationService,
  ) {
    ensureFirebaseAdmin(); // giờ idempotent, không crash nữa
  }

  private async tokensOf(userId: number): Promise<string[]> {
    // Tuỳ DB của bạn: hoặc users.fcmToken, hoặc bảng user_fcm_tokens (nên hỗ trợ N token/device)
    const u = await this.users.findOne(userId);
    const tokens: string[] = [];
    if (u?.fcmToken) tokens.push(String(u.fcmToken));
    if ((u as any)?.fcmTokens && Array.isArray((u as any).fcmTokens)) {
      tokens.push(...(u as any).fcmTokens.map((t: any) => String(t)));
    }
    return Array.from(new Set(tokens)).filter(Boolean);
  }

  private maskToken(tok: string) {
    const t = String(tok ?? '');
    if (t.length <= 10) return '****';
    return `${t.slice(0, 6)}...${t.slice(-4)}`;
  }

  async sendToUser(userId: number, note: { title: string; body: string }, data: Record<string,string> = {}) {
    // ✅ Lưu notification vào DB trước
    try {
      if (this.notificationService) {
        await this.notificationService.create({
          userId,
          title: note.title,
          body: note.body,
          type: data.type || null,
          data: data,
        });
      }
    } catch (e) {
      this.logger.warn(`Failed to save notification to DB: ${e}`);
    }

    const tokens = await this.tokensOf(userId);
    if (!tokens.length) {
      this.logger.debug(`No FCM tokens for user ${userId}`);
      return;
    }

    this.logger.debug(`Sending FCM to user=${userId} tokens=${tokens.map(t => this.maskToken(t)).join(', ')}`);
    const message: admin.messaging.MulticastMessage = {
      tokens,
      notification: note, // ✅ "notification" payload để Android tự hiện khi background/terminated
      data: {
        click_action: 'FLUTTER_NOTIFICATION_CLICK', // để Flutter bắt được khi tap
        ...data,
      },
      android: {
        priority: 'high',
        notification: { channelId: 'telehealth_default', sound: 'default' },
      },
      apns: { payload: { aps: { sound: 'default' } } },
    };

    try {
      const res = await admin.messaging().sendEachForMulticast(message);
      this.logger.debug(`FCM result for user=${userId}: success=${res.successCount} failure=${res.failureCount}`);

      // Dọn token hỏng nếu có
      if (res.failureCount > 0) {
        const invalidTokens: string[] = [];
        
        res.responses.forEach((response, index) => {
          if (!response.success && response.error) {
            const err = response.error;
            const code = (err as any)?.code || (err as any)?.errorInfo?.code || '';
            const errorMessage = (err as any)?.message || String(err);
            
            this.logger.warn(`FCM send error for user=${userId}, token=${this.maskToken(tokens[index])}: ${code} - ${errorMessage}`);
            
            // Các lỗi cần xóa token
            const shouldRemoveToken = 
              code.includes('registration-token-not-registered') ||
              code.includes('invalid-registration-token') ||
              code.includes('mismatched-credential') ||
              code.includes('invalid-argument');
            
            if (shouldRemoveToken) {
              invalidTokens.push(tokens[index]);
            }
          }
        });
        
        // Xóa các token không hợp lệ
        if (invalidTokens.length > 0) {
          try {
            await this.users.clearFcmToken(userId);
            this.logger.warn(`Cleared ${invalidTokens.length} invalid FCM token(s) for user=${userId} (reason: mismatched credential or invalid token)`);
          } catch (e) {
            this.logger.warn(`Failed to clear invalid FCM token for user=${userId}: ${e}`);
          }
        }
      }
    } catch (error: any) {
      // Lỗi khi gửi (ví dụ: network error, auth error)
      const errorCode = error?.code || error?.errorInfo?.code || 'unknown';
      const errorMessage = error?.message || String(error);
      this.logger.error(`FCM send error for user=${userId}: ${errorCode} - ${errorMessage}`);
      
      // Nếu là lỗi credential mismatch, có thể do cấu hình Firebase sai
      if (errorCode.includes('mismatched-credential') || errorCode.includes('auth')) {
        this.logger.error(`Firebase credential mismatch detected. Please check FIREBASE_ADMIN_JSON configuration.`);
      }
    }
  }

  async notifyEarlyJoin(opts: { userId: number; apptId: number; actor: 'doctor'|'patient'; startUtc: Date }) {
    const who = opts.actor === 'doctor' ? 'Bác sĩ' : 'Bệnh nhân';
    const title = 'Có người đã vào phòng';
    const vnTime = new Date(opts.startUtc.getTime())
      .toLocaleString('vi-VN', { hour12: false, timeZone: 'Asia/Ho_Chi_Minh' });
    const body  = `${who} đã vào phòng khám. Lịch lúc ${vnTime}. Vui lòng chuẩn bị.`;

    await this.sendToUser(opts.userId, { title, body }, {
      type: 'early_join',
      appointmentId: String(opts.apptId),
    });
  }

  async sendAppointmentReminder(opts: { userId: number; apptId: number; appointmentTime: Date; role: 'patient' | 'doctor'; minutesBefore: number }) {
    const vnTime = new Date(opts.appointmentTime.getTime())
      .toLocaleString('vi-VN', { 
        hour12: false, 
        timeZone: 'Asia/Ho_Chi_Minh',
        year: 'numeric',
        month: '2-digit',
        day: '2-digit',
        hour: '2-digit',
        minute: '2-digit',
      });
    
    const title = opts.role === 'patient' 
      ? 'Nhắc nhở lịch khám sắp tới'
      : 'Nhắc nhở lịch khám sắp tới';
    
    const body = opts.role === 'patient'
      ? `Lịch khám của bạn sẽ bắt đầu lúc ${vnTime}. Vui lòng chuẩn bị sẵn sàng.`
      : `Bạn có lịch khám lúc ${vnTime}. Vui lòng chuẩn bị sẵn sàng.`;

    await this.sendToUser(opts.userId, { title, body }, {
      type: 'appointment_reminder',
      appointmentId: String(opts.apptId),
      minutesBefore: String(opts.minutesBefore),
    });
  }
}
 