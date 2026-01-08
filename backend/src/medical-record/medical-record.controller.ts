import {
  Controller,
  Get,
  Post,
  Patch,
  Body,
  Param,
  Query,
  UseGuards,
  Request,
  ParseIntPipe,
  ForbiddenException,
  UploadedFile,
  UseInterceptors,
} from '@nestjs/common';
import { MedicalRecordService } from './medical-record.service';
import { CreateMedicalRecordDto } from './dto/create-medical-record.dto';
import { ListMedicalRecordsDto } from './dto/list-medical-records.dto';
import { JwtAuthGuard } from '../auth/jwt-auth.guard';
import { AuditLog } from '../audit/audit-log.interceptor';
import { FileInterceptor } from '@nestjs/platform-express';
import { diskStorage } from 'multer';
import * as path from 'path';
import * as fs from 'fs';

@Controller('medical-records')
@UseGuards(JwtAuthGuard)
export class MedicalRecordController {
  constructor(private readonly service: MedicalRecordService) {}

  /**
   * Tạo hồ sơ từ lịch khám đã hoàn thành
   */
  @Post()
  create(@Request() req, @Body() dto: CreateMedicalRecordDto) {
    return this.service.createFromAppointment(dto.appointmentId, dto);
  }

  /**
   * Lấy danh sách hồ sơ của bệnh nhân
   * - Bệnh nhân chỉ xem được hồ sơ của chính mình
   * - Bác sĩ có thể xem hồ sơ của bất kỳ bệnh nhân nào
   */
  @Get('patient/:patientId')
  @AuditLog('VIEW_PATIENT_RECORDS', 'medical_record')
  getPatientRecords(
    @Request() req,
    @Param('patientId', ParseIntPipe) patientId: number,
    @Query() dto: ListMedicalRecordsDto,
  ) {
    const currentUserId = req.user.id;
    const currentUserRole = req.user.role;

    // Nếu là bệnh nhân, chỉ cho phép xem hồ sơ của chính mình
    if (currentUserRole === 'patient' && Number(currentUserId) !== patientId) {
      throw new ForbiddenException('Bạn chỉ có thể xem hồ sơ của chính mình');
    }

    // Bác sĩ có thể xem hồ sơ của bất kỳ bệnh nhân nào
    return this.service.getPatientRecords(patientId, dto);
  }

  /**
   * Lấy danh sách hồ sơ của bác sĩ (hồ sơ mà bác sĩ đã khám)
   */
  @Get('doctor/:doctorId')
  getDoctorRecords(
    @Param('doctorId', ParseIntPipe) doctorId: number,
    @Query() dto: ListMedicalRecordsDto,
  ) {
    return this.service.listByDoctor(doctorId, dto);
  }

  /**
   * Tìm hồ sơ theo appointmentId
   */
  @Get('appointment/:appointmentId')
  async findByAppointmentId(
    @Request() req,
    @Param('appointmentId', ParseIntPipe) appointmentId: number,
  ) {
    const record = await this.service.findByAppointmentId(appointmentId);
    if (!record) {
      return null;
    }

    const currentUserId = req.user.id;
    const currentUserRole = req.user.role;

    // Nếu là bệnh nhân, chỉ cho phép xem hồ sơ của chính mình
    if (currentUserRole === 'patient' && Number(record.patientId) !== Number(currentUserId)) {
      throw new ForbiddenException('Bạn chỉ có thể xem hồ sơ của chính mình');
    }

    return record;
  }

  /**
   * Lấy chi tiết một hồ sơ
   * - Bệnh nhân chỉ xem được hồ sơ của chính mình
   * - Bác sĩ có thể xem bất kỳ hồ sơ nào
   * Lưu ý: Route này phải đặt SAU các route cụ thể như 'patient/:patientId' và 'doctor/:doctorId'
   * để tránh conflict routing
   */
  @Get(':id')
  @AuditLog('VIEW_MEDICAL_RECORD', 'medical_record')
  async findOne(@Request() req, @Param('id', ParseIntPipe) id: number) {
    console.log(`[MedicalRecordController] Getting record with id: ${id}`);
    const record = await this.service.findOne(id);
    const currentUserId = req.user.id;
    const currentUserRole = req.user.role;

    // Nếu là bệnh nhân, chỉ cho phép xem hồ sơ của chính mình
    if (currentUserRole === 'patient' && Number(record.patientId) !== Number(currentUserId)) {
      throw new ForbiddenException('Bạn chỉ có thể xem hồ sơ của chính mình');
    }

    return record;
  }

  /**
   * Lấy danh sách file đính kèm của một hồ sơ
   */
  @Get(':id/files')
  async listFiles(@Param('id', ParseIntPipe) id: number) {
    const record = await this.service.findOne(id);
    return this.service.getAttachments(record);
  }

  /**
   * Upload một file tài liệu/xét nghiệm gắn với hồ sơ
   * - Lưu file vào /uploads/medical-records
   * - Cập nhật trường attachments (JSON array) trong MedicalRecord
   */
  @Post(':id/files')
  @UseInterceptors(
    FileInterceptor('file', {
      storage: diskStorage({
        destination: (req, file, cb) => {
          const uploadPath = path.join(__dirname, '../../uploads/medical-records');
          fs.mkdirSync(uploadPath, { recursive: true });
          cb(null, uploadPath);
        },
        filename: (req, file, cb) => {
          const ext = path.extname(file.originalname);
          const name = `record_${req.params.id}_${Date.now()}${ext}`;
          cb(null, name);
        },
      }),
    }),
  )
  async uploadFile(
    @Request() req,
    @Param('id', ParseIntPipe) id: number,
    @UploadedFile() file: Express.Multer.File,
  ) {
    if (!file) {
      throw new ForbiddenException('No file uploaded');
    }

    const fileUrl = `/uploads/medical-records/${file.filename}`;
    const meta = {
      id: `${Date.now()}_${file.filename}`,
      url: fileUrl,
      originalName: file.originalname,
      mimeType: file.mimetype,
      size: file.size,
      uploadedBy: Number(req.user.id),
      uploadedAt: new Date().toISOString(),
    };

    const updated = await this.service.addAttachment(id, meta, {
      id: Number(req.user.id),
      role: req.user.role,
    });

    return {
      recordId: updated.id,
      file: meta,
      attachments: this.service.getAttachments(updated),
    };
  }

  /**
   * Cập nhật hồ sơ
   */
  @Patch(':id')
  update(
    @Param('id', ParseIntPipe) id: number,
    @Body() dto: Partial<CreateMedicalRecordDto>,
  ) {
    return this.service.update(id, dto);
  }
}

