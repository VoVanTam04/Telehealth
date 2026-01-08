import { DataSource } from 'typeorm';
import { config } from 'dotenv';

config();

const isNamed = !!process.env.DB_INSTANCE && process.env.DB_INSTANCE.trim() !== '';

const AppDataSource = new DataSource({
  type: 'mssql',
  host: process.env.DB_HOST || '127.0.0.1',
  ...(isNamed ? {} : { port: Number(process.env.DB_PORT || 1433) }),
  username: process.env.DB_USER || 'sa',
  password: process.env.DB_PASS || '123456',
  database: process.env.DB_NAME || 'telehealth_db',
  synchronize: false,
  logging: ['error', 'warn'],
  options: {
    encrypt: false,
    trustServerCertificate: true,
    enableArithAbort: true,
    ...(isNamed ? { instanceName: process.env.DB_INSTANCE } : {}),
  },
  entities: ['dist/**/*.entity.js'],
  migrations: ['dist/src/migrations/*.js'],
});

export default AppDataSource;