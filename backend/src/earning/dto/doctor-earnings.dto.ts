// src/earnings/dto/doctor-earnings.dto.ts
export class DoctorTransactionDto {
  id: number;
  date: string;          // ISO
  amount: number;        // VND
  paymentStatus: 'PAID' | 'PENDING' | 'REFUNDED';
  patientName: string;
}

export class DoctorEarningsDto {
  total: number;           // Tổng tiền đã thanh toán trong khoảng
  completedCount: number;  // lịch đã khám (status=COMPLETED)
  pendingCount: number;    // lịch chờ thanh toán (paymentStatus=PENDING)
  transactions: DoctorTransactionDto[];
}
