// src/video/agora.controller.ts
import {
  Controller, Get, Post, Body, Query,
  BadRequestException, InternalServerErrorException, ForbiddenException,
} from '@nestjs/common';
import { RtcRole, RtcTokenBuilder } from 'agora-access-token';
import { ConfigService } from '@nestjs/config';
import { InjectRepository } from '@nestjs/typeorm';
import { Repository } from 'typeorm';
import { Appointment } from '../appointment/appointment.entity';    
import { RealtimeGateway } from '../realtime/realtime.gateway';      
import { FcmService } from '../notifications/fcm.service';

function parseApptId(channel: string): number | null {
  const m = /^appointment:(\d+)$/.exec((channel || '').trim());
  return m ? Number(m[1]) : null;
}
function getJoinEnd(apptStartUtc: Date) {
  // cửa sổ kết thúc: T + 10 phút
  return new Date(apptStartUtc.getTime() + 10 * 60_000);
}
function isWithinEarlyNotifyWindow(nowUtc: Date, apptStartUtc: Date) {
  // chỉ NHẮC khi có người vào trong khoảng T−10' .. T0 (gần giờ)
  const windowStart = new Date(apptStartUtc.getTime() - 10 * 60_000);
  return nowUtc >= windowStart && nowUtc < apptStartUtc;
}

@Controller('video')
export class AgoraController {
  // Track trạng thái join của từng appointment: Map<appointmentId, Set<'doctor' | 'patient'>>
  private readonly joinedUsers = new Map<number, Set<'doctor' | 'patient'>>();

  constructor(
    private cfg: ConfigService,
    @InjectRepository(Appointment) private repo: Repository<Appointment>,
    private rt: RealtimeGateway,
    private fcm: FcmService, 
  ) {}

  @Get('agora-token')
  async getAgoraToken(
    @Query('channel') channel: string,
    @Query('uid') uidRaw: string,
    @Query('role') role: 'publisher' | 'audience' = 'publisher',
  ) {
    if (!channel) throw new BadRequestException('Missing channel');
    const apptId = parseApptId(channel);
    if (!apptId) throw new BadRequestException('Invalid channel format, expect appointment:<id>');

    // ✅ lấy lịch & gate chỉ ở phía "sau +10'"
    const appt = await this.repo.findOne({ where: { id: apptId } });
    if (!appt || !appt.appointmentTime) throw new BadRequestException('Appointment not found');
    if (appt.status !== 'CONFIRMED') throw new ForbiddenException('APPOINTMENT_NOT_CONFIRMED');

    // ✅ VALIDATION: Kiểm tra thanh toán trước khi join
    if (appt.paymentStatus !== 'PAID') {
      throw new ForbiddenException('Vui lòng thanh toán trước khi tham gia cuộc gọi video. Trạng thái thanh toán hiện tại: ' + appt.paymentStatus);
    }

    const startUtc = new Date(appt.appointmentTime);
    const nowUtc = new Date();
    const endJoin = getJoinEnd(startUtc);
    if (nowUtc > endJoin) {
      // ⛔ quá T + 10' thì không cấp token
      throw new ForbiddenException('OUTSIDE_JOIN_WINDOW');
    }

    // ⬇️ cấp token như cũ
    const appId = this.cfg.getOrThrow<string>('AGORA_APP_ID');
    const appCert = this.cfg.getOrThrow<string>('AGORA_APP_CERT');
    const ttl = Number(this.cfg.get<string>('AGORA_TOKEN_TTL') ?? '3600');
    if (Number.isNaN(ttl)) throw new InternalServerErrorException('Invalid AGORA_TOKEN_TTL');

    const uid = Number(uidRaw ?? 0);
    const agoraRole = role === 'publisher' ? RtcRole.PUBLISHER : RtcRole.SUBSCRIBER;
    const expireTs = Math.floor(Date.now() / 1000) + ttl;
    const token = RtcTokenBuilder.buildTokenWithUid(appId, appCert, channel, uid, agoraRole, expireTs);

    return {
      appId, channel, uid, role,
      expireAt: expireTs,
      token,
      // trả mốc để FE tiện hiển thị (nếu muốn)
      startTs: Math.floor(startUtc.getTime() / 1000),
      endJoinTs: Math.floor(endJoin.getTime() / 1000),
    };
  }

  // ✅ NEW: FE gọi ngay khi JOIN THÀNH CÔNG (onJoinChannelSuccess)
  // Server sẽ CHỈ phát thông báo nếu đang trong khoảng T−10' .. T0 và người kia CHƯA join
   @Post('announce-join')
  async announceEarlyJoin(
    @Body() body: { appointmentId: number; actor: 'doctor' | 'patient' },
  ) {
    const id = Number(body?.appointmentId ?? 0);
    if (!id || !['doctor','patient'].includes(body?.actor ?? '')) {
      throw new BadRequestException('Invalid payload');
    }
    const appt = await this.repo.findOne({ where: { id } });
    if (!appt || !appt.appointmentTime) throw new BadRequestException('Appointment not found');

    const nowUtc = new Date();
    const startUtc = new Date(appt.appointmentTime);

    // Chỉ phát thông báo khi T−10' .. T0
    const inWindow = nowUtc >= new Date(startUtc.getTime() - 10*60_000) && nowUtc < startUtc;
    if (!inWindow) {
      // Vẫn track join nhưng không gửi thông báo
      this._trackJoin(id, body.actor);
      return { notified: false };
    }

    // ✅ FIX: Track người này đã join
    this._trackJoin(id, body.actor);

    // ✅ FIX: Chỉ gửi thông báo nếu người kia CHƯA join
    const joinedSet = this.joinedUsers.get(id) || new Set();
    const counterpart: 'doctor' | 'patient' = body.actor === 'doctor' ? 'patient' : 'doctor';
    
    // Nếu người kia đã join rồi, không gửi thông báo nữa
    if (joinedSet.has(counterpart)) {
      return { notified: false, reason: 'counterpart_already_joined' };
    }

    const doctorId  = Number(appt.doctorId ?? 0);
    const patientId = Number(appt.patientId ?? 0);

    const payload = {
      appointmentId: appt.id,
      actor: body.actor, // 'doctor' hoặc 'patient'
      at: nowUtc.toISOString(),
    };

    // Realtime (in-app)
    this.rt.emitToAppt(appt.id, 'appointment.early_join', payload);
    if (body.actor === 'doctor' && patientId) this.rt.emitToUser(patientId, 'appointment.early_join', payload);
    if (body.actor === 'patient' && doctorId) this.rt.emitToDoctor(doctorId, 'appointment.early_join', payload);

    // ✅ Push FCM (system-level)
    const counterpartUserId = body.actor === 'doctor' ? patientId : doctorId;
    if (counterpartUserId) {
      await this.fcm.notifyEarlyJoin({
        userId: counterpartUserId,
        apptId: appt.id,
        actor: body.actor,
        startUtc,
      });
    }

    return { notified: true };
  }

  // Helper để track người dùng đã join
  private _trackJoin(appointmentId: number, actor: 'doctor' | 'patient') {
    if (!this.joinedUsers.has(appointmentId)) {
      this.joinedUsers.set(appointmentId, new Set());
    }
    this.joinedUsers.get(appointmentId)!.add(actor);
    
    // Cleanup sau 1 giờ để tránh memory leak (appointment đã kết thúc)
    setTimeout(() => {
      this.joinedUsers.delete(appointmentId);
    }, 60 * 60 * 1000); // 1 giờ
  }
}
