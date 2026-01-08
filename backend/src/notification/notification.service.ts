import { Injectable, NotFoundException } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { Repository } from 'typeorm';
import { Notification } from './notification.entity';

@Injectable()
export class NotificationService {
  constructor(
    @InjectRepository(Notification)
    private repo: Repository<Notification>,
  ) {}

  async create(data: {
    userId: number;
    title: string;
    body?: string | null;
    type?: string | null;
    data?: Record<string, any> | null;
  }): Promise<Notification> {
    const notif = this.repo.create({
      userId: data.userId,
      title: data.title,
      body: data.body ?? null,
      type: data.type ?? null,
      data: data.data ? JSON.stringify(data.data) : null,
      isRead: false,
    });
    return await this.repo.save(notif);
  }

  async getUserNotifications(userId: number, limit = 50, offset = 0) {
    const [notifications, total] = await this.repo.findAndCount({
      where: { userId },
      order: { createdAt: 'DESC' },
      take: limit,
      skip: offset,
    });

    return {
      notifications,
      total,
      unreadCount: await this.repo.count({ where: { userId, isRead: false } }),
    };
  }

  async markAsRead(id: number, userId: number): Promise<Notification> {
    const notif = await this.repo.findOne({ where: { id, userId } });
    if (!notif) throw new NotFoundException('Notification not found');

    notif.isRead = true;
    // SỬA: Luôn dùng UTC để đồng bộ với SYSUTCDATETIME() của Entity
    notif.readAt = new Date(new Date().toUTCString()); 
    return await this.repo.save(notif);
  }

  async markAllAsRead(userId: number): Promise<number> {
    const result = await this.repo.update(
      { userId, isRead: false },
      { 
        isRead: true, 
        // SỬA: Đồng bộ UTC
        readAt: new Date(new Date().toUTCString()) 
      },
    );
    return result.affected ?? 0;
  }

  async getUnreadCount(userId: number): Promise<number> {
    return await this.repo.count({ where: { userId, isRead: false } });
  }
}

