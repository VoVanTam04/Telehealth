import { MigrationInterface, QueryRunner } from "typeorm";

export class AddDoctorBankColumns1761720018931 implements MigrationInterface {
    name = 'AddDoctorBankColumns1761720018931'

    public async up(queryRunner: QueryRunner): Promise<void> {
        await queryRunner.query(`ALTER TABLE "Appointments" DROP CONSTRAINT "FK_Appointments_Doctor"`);
        await queryRunner.query(`ALTER TABLE "Appointments" DROP CONSTRAINT "FK_Appointments_Patient"`);
        await queryRunner.query(`ALTER TABLE "password_resets" DROP CONSTRAINT "FK_password_resets_users"`);
        await queryRunner.query(`DROP INDEX "IX_triage_logs_userId" ON "triage_logs"`);
        await queryRunner.query(`DROP INDEX "IX_Appointments_doctor_time" ON "Appointments"`);
        await queryRunner.query(`DROP INDEX "IX_Users_role" ON "Users"`);
        await queryRunner.query(`DROP INDEX "IX_password_resets_expires_at" ON "password_resets"`);
        await queryRunner.query(`DROP INDEX "IX_password_resets_user_id" ON "password_resets"`);
        await queryRunner.query(`ALTER TABLE "Appointments" ADD "doctorBank" nvarchar(50)`);
        await queryRunner.query(`ALTER TABLE "Appointments" ADD "doctorBankAccount" nvarchar(50)`);
        await queryRunner.query(`ALTER TABLE "triage_logs" DROP CONSTRAINT "DF_cf6428c73d83fbcf4b6b0ac1ba9"`);
        await queryRunner.query(`ALTER TABLE "triage_logs" DROP COLUMN "userId"`);
        await queryRunner.query(`ALTER TABLE "triage_logs" ADD "userId" uniqueidentifier`);
        await queryRunner.query(`ALTER TABLE "triage_logs" DROP COLUMN "historyKeywords"`);
        await queryRunner.query(`ALTER TABLE "triage_logs" ADD "historyKeywords" nvarchar(400)`);
        await queryRunner.query(`ALTER TABLE "triage_logs" DROP COLUMN "symptomKeywords"`);
        await queryRunner.query(`ALTER TABLE "triage_logs" ADD "symptomKeywords" nvarchar(400)`);
        await queryRunner.query(`ALTER TABLE "triage_logs" DROP COLUMN "suggestion"`);
        await queryRunner.query(`ALTER TABLE "triage_logs" ADD "suggestion" nvarchar(200)`);
        await queryRunner.query(`ALTER TABLE "triage_logs" DROP CONSTRAINT "DF_24178e8052440b7ca2c600076fe"`);
        await queryRunner.query(`ALTER TABLE "triage_logs" ADD CONSTRAINT "DF_24178e8052440b7ca2c600076fe" DEFAULT getdate() FOR "createdAt"`);
        await queryRunner.query(`ALTER TABLE "Appointments" ALTER COLUMN "paymentStatus" nvarchar(20) NOT NULL`);
        await queryRunner.query(`ALTER TABLE "password_resets" DROP CONSTRAINT "DF_4816377aa98211c1de34469e742"`);
        await queryRunner.query(`ALTER TABLE "password_resets" DROP CONSTRAINT "DF_17a89f73110f4d21bfdd1172a33"`);
        await queryRunner.query(`ALTER TABLE "password_resets" ADD CONSTRAINT "DF_17a89f73110f4d21bfdd1172a33" DEFAULT getdate() FOR "created_at"`);
        await queryRunner.query(`ALTER TABLE "password_resets" ALTER COLUMN "updated_at" datetime2 NOT NULL`);
        await queryRunner.query(`ALTER TABLE "password_resets" DROP CONSTRAINT "DF_13c30098f274732a3d65d1c2a98"`);
        await queryRunner.query(`ALTER TABLE "password_resets" ADD CONSTRAINT "DF_13c30098f274732a3d65d1c2a98" DEFAULT getdate() FOR "updated_at"`);
        await queryRunner.query(`CREATE INDEX "IDX_832946caf6458e4498d7365b16" ON "triage_logs" ("userId") `);
        await queryRunner.query(`CREATE INDEX "idx_user_specialty" ON "Users" ("specialty") `);
        await queryRunner.query(`CREATE INDEX "idx_user_city" ON "Users" ("city") `);
        await queryRunner.query(`CREATE INDEX "idx_user_role" ON "Users" ("role") `);
        await queryRunner.query(`CREATE INDEX "IDX_f7a4c3bc48f24df007936d217b" ON "password_resets" ("user_id") `);
        await queryRunner.query(`CREATE INDEX "IDX_49f39bd47382585468191d33b5" ON "password_resets" ("expires_at") `);
        await queryRunner.query(`ALTER TABLE "password_resets" ADD CONSTRAINT "FK_f7a4c3bc48f24df007936d217be" FOREIGN KEY ("user_id") REFERENCES "Users"("id") ON DELETE CASCADE ON UPDATE NO ACTION`);
    }

