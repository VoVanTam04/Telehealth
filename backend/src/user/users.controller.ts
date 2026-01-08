import {
  Controller,
  Post,
  Body,
  Get,
  Param,
  UnauthorizedException,
  Patch,
  ParseIntPipe,
  BadRequestException,
  Query,
  UploadedFile,
  UseInterceptors,
  Logger,
} from '@nestjs/common';
import { FileInterceptor } from '@nestjs/platform-express';
import { diskStorage } from 'multer';
import * as path from 'path';
import * as fs from 'fs';
import type { Express } from 'express'; // Kiểu file upload (cần @types/multer)

import { UsersService } from './users.service';
import { ListDoctorsQueryDto } from './dto/list-doctors.query.dto';
import { RequestPasswordResetDto } from './dto/request-password-reset.dto';
import { ResetPasswordDto } from './dto/reset-password.dto';
import { Delete } from '@nestjs/common'; // nếu chưa import
import { Res } from '@nestjs/common';
import * as jwt from 'jsonwebtoken';
import type { Response } from 'express';
@Controller('users')
export class UsersController {
  constructor(private readonly usersService: UsersService) {}
  private readonly logger = new Logger(UsersController.name);

  // POST /users/:id/avatar
  // Upload avatar cho user. Lưu file vào /uploads/avatars và cập nhật đường dẫn vào user.avatar
  @Post(':id/avatar')
  @UseInterceptors(
    FileInterceptor('avatar', {
      storage: diskStorage({
        destination: (req, file, cb) => {
          const uploadPath = path.join(__dirname, '../../uploads/avatars');
          fs.mkdirSync(uploadPath, { recursive: true });
          cb(null, uploadPath);
        },
        filename: (req, file, cb) => {
          const ext = path.extname(file.originalname);
          const name = `user_${req.params.id}_${Date.now()}${ext}`;
          cb(null, name);
        },
      }),
    }),
  )
  async uploadAvatar(
    @Param('id', ParseIntPipe) id: number,
    @UploadedFile() file: Express.Multer.File, // Nếu chưa cài @types/multer, tạm dùng: any
  ) {
    try {
      if (!file) throw new BadRequestException('No file uploaded');
      const avatarPath = `/uploads/avatars/${file.filename}`;
      const user = await this.usersService.updateUserProfile(id, { avatar: avatarPath });
      return { avatar: user.avatar };
    } catch (err) {
      // eslint-disable-next-line no-console
      console.error('Upload avatar error:', err);
      throw new BadRequestException('Upload avatar failed: ' + (err?.message || err));
    }
  }

  // GET /users?role=doctor&q=&city=&specialty=&minFee=&maxFee=&sort=&order=&page=&size=
  // Nếu role=doctor -> trả về dạng phân trang { data, meta }; ngược lại: findAll/findByRole
  @Get()
  findAll(@Query() query: ListDoctorsQueryDto) {
    if ((query.role ?? '').toLowerCase() === 'doctor') {
      return this.usersService.findDoctorsPaginated(query);
    }
    if (query.role) {
      return this.usersService.findByRole(query.role);
    }
    return this.usersService.findAll();
  }

  // GET /users/:id/dashboard/stats — lấy dashboard stats cho bác sĩ
  @Get(':id/dashboard/stats')
  async getDashboardStats(@Param('id', ParseIntPipe) id: number) {
    return this.usersService.getDashboardStats(id);
  }

  // GET /users/:id/dashboard/revenue — lấy revenue data cho charts
  @Get(':id/dashboard/revenue')
  async getDashboardRevenue(@Param('id', ParseIntPipe) id: number) {
    return this.usersService.getDashboardRevenue(id);
  }

  // GET /users/:id/dashboard/today-schedule — lấy lịch hôm nay
  @Get(':id/dashboard/today-schedule')
  async getTodaySchedule(@Param('id', ParseIntPipe) id: number) {
    return this.usersService.getTodaySchedule(id);
  }

  // GET /users/:id/doctor-stats — lấy thông tin bác sĩ kèm rating và số lượt khám
  // ⚠️ QUAN TRỌNG: Phải đặt TRƯỚC route @Get(':id') để tránh conflict
  @Get(':id/doctor-stats')
  async getDoctorWithStats(@Param('id', ParseIntPipe) id: number) {
    this.logger.debug(`[getDoctorWithStats] Called with doctorId: ${id}`);
    try {
      const result = await this.usersService.getDoctorWithStats(id);
      this.logger.debug(`[getDoctorWithStats] Success for doctorId: ${id}`);
      return result;
    } catch (e) {
      this.logger.error(`[getDoctorWithStats] Error for doctorId ${id}: ${e}`);
      throw e;
    }
  }

