// src/triage/triage-ai-result.interface.ts

/**
 * Định nghĩa dữ liệu trả về từ AI triage
 */
export interface TriageAIResult {
  risk_score: number;
  risk_label: 'Thấp' | 'Trung bình' | 'Cao';
  suggestion?: string;
}
