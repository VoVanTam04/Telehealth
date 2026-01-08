import { Module } from '@nestjs/common';
import { TypeOrmModule } from '@nestjs/typeorm';
import { AgoraController } from './agora.controller';
import { Appointment } from '../appointment/appointment.entity';
import { RealtimeGateway } from '../realtime/realtime.gateway';

import { NotificationsModule } from '../notifications/notifications.module'; // ✅ module export FcmService
import { UsersModule } from '../user/users.module'; // ✅ FcmService dùng UsersService

@Module({
  imports: [
    TypeOrmModule.forFeature([Appointment]),
    NotificationsModule,
    UsersModule,
  ],
  controllers: [AgoraController],
  providers: [RealtimeGateway],
})
export class VideoModule {}
