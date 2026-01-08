import { BadRequestException, Controller, ForbiddenException, Get, Param, ParseIntPipe, Post, Body } from '@nestjs/common';
import { FcmService } from './fcm.service';
import { UsersService } from '../user/users.service';

@Controller('notifications')
export class NotificationsController {
  constructor(
    private readonly fcm: FcmService,
    private readonly users: UsersService,
  ) {}

  @Post('test')
  async testSend(@Body() body: { userId: number; title?: string; message?: string; data?: Record<string, string> }) {
    if ((process.env.NODE_ENV || '').toLowerCase() === 'production') {
      throw new ForbiddenException('Test notifications are disabled in production');
    }
    const userId = Number(body?.userId ?? 0);
    if (!userId) throw new BadRequestException('userId is required');
    const title = body?.title?.trim() || 'Test notification';
    const msg = body?.message?.trim() || 'Hello from backend';
    await this.fcm.sendToUser(userId, { title, body: msg }, body?.data ?? {});
    return { ok: true };
  }

  @Post('chat')
  async notifyChat(@Body() body: {
    toUserId: number;
    roomId: string;
    senderId?: string;
    senderName?: string;
    text?: string;
    imageUrl?: string;
    fileName?: string;
  }) {
    const toUserId = Number(body?.toUserId ?? 0);
    const roomId = (body?.roomId ?? '').trim();
    if (!toUserId) throw new BadRequestException('toUserId is required');
    if (!roomId) throw new BadRequestException('roomId is required');
    const sender = (body?.senderName ?? '').trim() || 'Người dùng';
    let preview = (body?.text ?? '').trim();
    if (!preview && body?.imageUrl) preview = 'Đã gửi một hình ảnh';
    if (!preview && body?.fileName) preview = `Tệp: ${body.fileName}`;
    if (!preview) preview = 'Đã gửi một tin nhắn';
    if (preview.length > 140) preview = preview.slice(0, 137) + '...';

    await this.fcm.sendToUser(toUserId, {
      title: 'Tin nhắn mới',
      body: `${sender}: ${preview}`,
    }, {
      type: 'chat_message',
      roomId,
    });
    return { ok: true };
  }

  @Get('tokens/:userId')
  async getTokens(@Param('userId', ParseIntPipe) userId: number) {
    if ((process.env.NODE_ENV || '').toLowerCase() === 'production') {
      throw new ForbiddenException('Token introspection is disabled in production');
    }
    const u = await this.users.findOne(userId);
    const tokens: string[] = [];
    if (u?.fcmToken) tokens.push(String(u.fcmToken));
    return { userId, tokens };
  }
}
