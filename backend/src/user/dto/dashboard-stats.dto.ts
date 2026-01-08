export class DashboardStatsDto {
  today: {
    appointments: number;
    revenue: number;
  };
  thisWeek: {
    appointments: number;
    revenue: number;
  };
  thisMonth: {
    appointments: number;
    revenue: number;
  };
  total: {
    appointments: number;
    revenue: number;
  };
  waitingRoom: {
    checkedIn: number;
    unpaid: number;
    pending: number;
  };
  alerts: {
    pendingApprovals: number;
    pendingPayments: number;
    upcomingIn30Min: number;
  };
}

