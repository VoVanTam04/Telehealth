// src/ai/gemini.client.ts

import { Injectable, Logger } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { GoogleGenerativeAI, HarmCategory, HarmBlockThreshold } from '@google/generative-ai';
import { TriageAIResult } from '../triage/triage-ai-result.interface';

@Injectable()
export class GeminiClient {
  private readonly logger = new Logger(GeminiClient.name);

  constructor(private readonly configService: ConfigService) {}

  async inferTriage(input: {
    age: number;
    gender: string;
    history?: string;
    symptoms: string;
  }): Promise<TriageAIResult> {
    const apiKey = this.configService.get<string>('GEMINI_API_KEY');
    if (!apiKey) throw new Error('Không tìm thấy GEMINI_API_KEY');

    const genAI = new GoogleGenerativeAI(apiKey);
    const model = genAI.getGenerativeModel({ model: 'gemini-pro' });

    const prompt = this.buildPrompt(input);

    try {
      const result = await model.generateContent({
        contents: [
          {
            role: "user",
            parts: [{ text: prompt }],
          },
        ],
        generationConfig: {
          temperature: 0.3,
          maxOutputTokens: 350,
        },
        safetySettings: [
          { category: HarmCategory.HARM_CATEGORY_DANGEROUS_CONTENT, threshold: HarmBlockThreshold.BLOCK_NONE },
          { category: HarmCategory.HARM_CATEGORY_HATE_SPEECH, threshold: HarmBlockThreshold.BLOCK_NONE },
          { category: HarmCategory.HARM_CATEGORY_HARASSMENT, threshold: HarmBlockThreshold.BLOCK_NONE },
          { category: HarmCategory.HARM_CATEGORY_SEXUALLY_EXPLICIT, threshold: HarmBlockThreshold.BLOCK_NONE },
        ],
      });

      const text = result.response.candidates?.[0]?.content?.parts?.[0]?.text ?? '';
      // Bạn cần Gemini trả về JSON đúng mẫu, hoặc parse thủ công nếu bị dư text
      let jsonText = text;
      // Nếu Gemini trả dư giải thích, cắt lấy phần JSON
      const jsonStart = text.indexOf('{');
      const jsonEnd = text.lastIndexOf('}');
      if (jsonStart >= 0 && jsonEnd > jsonStart) {
        jsonText = text.slice(jsonStart, jsonEnd + 1);
      }

      let data: TriageAIResult;
      try {
        data = JSON.parse(jsonText);
      } catch (e) {
        this.logger.error('Lỗi parse JSON từ Gemini', e, jsonText);
        throw new Error('Gemini trả về không hợp lệ');
      }

      // Validate kết quả
      if (!data || typeof data.risk_score !== 'number' || !data.risk_label) {
        this.logger.error('Kết quả Gemini thiếu trường bắt buộc', data);
        throw new Error('Gemini trả về kết quả không hợp lệ');
      }

      return data;
    } catch (error) {
      this.logger.error('Lỗi khi gọi Gemini', error.message, error.response?.data ?? error);
      throw new Error('Không thể kết nối Gemini');
    }
  }

  buildPrompt(input: { age: number; gender: string; history?: string; symptoms: string }) {
    return `
Thông tin bệnh nhân:
- Tuổi: ${input.age}
- Giới tính: ${input.gender}
- Tiền sử: ${input.history ?? '(không rõ)'}
- Triệu chứng: ${input.symptoms}

Yêu cầu: Đánh giá nguy cơ dựa trên thông tin trên, trả về một object JSON với các trường:
{
  "risk_score": 0-1 (xác suất nguy cơ, số thập phân),
  "risk_label": "Thấp" | "Trung bình" | "Cao",
  "suggestion": (ngắn gọn, nếu có nên ưu tiên khám sớm khoa gì)
}
Chỉ trả về đúng object JSON như mẫu, không giải thích thêm.`;
  }
}
