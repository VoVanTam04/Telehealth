import { Injectable, Logger } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { Repository } from 'typeorm';
import { AuditLog } from './audit-log.entity';

@Injectable()
export class AuditLogService {
  private readonly logger = new Logger(AuditLogService.name);

  constructor(
    @InjectRepository(AuditLog)
    private readonly repo: Repository<AuditLog>,
  ) {}

  /**
   * Ghi log hoạt động
   */
  async log(
    action: string,
    resourceType: string,
    resourceId: number | null,
    userId: number | null,
    ipAddress?: string,
    userAgent?: string,
    metadata?: Record<string, any>,
  ): Promise<AuditLog> {
    const log = this.repo.create({
      userId,
      action,
      resourceType,
      resourceId,
      ipAddress: ipAddress || null,
      userAgent: userAgent || null,
      metadata: metadata ? JSON.stringify(metadata) : null,
    });

    const saved = await this.repo.save(log);
    this.logger.debug(`Audit log created: ${action} on ${resourceType}:${resourceId} by user:${userId}`);
    return saved;
  }

  /**
   * Lấy danh sách audit logs (Admin only)
   */
  async getLogs(
    filters?: {
      userId?: number;
      action?: string;
      resourceType?: string;
      startDate?: Date;
      endDate?: Date;
    },
    page: number = 1,
    limit: number = 50,
  ) {
    const query = this.repo.createQueryBuilder('log');

    if (filters?.userId) {
      query.andWhere('log.userId = :userId', { userId: filters.userId });
    }
    if (filters?.action) {
      query.andWhere('log.action = :action', { action: filters.action });
    }
    if (filters?.resourceType) {
      query.andWhere('log.resourceType = :resourceType', { resourceType: filters.resourceType });
    }
    if (filters?.startDate) {
      query.andWhere('log.createdAt >= :startDate', { startDate: filters.startDate });
    }
    if (filters?.endDate) {
      query.andWhere('log.createdAt <= :endDate', { endDate: filters.endDate });
    }

    query.orderBy('log.createdAt', 'DESC');
    query.skip((page - 1) * limit);
    query.take(limit);

    const [logs, total] = await query.getManyAndCount();

    return {
      logs: logs.map(log => ({
        ...log,
        metadata: log.metadata ? JSON.parse(log.metadata) : null,
      })),
      total,
      page,
      limit,
    };
  }
}


