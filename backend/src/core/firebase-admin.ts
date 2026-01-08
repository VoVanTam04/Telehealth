// src/core/firebase-admin.ts
import { App, cert, getApp, getApps, initializeApp, applicationDefault } from 'firebase-admin/app';
import { readFileSync, existsSync } from 'fs';
import * as path from 'path';

export function ensureFirebaseAdmin(): App {
  const dbURL = process.env.FIREBASE_DATABASE_URL;
  if (!dbURL) throw new Error('FIREBASE_DATABASE_URL is not set');

  // ✅ Nếu đã init ở đâu đó rồi (hoặc do hot-reload), tái dùng ngay
  if (getApps().length) return getApp();

  // Chỉ dựng credential khi THẬT SỰ cần init lần đầu
  let credential: ReturnType<typeof cert> | ReturnType<typeof applicationDefault> | undefined;

  // 1) Ưu tiên env nguyên JSON
  const rawJson = process.env.FIREBASE_SERVICE_ACCOUNT_JSON;
  if (rawJson) {
    credential = cert(JSON.parse(rawJson));
  } else {
    // 2) Thử theo đường dẫn file (Windows path dùng forward-slash như bạn đã set)
    const tryPaths = [
      process.env.GOOGLE_APPLICATION_CREDENTIALS,                 // ví dụ: D:/DACN/telehealth/backend/service-account.json
      path.resolve(process.cwd(), 'service-account.json'),
      path.resolve(__dirname, '../../service-account.json'),
    ].filter(Boolean) as string[];

    for (const p of tryPaths) {
      try {
        if (existsSync(p)) {
          credential = cert(JSON.parse(readFileSync(p, 'utf8')));
          break;
        }
      } catch {
        // ignore
      }
    }
  }

  // 3) Fallback: Application Default Credentials (ADC)
  if (!credential) {
    credential = applicationDefault();
  }

  // ✅ Init 1 lần duy nhất
  return initializeApp({
    credential,
    databaseURL: dbURL,
  });
}
