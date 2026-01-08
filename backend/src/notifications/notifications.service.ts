import { Injectable, OnModuleInit } from '@nestjs/common';
import * as admin from 'firebase-admin';

@Injectable()
export class NotificationsService implements OnModuleInit {
  onModuleInit() {
    if (!admin.apps.length) {
      const json = process.env.FIREBASE_ADMIN_JSON;
      if (!json) {
        // Không throw để BE vẫn chạy nếu bạn chưa cấu hình push trên local
        // console.warn('FIREBASE_ADMIN_JSON is missing');
        return;
      }
      admin.initializeApp({
        credential: admin.credential.cert(JSON.parse(json)),
      });
    }
  }

  async sendToToken(
    token: string,
    title: string,
    body: string,
    data?: Record<string, string>,
  ) {
    if (!admin.apps.length) return; // chưa init thì bỏ qua
    await admin.messaging().send({
      token,
      notification: { title, body },
      data,
      android: {
        priority: 'high',
        notification: { channelId: 'messages', sound: 'default' },
      },
    });
  }
}
