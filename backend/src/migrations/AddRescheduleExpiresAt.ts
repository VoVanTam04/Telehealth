import { MigrationInterface, QueryRunner, TableColumn } from 'typeorm';

export class AddRescheduleExpiresAt1762000000000 implements MigrationInterface {
  public async up(queryRunner: QueryRunner): Promise<void> {
    // Kiểm tra xem cột đã tồn tại chưa
    const table = await queryRunner.getTable('Appointments');
    const hasColumn = table?.findColumnByName('rescheduleExpiresAt');
    
    if (!hasColumn) {
      await queryRunner.addColumn(
        'Appointments',
        new TableColumn({
          name: 'rescheduleExpiresAt',
          type: 'datetime2',
          isNullable: true,
        }),
      );
    }
  }

  public async down(queryRunner: QueryRunner): Promise<void> {
    const table = await queryRunner.getTable('Appointments');
    const hasColumn = table?.findColumnByName('rescheduleExpiresAt');
    
    if (hasColumn) {
      await queryRunner.dropColumn('Appointments', 'rescheduleExpiresAt');
    }
  }
}

