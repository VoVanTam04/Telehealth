import { MigrationInterface, QueryRunner, TableColumn } from 'typeorm';

export class FixDoctorBankColumns implements MigrationInterface {
  public async up(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.addColumn('Appointments', new TableColumn({
      name: 'doctorBank',
      type: 'nvarchar',
      length: '50',
      isNullable: true,
    }));

    await queryRunner.addColumn('Appointments', new TableColumn({
      name: 'doctorBankAccount',
      type: 'nvarchar',
      length: '50',
      isNullable: true,
    }));
  }

  public async down(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.dropColumn('Appointments', 'doctorBank');
    await queryRunner.dropColumn('Appointments', 'doctorBankAccount');
  }
}