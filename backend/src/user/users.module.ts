// src/user/users.module.ts
import { Module, forwardRef } from '@nestjs/common';
import { TypeOrmModule } from '@nestjs/typeorm';

import { User } from './entities/user.entity';
import { PasswordReset } from './entities/password_reset.entity';
import { Appointment } from '../appointment/appointment.entity';
import { Review } from '../review/review.entity';

import { UsersService } from './users.service';
import { UsersController } from './users.controller';

import { MailModule } from '../mail/mail.module';

@Module({
  imports: [
    TypeOrmModule.forFeature([User, PasswordReset, Appointment, Review]),
    // Nếu KHÔNG có vòng phụ thuộc giữa MailModule <-> UsersModule:
    MailModule,

    // Nếu CÓ vòng phụ thuộc (MailModule lại import UsersModule),
    // hãy dùng dòng dưới và xoá dòng 'MailModule' phía trên:
    // forwardRef(() => MailModule),
  ],
  controllers: [UsersController],
  providers: [UsersService],
  // Export UsersService để module khác inject được,
  // và export TypeOrmModule để module khác (import UsersModule) có thể inject Repository<User>/Repository<PasswordReset>.
  exports: [UsersService, TypeOrmModule],
})
export class UsersModule {}
