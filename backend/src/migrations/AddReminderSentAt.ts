import { MigrationInterface, QueryRunner, TableColumn } from 'typeorm';

export class AddReminderSentAt1763000000000 implements MigrationInterface {
  public async up(queryRunner: QueryRunner): Promise<void> {
    // Kiểm tra xem cột đã tồn tại chưa
    const table = await queryRunner.getTable('Appointments');
    const hasColumn = table?.findColumnByName('reminderSentAt');
    
    if (!hasColumn) {
      await queryRunner.addColumn(
        'Appointments',
        new TableColumn({
          name: 'reminderSentAt',
          type: 'datetime2',
          isNullable: true,
        }),
      );
    }
  }

  public async down(queryRunner: QueryRunner): Promise<void> {
    const table = await queryRunner.getTable('Appointments');
    const hasColumn = table?.findColumnByName('reminderSentAt');
    
    if (hasColumn) {
      await queryRunner.dropColumn('Appointments', 'reminderSentAt');
    }
  }
}


