import { Module } from '@nestjs/common';
import { TypeOrmModule } from '@nestjs/typeorm';
import { UsersModule } from './user/users.module';
import { AppointmentsModule } from './appointment/appointments.module';
import { ConfigModule } from '@nestjs/config';
import { VideoModule } from './video/video.module';
import type { SqlServerConnectionOptions } from 'typeorm/driver/sqlserver/SqlServerConnectionOptions';
import { AppController } from './app.controller';
import { AppService } from './app.service';
import { RealtimeModule } from './realtime/realtime.module';
import { NotificationsModule } from './notifications/notifications.module';
import { FirebaseAdminModule } from './firebase-admin/firebase-admin.module';
import { EarningsModule } from './earning/earnings.module';
import { ReviewModule } from './review/review.module';
import { NotificationModule } from './notification/notification.module';
import { MedicalRecordModule } from './medical-record/medical-record.module';
import { ThrottlerModule, ThrottlerGuard } from '@nestjs/throttler';
import { APP_GUARD, APP_INTERCEPTOR } from '@nestjs/core';
import { AuditLogModule } from './audit/audit-log.module';
import { ChatbotModule } from './chatbot/chatbot.module';
import { ScheduleModule } from '@nestjs/schedule';
import { PaymentModule } from './payment/payment.module';

// import { UploadsModule } from './uploads/uploads.module';

@Module({
  imports: [
    ConfigModule.forRoot({ isGlobal: true }),
    // ✅ Schedule Module (cho cron jobs)
    ScheduleModule.forRoot(),
    // ✅ Rate Limiting
    ThrottlerModule.forRoot([{
      ttl: 60000, // 1 phút
      limit: 100, // 100 requests/phút cho authenticated users
    }]),
    TypeOrmModule.forRoot((() => {
      const isNamed = !!process.env.DB_INSTANCE && process.env.DB_INSTANCE.trim() !== '';
      const options: SqlServerConnectionOptions['options'] = {
        encrypt: false,
        trustServerCertificate: true,
        enableArithAbort: true,
        ...(isNamed ? { instanceName: process.env.DB_INSTANCE } : {}),
      };
      return {
        type: 'mssql',
        host: process.env.DB_HOST || '127.0.0.1',
        ...(isNamed ? {} : { port: Number(process.env.DB_PORT || 1433) }),
        username: process.env.DB_USER || 'sa',
        password: process.env.DB_PASS || '123456',
        database: process.env.DB_NAME || 'telehealth_db',
        autoLoadEntities: true,
        synchronize: false,
        logging: ['error', 'warn'],
        options,
      } as SqlServerConnectionOptions;
    })()),
    UsersModule,
    AppointmentsModule,
    NotificationsModule,
    VideoModule,
    RealtimeModule,
    FirebaseAdminModule,
    EarningsModule,
    ReviewModule,
    NotificationModule,
    MedicalRecordModule,
    AuditLogModule,
    ChatbotModule,
    PaymentModule,
    // UploadsModule,
  ],
  controllers: [AppController],
  providers: [
    AppService,
    // ✅ Rate Limiting Guard (áp dụng global)
    {
      provide: APP_GUARD,
      useClass: ThrottlerGuard,
    },
  ],
})
export class AppModule {}