    public async down(queryRunner: QueryRunner): Promise<void> {
        await queryRunner.query(`ALTER TABLE "password_resets" DROP CONSTRAINT "FK_f7a4c3bc48f24df007936d217be"`);
        await queryRunner.query(`DROP INDEX "IDX_49f39bd47382585468191d33b5" ON "password_resets"`);
        await queryRunner.query(`DROP INDEX "IDX_f7a4c3bc48f24df007936d217b" ON "password_resets"`);
        await queryRunner.query(`DROP INDEX "idx_user_role" ON "Users"`);
        await queryRunner.query(`DROP INDEX "idx_user_city" ON "Users"`);
        await queryRunner.query(`DROP INDEX "idx_user_specialty" ON "Users"`);
        await queryRunner.query(`DROP INDEX "IDX_832946caf6458e4498d7365b16" ON "triage_logs"`);
        await queryRunner.query(`ALTER TABLE "password_resets" DROP CONSTRAINT "DF_13c30098f274732a3d65d1c2a98"`);
        await queryRunner.query(`ALTER TABLE "password_resets" ADD CONSTRAINT "DF_13c30098f274732a3d65d1c2a98" DEFAULT sysutcdatetime() FOR "updated_at"`);
        await queryRunner.query(`ALTER TABLE "password_resets" ALTER COLUMN "updated_at" datetime2 NOT NULL`);
        await queryRunner.query(`ALTER TABLE "password_resets" DROP CONSTRAINT "DF_17a89f73110f4d21bfdd1172a33"`);
        await queryRunner.query(`ALTER TABLE "password_resets" ADD CONSTRAINT "DF_17a89f73110f4d21bfdd1172a33" DEFAULT sysutcdatetime() FOR "created_at"`);
        await queryRunner.query(`ALTER TABLE "password_resets" ADD CONSTRAINT "DF_4816377aa98211c1de34469e742" DEFAULT newid() FOR "id"`);
        await queryRunner.query(`ALTER TABLE "Appointments" ALTER COLUMN "paymentStatus" nvarchar(20)`);
        await queryRunner.query(`ALTER TABLE "triage_logs" DROP CONSTRAINT "DF_24178e8052440b7ca2c600076fe"`);
        await queryRunner.query(`ALTER TABLE "triage_logs" ADD CONSTRAINT "DF_24178e8052440b7ca2c600076fe" DEFAULT sysutcdatetime() FOR "createdAt"`);
        await queryRunner.query(`ALTER TABLE "triage_logs" DROP COLUMN "suggestion"`);
        await queryRunner.query(`ALTER TABLE "triage_logs" ADD "suggestion" nvarchar(300)`);
        await queryRunner.query(`ALTER TABLE "triage_logs" DROP COLUMN "symptomKeywords"`);
        await queryRunner.query(`ALTER TABLE "triage_logs" ADD "symptomKeywords" nvarchar(1000)`);
        await queryRunner.query(`ALTER TABLE "triage_logs" DROP COLUMN "historyKeywords"`);
        await queryRunner.query(`ALTER TABLE "triage_logs" ADD "historyKeywords" nvarchar(1000)`);
        await queryRunner.query(`ALTER TABLE "triage_logs" DROP COLUMN "userId"`);
        await queryRunner.query(`ALTER TABLE "triage_logs" ADD "userId" nvarchar(36)`);
        await queryRunner.query(`ALTER TABLE "triage_logs" ADD CONSTRAINT "DF_cf6428c73d83fbcf4b6b0ac1ba9" DEFAULT newid() FOR "id"`);
        await queryRunner.query(`ALTER TABLE "Appointments" DROP COLUMN "doctorBankAccount"`);
        await queryRunner.query(`ALTER TABLE "Appointments" DROP COLUMN "doctorBank"`);
        await queryRunner.query(`CREATE INDEX "IX_password_resets_user_id" ON "password_resets" ("user_id") `);
        await queryRunner.query(`CREATE INDEX "IX_password_resets_expires_at" ON "password_resets" ("expires_at") `);
        await queryRunner.query(`CREATE INDEX "IX_Users_role" ON "Users" ("role") `);
        await queryRunner.query(`CREATE INDEX "IX_Appointments_doctor_time" ON "Appointments" ("doctorId", "appointmentTime") `);
        await queryRunner.query(`CREATE INDEX "IX_triage_logs_userId" ON "triage_logs" ("userId") `);
        await queryRunner.query(`ALTER TABLE "password_resets" ADD CONSTRAINT "FK_password_resets_users" FOREIGN KEY ("user_id") REFERENCES "Users"("id") ON DELETE CASCADE ON UPDATE NO ACTION`);
        await queryRunner.query(`ALTER TABLE "Appointments" ADD CONSTRAINT "FK_Appointments_Patient" FOREIGN KEY ("patientId") REFERENCES "Users"("id") ON DELETE NO ACTION ON UPDATE NO ACTION`);
        await queryRunner.query(`ALTER TABLE "Appointments" ADD CONSTRAINT "FK_Appointments_Doctor" FOREIGN KEY ("doctorId") REFERENCES "Users"("id") ON DELETE NO ACTION ON UPDATE NO ACTION`);
    }

}
