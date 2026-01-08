import {
  Controller,
  Post,
  Get,
  Body,
  Param,
  Query,
  UseGuards,
  Request,
  ParseIntPipe,
} from '@nestjs/common';
import { ReviewService } from './review.service';
import { CreateReviewDto } from './dto/create-review.dto';
import { JwtAuthGuard } from '../auth/jwt-auth.guard';

@Controller('reviews')
export class ReviewController {
  constructor(private readonly reviewService: ReviewService) {}

  @Post()
  @UseGuards(JwtAuthGuard)
  async create(@Request() req, @Body() dto: CreateReviewDto) {
    const patientId = req.user.id;
    return await this.reviewService.create(patientId, dto);
  }

  @Get('doctor/:doctorId')
  async getDoctorReviews(
    @Param('doctorId', ParseIntPipe) doctorId: number,
    @Query('limit') limit?: number,
    @Query('offset') offset?: number,
  ) {
    return await this.reviewService.getDoctorReviews(
      doctorId,
      limit ? Number(limit) : 10,
      offset ? Number(offset) : 0,
    );
  }

  @Get('doctor/:doctorId/stats')
  async getDoctorRatingStats(@Param('doctorId', ParseIntPipe) doctorId: number) {
    return await this.reviewService.getDoctorRatingStats(doctorId);
  }

  @Get('appointment/:appointmentId')
  @UseGuards(JwtAuthGuard)
  async getPatientReview(
    @Request() req,
    @Param('appointmentId', ParseIntPipe) appointmentId: number,
  ) {
    const patientId = req.user.id;
    return await this.reviewService.getPatientReview(patientId, appointmentId);
  }
}