  // GET /users/:id — lấy chi tiết 1 user
  @Get(':id')
  findOne(@Param('id', ParseIntPipe) id: number) {
    return this.usersService.findOne(id);
  }

  // POST /users — tạo user (giữ plain text để không phá dữ liệu hiện có)
  @Post()
  async create(@Body() data: any) {
    if (!data?.email || !data?.password) {
      throw new BadRequestException('Email và mật khẩu là bắt buộc');
    }
    return this.usersService.create(data);
  }

  // POST /users/login — đăng nhập (hỗ trợ cả plain-text cũ và hash mới)
  @Post('login')
async login(
  @Body() body: { email: string; password: string },
  @Res({ passthrough: true }) res: Response,
) {
  const user = await this.usersService.findByEmail(body.email);
  if (!user) throw new UnauthorizedException('Email không tồn tại!');
  
  // Verify password (hỗ trợ cả plain-text cũ và hash mới)
  const isPasswordValid = await this.usersService.verifyPassword(body.password, user.password);
  if (!isPasswordValid) throw new UnauthorizedException('Mật khẩu không đúng!');

  // Nếu password cũ là plain-text, tự động hash và cập nhật
  if (user.password && !user.password.startsWith('$2a$') && !user.password.startsWith('$2b$')) {
    await this.usersService.migratePasswordToHash(user.id, body.password);
  }

  const { password, ...userSafe } = user as any;

  const jwtSecret: jwt.Secret = (process.env.JWT_SECRET || 'dev-secret-change-me');
  const jwtOpts: jwt.SignOptions = { expiresIn: (process.env.JWT_EXPIRES_IN || '30d') as any };
  const token = jwt.sign(
    { sub: user.id, role: user.role },                                  // payload tối giản
    jwtSecret,
    jwtOpts,
  );

  // Tuỳ bạn: set thêm header để FE có thể fallback
  res.setHeader('Authorization', `Bearer ${token}`);

  // QUAN TRỌNG: FE của bạn đang đọc 'token' / 'jwt' / 'accessToken'
  return { user: userSafe, token };
}

  // PATCH /users/:id/profile — cập nhật profile (bệnh nhân & bác sĩ)
  @Patch(':id/profile')
  async updateProfile(@Param('id', ParseIntPipe) id: number, @Body() data: any) {
    return this.usersService.updateUserProfile(id, data);
  }

  // PATCH /users/change-password — đổi mật khẩu với oldPassword (giữ plain text)
  @Patch('change-password')
  async changePassword(
    @Body('email') email: string,
    @Body('oldPassword') oldPassword: string,
    @Body('newPassword') newPassword: string,
  ) {
    if (!email || !oldPassword || !newPassword) {
      throw new BadRequestException('Thiếu email/oldPassword/newPassword');
    }
    return this.usersService.changePassword(email, oldPassword, newPassword);
  }

  // ====== FLOW QUÊN MẬT KHẨU (code 4–6 số) ======

  // POST /users/request-password-reset — B1: gửi mã về email
  @Post('request-password-reset')
  async requestPasswordReset(@Body() dto: RequestPasswordResetDto) {
    await this.usersService.requestPasswordReset(dto.email);
    return { message: 'Code sent' };
  }

  // POST /users/reset-password — B2: nhập mã + đặt mật khẩu mới
  @Post('reset-password')
  async resetPassword(@Body() dto: ResetPasswordDto) {
    await this.usersService.resetPassword(dto.email, dto.code, dto.newPassword);
    return { message: 'Password updated' };
  }
  @Post(':id/fcm-token')
  async saveFcmToken(
    @Param('id', ParseIntPipe) id: number,
    @Body('token') token: string,
  ) {
    if (!token) throw new BadRequestException('token is required');
    this.logger.debug(`saveFcmToken user=${id} token.len=${token.length}`);
    await this.usersService.updateFcmToken(id, token);
    return { ok: true };
  }

  // DELETE /users/:id/fcm-token — xoá token khi logout
  @Delete(':id/fcm-token')
  async clearFcm(@Param('id', ParseIntPipe) id: number) {
    await this.usersService.clearFcmToken(id);
    return { ok: true };
  }
}
