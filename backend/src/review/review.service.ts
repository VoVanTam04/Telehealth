import { Injectable, NotFoundException, BadRequestException } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { Repository } from 'typeorm';
import { Review } from './review.entity';
import { CreateReviewDto } from './dto/create-review.dto';
import { Appointment } from '../appointment/appointment.entity';

@Injectable()
export class ReviewService {
  constructor(
    @InjectRepository(Review)
    private reviewRepo: Repository<Review>,
    @InjectRepository(Appointment)
    private appointmentRepo: Repository<Appointment>,
  ) {}

  async create(patientId: number, dto: CreateReviewDto): Promise<Review> {
    // Kiểm tra appointment có tồn tại và thuộc về patient này không
    if (dto.appointmentId) {
      const appointment = await this.appointmentRepo.findOne({
        where: { id: dto.appointmentId, patientId },
      });
      if (!appointment) {
        throw new NotFoundException('Appointment not found');
      }
      if (appointment.status !== 'COMPLETED') {
        throw new BadRequestException('Can only review completed appointments');
      }
      // Kiểm tra đã review chưa
      const existing = await this.reviewRepo.findOne({
        where: { appointmentId: dto.appointmentId },
      });
      if (existing) {
        throw new BadRequestException('Appointment already reviewed');
      }
    }

    // Kiểm tra đã review bác sĩ này chưa (nếu không có appointmentId)
    if (!dto.appointmentId) {
      const existing = await this.reviewRepo.findOne({
        where: { doctorId: dto.doctorId, patientId },
      });
      if (existing) {
        throw new BadRequestException('You have already reviewed this doctor');
      }
    }

    const review = this.reviewRepo.create({
      appointmentId: dto.appointmentId ?? null,
      doctorId: dto.doctorId,
      patientId,
      rating: dto.rating,
      comment: dto.comment ?? null,
    });

    return await this.reviewRepo.save(review);
  }

  async getDoctorReviews(doctorId: number, limit = 10, offset = 0) {
    const [reviews, total] = await this.reviewRepo.findAndCount({
      where: { doctorId },
      order: { createdAt: 'DESC' },
      take: limit,
      skip: offset,
    });

    return {
      reviews,
      total,
      limit,
      offset,
    };
  }

  async getDoctorRatingStats(doctorId: number) {
    const reviews = await this.reviewRepo.find({
      where: { doctorId },
      select: ['rating'],
    });

    if (reviews.length === 0) {
      return {
        averageRating: 0,
        totalReviews: 0,
        ratingDistribution: { 5: 0, 4: 0, 3: 0, 2: 0, 1: 0 },
      };
    }

    const totalRating = reviews.reduce((sum, r) => sum + r.rating, 0);
    const averageRating = totalRating / reviews.length;

    const distribution = { 5: 0, 4: 0, 3: 0, 2: 0, 1: 0 };
    reviews.forEach((r) => {
      distribution[r.rating as keyof typeof distribution]++;
    });

    return {
      averageRating: Math.round(averageRating * 10) / 10, // Làm tròn 1 chữ số
      totalReviews: reviews.length,
      ratingDistribution: distribution,
    };
  }

  async getPatientReview(patientId: number, appointmentId: number): Promise<Review | null> {
    return await this.reviewRepo.findOne({
      where: { patientId, appointmentId },
    });
  }
}
