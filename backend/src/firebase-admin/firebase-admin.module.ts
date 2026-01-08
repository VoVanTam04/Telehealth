// backend/src/firebase-admin.module.ts
import { Global, Module, Logger } from '@nestjs/common';
import { ConfigModule, ConfigService } from '@nestjs/config';
import * as admin from 'firebase-admin';
import * as fs from 'fs';

@Global()
@Module({
  imports: [ConfigModule.forRoot({ isGlobal: true })],
  providers: [
    {
      provide: 'FIREBASE_ADMIN',
      inject: [ConfigService],
      useFactory: (cfg: ConfigService) => {
        const logger = new Logger('FirebaseAdmin');
        if (!admin.apps.length) {
          const databaseURL = cfg.get<string>('FIREBASE_DATABASE_URL');
          if (!databaseURL) {
            throw new Error('Missing FIREBASE_DATABASE_URL in env');
          }

          // 2 đường: dùng service-account.json (nếu có) hoặc applicationDefault()
          const credPath = cfg.get<string>('GOOGLE_APPLICATION_CREDENTIALS');
          let credential: admin.credential.Credential;

          if (credPath && fs.existsSync(credPath)) {
            const sa = JSON.parse(fs.readFileSync(credPath, 'utf8'));
            credential = admin.credential.cert(sa);
          } else {
            // sẽ đọc từ GOOGLE_APPLICATION_CREDENTIALS nếu đã set env
            credential = admin.credential.applicationDefault();
          }

          admin.initializeApp({
            credential,
            databaseURL, // ⭐ BẮT BUỘC
          });

          const opts: any = admin.app().options || {};
          logger.log(`Firebase initialized. projectId=${opts?.credential?.projectId || opts?.projectId || '(unknown)'} dbURL=${databaseURL}`);
        }
        return admin.app();
      },
    },
  ],
  exports: ['FIREBASE_ADMIN'],
})
export class FirebaseAdminModule {}
