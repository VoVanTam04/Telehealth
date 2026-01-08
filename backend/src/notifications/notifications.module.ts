import { Module, forwardRef } from '@nestjs/common';
import { FcmService } from './fcm.service';
import { UsersModule } from '../user/users.module';
import { NotificationsController } from './notifications.controller';
import { NotificationModule } from '../notification/notification.module';

@Module({
  imports: [
    UsersModule,
    forwardRef(() => NotificationModule), // Tránh circular dependency
  ],
  providers: [FcmService],
  controllers: [NotificationsController],
  exports: [FcmService],
})
export class NotificationsModule {}
