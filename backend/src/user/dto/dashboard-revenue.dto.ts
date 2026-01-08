export class RevenueDataPoint {
  date: string; // ISO date string
  revenue: number;
  appointments: number;
}

export class DashboardRevenueDto {
  last7Days: RevenueDataPoint[];
  byWeek: RevenueDataPoint[]; // Last 4 weeks
  byMonth: RevenueDataPoint[]; // Last 6 months
}

