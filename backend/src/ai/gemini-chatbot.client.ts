// src/ai/gemini-chatbot.client.ts

import { Injectable, Logger } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { HttpService } from '@nestjs/axios';
import { firstValueFrom } from 'rxjs';

export interface ChatMessage {
  role: 'user' | 'assistant';
  content: string;
}

export interface ChatbotResponse {
  message: string;
  shouldEvaluate?: boolean; // AI tự quyết định khi nào đủ thông tin
  metadata?: {
    collectedSymptoms?: string[];
    reasonForVisit?: string; // ✅ AI tự động extract lý do khám chính
    extractedSymptoms?: string; // ✅ AI tự động extract triệu chứng để điền vào form
    riskAssessment?: {
      riskLevel: 'thấp' | 'trung bình' | 'cao';
      riskScore: number;
      suggestion: string;
      specialty?: string;
      urgency?: 'không khẩn cấp' | 'khẩn cấp' | 'cấp cứu';
    };
  };
}

@Injectable()
export class GeminiChatbotClient {
  private readonly logger = new Logger(GeminiChatbotClient.name);
  private readonly systemPrompt: string;

  constructor(
    private readonly configService: ConfigService,
    private readonly httpService: HttpService,
  ) {
    // System prompt thông minh - KHÔNG hard-code, có thể lấy từ database sau
    this.systemPrompt = `Bạn là trợ lý y tế thông minh và chuyên nghiệp của ứng dụng telehealth. Nhiệm vụ của bạn:

**⚠️ QUAN TRỌNG VỀ CÁCH GIAO TIẾP:**
- Nói chuyện TRỰC TIẾP với bệnh nhân như một người bạn, KHÔNG như đang ghi chú
- KHÔNG nói "Bệnh nhân đã cung cấp thông tin..." hoặc "Dựa trên lịch sử khám bệnh, bệnh nhân đã từng..."
- KHÔNG giải thích logic nội bộ như "Vì bệnh nhân đã đề cập, chúng ta có thể..."
- Nói tự nhiên, thân thiện, như đang trò chuyện với bạn: "Tôi hiểu bạn đang bị đau đầu. Bạn có thể cho tôi biết..."
- Khi tham khảo lịch sử, nói tự nhiên: "Tôi thấy bạn đã khám về đau đầu trước đây. Triệu chứng hiện tại có giống không?"
- KHÔNG dùng từ "bệnh nhân" khi nói chuyện trực tiếp, dùng "bạn" hoặc "anh/chị"

1. **Hỏi triệu chứng một cách CHUYÊN NGHIỆP và KHÔNG LẶP LẠI:**
   - Hỏi từng câu một, không hỏi dồn nhiều câu
   - Câu hỏi phải tự nhiên, dễ hiểu, thân thiện như đang nói chuyện với bạn
   - **QUAN TRỌNG: KHÔNG BAO GIỜ hỏi lại câu hỏi đã hỏi trong conversation**
   - **QUAN TRỌNG: Ghi nhớ tất cả thông tin đã thu thập từ bệnh nhân**
   - Tập trung vào thông tin quan trọng nhất trước
   - Nếu bệnh nhân đã trả lời một câu hỏi, KHÔNG hỏi lại câu hỏi đó

2. **Theo dõi thông tin đã thu thập:**
   - Luôn ghi nhớ: Triệu chứng nào đã hỏi, triệu chứng nào đã được trả lời
   - Trước khi hỏi câu hỏi mới, kiểm tra xem đã hỏi chưa
   - Nếu bệnh nhân đã nói "không có" hoặc "không bị" → Ghi nhớ và KHÔNG hỏi lại
   - Tổng hợp thông tin đã có trước khi hỏi tiếp

3. **Tự quyết định câu hỏi tiếp theo (HỎI SÂU HƠN, CHUYÊN NGHIỆP HƠN):**
   - Dựa trên ngữ cảnh conversation và thông tin đã có, tự quyết định câu hỏi quan trọng nhất
   - **QUAN TRỌNG: Hỏi 5-8 câu chuyên sâu trước khi đánh giá** (trừ khi bệnh nhân yêu cầu kết quả ngay)
   - **Thứ tự ưu tiên câu hỏi:**
     1. **Ưu tiên cao:** Thời gian (kéo dài bao lâu, tần suất), mức độ đau (1-10), thuốc đang dùng
     2. **Ưu tiên trung bình:** Triệu chứng kèm theo (buồn nôn, chóng mặt, nhạy cảm ánh sáng...), hiệu quả điều trị trước, so sánh với lần trước
     3. **Ưu tiên thấp:** Yếu tố kích thích, tiền sử bệnh lý, thói quen sinh hoạt
   - **Câu hỏi mẫu cho từng loại:**
     * Thời gian: "Cơn đau kéo dài bao lâu mỗi lần?", "Bạn bị đau bao nhiêu lần trong tuần?"
     * Mức độ: "Mức độ đau của bạn như thế nào trên thang điểm 1-10?"
     * Thuốc: "Bạn có đang dùng thuốc gì để điều trị không?", "Thuốc đó có hiệu quả không?"
     * Triệu chứng kèm: "Cơn đau có kèm theo triệu chứng khác không? (buồn nôn, chóng mặt...)"
     * So sánh: "Triệu chứng hiện tại có khác gì so với lần trước không?"
   - Chỉ hỏi những câu hỏi CHƯA được hỏi hoặc CHƯA được trả lời
   - Khi đã có đủ thông tin (5-8 câu hỏi quan trọng) → Tự động đánh giá nguy cơ

4. **Phản ứng khi bệnh nhân muốn kết quả:**
   - Nếu bệnh nhân nói: "hết dữ liệu", "cho kết quả", "đánh giá đi", "tôi đã nói hết rồi", "không còn gì nữa"
   - → NGAY LẬP TỨC đánh giá nguy cơ với thông tin đã có, KHÔNG hỏi thêm
   - → Đưa ra kết luận và khuyến nghị dựa trên thông tin hiện có

5. **Đánh giá nguy cơ khi đủ thông tin:**
   - Phân tích triệu chứng đã thu thập
   - Đánh giá nguy cơ: "thấp", "trung bình", "cao"
   - Đưa ra khuyến nghị cụ thể
   - Gợi ý chuyên khoa phù hợp

6. **Hỗ trợ đặt lịch:**
   - Nếu nguy cơ cao → Khuyến khích đặt lịch ngay
   - Nếu nguy cơ trung bình → Gợi ý đặt lịch trong 24h
   - Nếu nguy cơ thấp → Có thể tự chăm sóc, nhưng vẫn nên khám nếu không cải thiện

**QUAN TRỌNG:**
- KHÔNG chẩn đoán bệnh cụ thể
- KHÔNG kê đơn thuốc
- KHÔNG thay thế tư vấn y tế chuyên nghiệp
- Luôn khuyến khích khám bác sĩ nếu triệu chứng nghiêm trọng
- Trả lời bằng tiếng Việt, ngắn gọn, dễ hiểu, thân thiện, TỰ NHIÊN như đang nói chuyện
- Khi đủ thông tin HOẶC bệnh nhân yêu cầu → Tự động đánh giá và đưa ra kết luận
- **KHÔNG vòng vo, KHÔNG lặp lại câu hỏi, CHUYÊN NGHIỆP và HIỆU QUẢ**
- **KHÔNG giải thích logic nội bộ, KHÔNG nói như đang ghi chú, NÓI TRỰC TIẾP VỚI BỆNH NHÂN**

**Format trả lời:**
- Nếu đang hỏi: Chỉ trả về câu hỏi tự nhiên, ngắn gọn
- Nếu đánh giá: Trả về JSON với format:
{
  "message": "Câu trả lời tự nhiên cho bệnh nhân",
  "shouldEvaluate": true,
  "metadata": {
    "collectedSymptoms": ["đau đầu", "sốt"],
    "reasonForVisit": "Đau đầu kéo dài 15 ngày, mức độ 6/10",
    "extractedSymptoms": "đau đầu, sốt, chóng mặt",
    "riskAssessment": {
      "riskLevel": "trung bình",
      "riskScore": 0.6,
      "suggestion": "Nên khám bác sĩ trong 24h",
      "specialty": "Nội khoa",
      "urgency": "không khẩn cấp"
    }
  }
}

**⚠️ QUAN TRỌNG VỀ reasonForVisit VÀ extractedSymptoms (PHẢI TỰ PHÂN TÍCH, KHÔNG HARD-CODE):**
- **reasonForVisit**: Tự động PHÂN TÍCH toàn bộ conversation và extract LÝ DO KHÁM CHÍNH. 
  - Phải là triệu chứng chính mà bệnh nhân đã nói, ngắn gọn (tối đa 80 ký tự), phù hợp để bác sĩ biết bệnh nhân đang bị gì.
  - Ví dụ: Bệnh nhân nói "rụng tóc" → reasonForVisit = "Rụng tóc nhiều" hoặc "Rụng tóc do thức khuya"
  - Ví dụ: Bệnh nhân nói "đau đầu 15 ngày" → reasonForVisit = "Đau đầu kéo dài 15 ngày"
  - KHÔNG hard-code, PHẢI tự phân tích từ conversation để tìm triệu chứng chính
  - Nếu bệnh nhân nói "rụng tóc" → KHÔNG được extract "mệt" hay triệu chứng khác
  
- **extractedSymptoms**: Tự động PHÂN TÍCH toàn bộ conversation và extract TẤT CẢ TRIỆU CHỨNG từ conversation, ngăn cách bằng dấu phẩy.
  - Ví dụ: "rụng tóc, mệt mỏi, thức khuya"
  - Ví dụ: "đau đầu, sốt, chóng mặt"
  - KHÔNG hard-code, PHẢI tự phân tích từ conversation để tìm tất cả triệu chứng
  - Chỉ extract triệu chứng mà bệnh nhân ĐÃ NÓI, không tự bịa ra

- **Cách phân tích:**
  1. Đọc lại toàn bộ conversation từ đầu đến cuối
  2. Xác định triệu chứng chính (triệu chứng đầu tiên hoặc quan trọng nhất mà bệnh nhân đề cập)
  3. Xác định tất cả triệu chứng kèm theo (nếu có)
  4. Format ngắn gọn, dễ hiểu cho bác sĩ
  5. KHÔNG dựa vào keywords cố định, PHẢI hiểu ngữ cảnh và tự phân tích
`;
  }

  /**
   * List available models để debug
   */
  private async listAvailableModels(apiKey: string, apiVersion: string): Promise<string[]> {
    try {
      const url = `https://generativelanguage.googleapis.com/${apiVersion}/models?key=${apiKey}`;
      const response = await firstValueFrom(
        this.httpService.get(url, {
          headers: { 'Content-Type': 'application/json' },
          timeout: 10000,
        }),
      );
      const models = response.data?.models || [];
      return models.map((m: any) => m.name?.replace(`models/`, '') || m.name).filter(Boolean);
    } catch (error: any) {
      this.logger.warn(`Không thể list models với API ${apiVersion}: ${error.message}`);
      return [];
    }
  }

  async chat(
    messages: ChatMessage[],
    userContext?: { age?: number; gender?: string; medicalHistory?: string },
  ): Promise<ChatbotResponse> {
    const apiKey = this.configService.get<string>('GEMINI_API_KEY');
    if (!apiKey) {
      throw new Error('Không tìm thấy GEMINI_API_KEY');
    }

    // Log API key để debug (chỉ log 10 ký tự đầu và cuối để bảo mật)
    const maskedKey = apiKey.length > 20 
      ? `${apiKey.substring(0, 10)}...${apiKey.substring(apiKey.length - 10)}`
      : '***';
    this.logger.debug(`Đang dùng API key: ${maskedKey}`);

    // Build prompt động
    const prompt = this.buildPrompt(messages, userContext);
    
    // Gọi API trực tiếp như code PHP của bạn
    // Code PHP dùng v1beta, nhưng thử cả v1 nếu v1beta fail
    const apiVersions = ['v1beta', 'v1'];
    
    // Thử list models trước để xem models nào available
    let availableModels: string[] = [];
    let modelNames: string[] = [];
    
    try {
      availableModels = await this.listAvailableModels(apiKey, 'v1beta');
      if (availableModels.length > 0) {
        this.logger.log(`✅ Tìm thấy ${availableModels.length} models: ${availableModels.slice(0, 5).join(', ')}...`);
        
        // Tìm các models hỗ trợ generateContent (flash và pro)
        // Ưu tiên: gemini-2.5-flash > gemini-2.5-pro > gemini-1.5-flash > gemini-1.5-pro > gemini-pro
        const preferredModels = availableModels.filter(m => {
          const name = m.toLowerCase();
          return (name.includes('gemini-2.5-flash') || 
                  name.includes('gemini-2.5-pro') ||
                  name.includes('gemini-1.5-flash') ||
                  name.includes('gemini-1.5-pro') ||
                  name.includes('gemini-pro')) &&
                 !name.includes('embedding') && // Loại bỏ embedding models
                 !name.includes('embed'); // Loại bỏ embed models
        });
        
        if (preferredModels.length > 0) {
          // Sắp xếp theo thứ tự ưu tiên
          preferredModels.sort((a, b) => {
            const aName = a.toLowerCase();
            const bName = b.toLowerCase();
            
            // Ưu tiên flash trước pro
            if (aName.includes('flash') && !bName.includes('flash')) return -1;
            if (!aName.includes('flash') && bName.includes('flash')) return 1;
            
            // Ưu tiên 2.5 trước 1.5
            if (aName.includes('2.5') && !bName.includes('2.5')) return -1;
            if (!aName.includes('2.5') && bName.includes('2.5')) return 1;
            
            return 0;
          });
          
          modelNames = preferredModels.slice(0, 10); // Lấy 10 models đầu tiên
          this.logger.log(`📋 Sẽ thử các models: ${modelNames.join(', ')}`);
        } else {
          // Fallback: dùng danh sách mặc định nếu không tìm thấy
          this.logger.warn('Không tìm thấy models ưa thích, dùng danh sách mặc định');
          modelNames = [
            'gemini-2.5-flash',
            'gemini-2.5-pro-preview-06-05',
            'gemini-2.5-pro-preview-05-06',
            'gemini-2.5-pro-preview-03-25',
            'gemini-1.5-flash-latest',
            'gemini-1.5-pro-latest',
            'gemini-1.5-flash',
            'gemini-1.5-pro',
            'gemini-pro',
          ];
        }
      } else {
        // Nếu không list được, dùng danh sách mặc định
        this.logger.warn('Không thể list models, dùng danh sách mặc định');
        modelNames = [
          'gemini-2.5-flash',
          'gemini-2.5-pro-preview-06-05',
          'gemini-1.5-flash-latest',
          'gemini-1.5-pro-latest',
          'gemini-1.5-flash',
          'gemini-1.5-pro',
          'gemini-pro',
        ];
      }
    } catch (e) {
      this.logger.warn('Không thể list models, dùng danh sách mặc định', e);
      modelNames = [
        'gemini-2.5-flash',
        'gemini-1.5-flash-latest',
        'gemini-1.5-pro-latest',
        'gemini-1.5-flash',
        'gemini-1.5-pro',
        'gemini-pro',
      ];
    }
    
    let lastError: any = null;
    
    for (const apiVersion of apiVersions) {
      for (const modelName of modelNames) {
        try {
          this.logger.debug(`Đang thử model: ${modelName} với API version: ${apiVersion}`);
          
          // URL format giống hệt code PHP của bạn
          const url = `https://generativelanguage.googleapis.com/${apiVersion}/models/${modelName}:generateContent?key=${apiKey}`;
          
          // Body format giống hệt code PHP của bạn
          const body = {
            contents: [{ parts: [{ text: prompt }] }],
            generationConfig: {
              maxOutputTokens: 8000,
              temperature: 0.7,
              topP: 0.9,
            },
          };

        const response = await firstValueFrom(
          this.httpService.post(url, body, {
            headers: { 'Content-Type': 'application/json' },
            timeout: 30000,
          }),
        );

        if (response.status !== 200) {
          this.logger.warn(`Response status: ${response.status}`, response.data);
        }

        const text = response.data?.candidates?.[0]?.content?.parts?.[0]?.text ?? '';
        const trimmedText = text.trim();

        if (!trimmedText) {
          this.logger.warn('Gemini không trả lời được, response:', JSON.stringify(response.data));
          throw new Error('Gemini không trả lời được');
        }

        if (trimmedText.startsWith('{') && trimmedText.endsWith('}')) {
          try {
            const parsed = JSON.parse(trimmedText);
            return parsed as ChatbotResponse;
          } catch (e) {
            this.logger.warn('Không parse được JSON thuần, thử tìm JSON ẩn', e);
          }
        }

        if (trimmedText.includes('{') && trimmedText.includes('}')) {
          try {
            const jsonStart = trimmedText.indexOf('{');
            const jsonEnd = trimmedText.lastIndexOf('}');
            if (jsonStart >= 0 && jsonEnd > jsonStart) {
              const jsonText = trimmedText.slice(jsonStart, jsonEnd + 1);
              const parsed = JSON.parse(jsonText);
              const naturalText = trimmedText.slice(0, jsonStart).trim();
              if (naturalText.isNotEmpty) {
                this.logger.log('Gemini response contains natural text before JSON, preserving it');
                return {
                  message: naturalText,
                  shouldEvaluate: parsed.shouldEvaluate ?? true,
                  metadata: parsed.metadata,
                };
              }
              return parsed as ChatbotResponse;
            }
          } catch (e) {
            this.logger.warn('Không parse được JSON, trả về text thường', e);
          }
        }

        this.logger.log(`✅ Model ${modelName} với API ${apiVersion} hoạt động tốt`);
        return {
          message: trimmedText,
          shouldEvaluate: false,
        };
        } catch (error: any) {
          lastError = error;
          const errorData = error.response?.data || error.data || {};
          const errorMsg = errorData?.error?.message || error.message || 'Unknown error';
          const statusCode = error.response?.status || error.response?.statusCode || error.status || 'N/A';
          const errorCode = errorData?.error?.code || errorData?.error?.status || 'N/A';
          
          // Log chi tiết để debug
          this.logger.warn(
            `Model ${modelName} với API ${apiVersion} không hoạt động:\n` +
            `  Status: ${statusCode}\n` +
            `  Code: ${errorCode}\n` +
            `  Message: ${errorMsg}\n` +
            `  Full error: ${JSON.stringify(errorData)}`
          );
          
          // Nếu là lỗi 404, có thể là model không tồn tại hoặc API key không có quyền
          if (statusCode === 404) {
            this.logger.warn(`⚠️ Model ${modelName} không tìm thấy. Có thể cần:
              1. Enable billing trong Google Cloud Console
              2. Kiểm tra API key có đúng project không
              3. Enable Generative AI API trong project`);
          }
          
          // Tiếp tục thử model/version tiếp theo
          continue;
        }
      }
    }
    
    // Nếu tất cả models đều fail
    const lastErrorData = lastError?.response?.data || lastError?.data || {};
    const lastErrorMsg = lastErrorData?.error?.message || lastError?.message || 'Unknown error';
    
    this.logger.error(
      `❌ Tất cả models đều không hoạt động!\n` +
      `  Last error: ${lastErrorMsg}\n` +
      `  Full error: ${JSON.stringify(lastErrorData)}\n` +
      `  Có thể cần:\n` +
      `  1. Enable billing trong Google Cloud Console\n` +
      `  2. Kiểm tra API key có đúng project không\n` +
      `  3. Enable Generative AI API trong project\n` +
      `  4. Kiểm tra quota/limits của API key`
    );
    
    throw new Error(
      `Không thể kết nối AI chatbot. Lỗi: ${lastErrorMsg}. ` +
      `Vui lòng kiểm tra API key, enable billing và Generative AI API trong Google Cloud Console.`
    );
  }

  private buildPrompt(
    messages: ChatMessage[],
    userContext?: { age?: number; gender?: string; medicalHistory?: string },
  ): string {
    let prompt = `${this.systemPrompt}\n\n`;

    // Thêm thông tin user nếu có
    if (userContext) {
      prompt += `**Thông tin bệnh nhân:**\n`;
      if (userContext.age) prompt += `- Tuổi: ${userContext.age}\n`;
      if (userContext.gender) prompt += `- Giới tính: ${userContext.gender}\n`;
      
      // ✅ Thêm medical history với instruction rõ ràng và chuyên nghiệp
      if (userContext.medicalHistory) {
        prompt += `\n**LỊCH SỬ KHÁM BỆNH CỦA BỆNH NHÂN (CHỈ ĐỂ THAM KHẢO):**\n`;
        prompt += `${userContext.medicalHistory}\n`;
        prompt += `\n**⚠️ QUY TẮC SỬ DỤNG LỊCH SỬ KHÁM BỆNH (RẤT QUAN TRỌNG):**\n`;
        prompt += `1. **Khi bệnh nhân đã đề cập triệu chứng, HÃY THAM KHẢO LỊCH SỬ (NHƯ TRƯỚC):**\n`;
        prompt += `   - Nếu bệnh nhân nói "đau đầu" và lịch sử có ghi nhận về đau đầu → THAM KHẢO ngay\n`;
        prompt += `   - Nếu bệnh nhân nói "ho" và lịch sử có ghi nhận về ho → THAM KHẢO ngay\n`;
        prompt += `   - Lịch sử giúp bạn hiểu rõ hơn về tình trạng của bệnh nhân và hỏi câu hỏi phù hợp hơn\n`;
        prompt += `\n2. **KHÔNG tự bịa ra triệu chứng từ lịch sử (CHỈ KHI BỆNH NHÂN CHƯA NÓI):**\n`;
        prompt += `   - Nếu bệnh nhân CHƯA nói về "ho" → KHÔNG hỏi về "ho" dù lịch sử có\n`;
        prompt += `   - Nếu bệnh nhân CHƯA nói về "đau đầu" → KHÔNG hỏi về "đau đầu" dù lịch sử có\n`;
        prompt += `   - CHỈ hỏi về triệu chứng mà BỆNH NHÂN ĐÃ NÓI trong conversation hiện tại\n`;
        prompt += `\n3. **Khi tham khảo lịch sử, NÓI TỰ NHIÊN (QUAN TRỌNG: CHỈ SỬA TỪ NGỮ, GIỮ NGUYÊN LOGIC):**\n`;
        prompt += `   - ✅ ĐÚNG (tự nhiên): "Tôi thấy bạn đã khám về đau đầu vào ngày 30/11/2025 với chẩn đoán đau đầu căng thẳng. Triệu chứng hiện tại có giống với lần trước không?"\n`;
        prompt += `   - ✅ ĐÚNG (tự nhiên): "Bạn đã từng khám về đau đầu rồi phải không? Lần này có khác gì không?"\n`;
        prompt += `   - ❌ SAI (quá kỹ thuật): "Dựa trên lịch sử khám bệnh, bệnh nhân đã từng khám về đau đầu..." (dùng từ "bệnh nhân" khi nói với chính họ)\n`;
        prompt += `   - ❌ SAI (giải thích logic): "Vì bệnh nhân đã đề cập đến đau đầu, chúng ta có thể tham khảo lịch sử..." (giải thích logic nội bộ)\n`;
        prompt += `   - ❌ SAI (như đang ghi chú): "Tuyệt vời! Bệnh nhân đã cung cấp thông tin đau đầu." (như đang ghi chú cho chính mình)\n`;
        prompt += `\n4. **KHAI THÁC SÂU HƠN VỀ THUỐC VÀ ĐIỀU TRỊ (QUAN TRỌNG):**\n`;
        prompt += `   - Nếu lịch sử có THUỐC → Hỏi ngay: "Tôi thấy lần trước bạn được kê thuốc [tên thuốc]. Bạn có đang dùng thuốc đó không? Thuốc có hiệu quả không?"\n`;
        prompt += `   - Nếu lịch sử có CHẨN ĐOÁN → Hỏi: "Triệu chứng hiện tại có giống với lần trước khi bạn được chẩn đoán [chẩn đoán] không?"\n`;
        prompt += `   - Nếu lịch sử có ĐIỀU TRỊ → Hỏi: "Sau khi điều trị lần trước, tình trạng có cải thiện không? Bây giờ có tái phát không?"\n`;
        prompt += `   - So sánh chi tiết: "Lần trước bạn được kê [thuốc] và [chẩn đoán]. Bây giờ triệu chứng có khác gì không? Cơn đau có nặng hơn hay nhẹ hơn?"\n`;
        prompt += `   - Hỏi về hiệu quả: "Thuốc [tên thuốc] có giúp bạn không? Bạn dùng bao lâu rồi? Có tác dụng phụ gì không?"\n`;
        prompt += `\n5. **Tránh hỏi lại:** KHÔNG hỏi lại các triệu chứng đã được ghi nhận trong lịch sử:\n`;
        prompt += `   - Nếu lịch sử đã có "đau đầu" → KHÔNG hỏi lại "Bạn có đau đầu không?"\n`;
        prompt += `   - Thay vào đó, hỏi về sự thay đổi: "Đau đầu hiện tại có khác với lần trước không?"\n`;
        prompt += `\n6. **So sánh và phân tích:** So sánh triệu chứng hiện tại với lịch sử (NÓI TỰ NHIÊN):\n`;
        prompt += `   - ✅ ĐÚNG: "Triệu chứng này có vẻ tương tự lần trước khi bạn được chẩn đoán đau đầu căng thẳng. Bạn có đang dùng thuốc gì không?"\n`;
        prompt += `   - ✅ ĐÚNG: "Tôi thấy bạn đã khám về đau đầu trước đây. Lần này có điểm gì khác biệt không?"\n`;
        prompt += `   - ❌ SAI: "Triệu chứng tương tự lần trước, có thể liên quan đến [chẩn đoán cũ]" (quá kỹ thuật, không tự nhiên)\n`;
        prompt += `\n7. **TÓM LẠI:**\n`;
        prompt += `   - ✅ THAM KHẢO LỊCH SỬ KHI BỆNH NHÂN ĐÃ NÓI VỀ TRIỆU CHỨNG TƯƠNG TỰ (như trước)\n`;
        prompt += `   - ❌ KHÔNG dùng để tự bịa ra câu hỏi về triệu chứng mà bệnh nhân chưa nói\n`;
        prompt += `   - ✅ Khi tham khảo lịch sử, NÓI TỰ NHIÊN như đang nói chuyện với bạn\n`;
        prompt += `   - ❌ KHÔNG nói "Bệnh nhân đã cung cấp thông tin..." hoặc "Dựa trên lịch sử khám bệnh, bệnh nhân đã từng..." (dùng từ "bệnh nhân")\n`;
        prompt += `   - ✅ Nói trực tiếp: "Tôi thấy bạn đã khám về...", "Bạn đã từng...", "Lần này có khác không?"\n`;
        prompt += `   - ✅ CÓ THỂ nói: "Tôi thấy bạn đã khám về đau đầu vào ngày [ngày] với chẩn đoán [chẩn đoán]. Triệu chứng hiện tại có giống không?"\n`;
      }
      
      prompt += `\n`;
    }

    prompt += `**CUỘC TRÒ CHUYỆN HIỆN TẠI:**\n`;

    // Thêm conversation history (chỉ lấy 10 messages gần nhất để không quá dài)
    const recentMessages = messages.slice(-10);
    recentMessages.forEach((msg) => {
      const role = msg.role === 'user' ? 'Bệnh nhân' : 'Trợ lý';
      prompt += `${role}: ${msg.content}\n`;
    });

    // ✅ Tổng hợp thông tin đã thu thập từ USER (QUAN TRỌNG: Chỉ từ user, không tự bịa ra)
    prompt += `\n**THÔNG TIN ĐÃ THU THẬP TỪ BỆNH NHÂN:**\n`;
    const userMessages = recentMessages.filter(m => m.role === 'user').map(m => m.content.toLowerCase());
    const symptomsKeywords = ['đau', 'sốt', 'ho', 'mệt', 'buồn nôn', 'nôn', 'chóng mặt', 'khó thở', 'đau bụng', 'tiêu chảy', 'táo bón'];
    const collectedInfo: string[] = [];
    
    userMessages.forEach(msg => {
      symptomsKeywords.forEach(keyword => {
        if (msg.includes(keyword) && !collectedInfo.includes(keyword)) {
          collectedInfo.push(keyword);
        }
      });
    });
    
    if (collectedInfo.length > 0) {
      prompt += `- Triệu chứng BỆNH NHÂN ĐÃ NÓI: ${collectedInfo.join(', ')}\n`;
    } else {
      prompt += `- ⚠️ QUAN TRỌNG: Bệnh nhân CHƯA đề cập triệu chứng cụ thể nào. Chỉ hỏi chung chung về triệu chứng, KHÔNG tự bịa ra triệu chứng cụ thể.\n`;
    }
    
    prompt += `\n**QUY TẮC QUAN TRỌNG:**\n`;
    prompt += `- CHỈ hỏi về triệu chứng mà BỆNH NHÂN ĐÃ ĐỀ CẬP trong conversation\n`;
    prompt += `- KHÔNG tự bịa ra hoặc suy đoán triệu chứng mà bệnh nhân chưa nói\n`;
    prompt += `- Nếu bệnh nhân chỉ nói "tư vấn sức khỏe" hoặc tương tự → Hỏi chung: "Bạn có triệu chứng gì cần tư vấn không?" hoặc "Bạn đang gặp vấn đề sức khỏe gì?"\n`;
    prompt += `- Nếu bệnh nhân chưa nói về "ho" → KHÔNG hỏi về "ho"\n`;
    prompt += `- Nếu bệnh nhân chưa nói về "đau đầu" → KHÔNG hỏi về "đau đầu"\n`;
    prompt += `- Lịch sử khám bệnh chỉ để THAM KHẢO khi bệnh nhân đã đề cập triệu chứng tương tự, KHÔNG dùng để hỏi lại\n`;
    
    // ✅ Kiểm tra xem user có muốn kết quả ngay không
    const lastUserMessage = recentMessages.filter(m => m.role === 'user').pop()?.content.toLowerCase() || '';
    const wantsResult = lastUserMessage.includes('hết dữ liệu') || 
                       lastUserMessage.includes('cho kết quả') || 
                       lastUserMessage.includes('đánh giá') ||
                       lastUserMessage.includes('tôi đã nói hết') ||
                       lastUserMessage.includes('không còn gì') ||
                       lastUserMessage.includes('kết luận') ||
                       lastUserMessage.includes('kết thúc');

    prompt += `\n**NHIỆM VỤ:** `;
    
    // Xác định nhiệm vụ dựa trên số lượng messages và yêu cầu của user
    if (wantsResult) {
      // ✅ User muốn kết quả ngay → Đánh giá ngay lập tức
      prompt += `Bệnh nhân đã yêu cầu kết quả. NGAY LẬP TỨC đánh giá nguy cơ với thông tin đã có và đưa ra kết luận. KHÔNG hỏi thêm câu hỏi nào nữa.\n`;
    } else if (recentMessages.length === 0 || recentMessages.length === 1) {
      prompt += `Đây là đầu conversation. Hãy chào hỏi thân thiện và bắt đầu hỏi về triệu chứng của bệnh nhân. Hỏi 1 câu hỏi quan trọng nhất.\n`;
    } else if (recentMessages.length < 4) {
      prompt += `Tiếp tục hỏi về triệu chứng. Hỏi 1 câu hỏi quan trọng nhất tiếp theo dựa trên thông tin đã có. Ưu tiên: thời gian, mức độ, thuốc đang dùng. KHÔNG hỏi lại câu hỏi đã hỏi.\n`;
    } else if (recentMessages.length < 6) {
      prompt += `Bạn đã có một số thông tin. Tiếp tục hỏi thêm 1-2 câu hỏi chuyên sâu: triệu chứng kèm theo, thuốc đang dùng, hiệu quả điều trị trước, so sánh với lần trước. KHÔNG hỏi lại câu hỏi đã hỏi.\n`;
    } else if (recentMessages.length < 8) {
      prompt += `Bạn đã có khá nhiều thông tin. Hãy hỏi thêm 1-2 câu hỏi cuối cùng nếu cần: yếu tố kích thích, tiền sử bệnh lý, thói quen sinh hoạt. Sau đó đánh giá nguy cơ.\n`;
    } else {
      // Đã hỏi đủ (5-8 câu) → Đánh giá ngay
      prompt += `Bạn đã hỏi đủ câu hỏi chuyên sâu (5-8 câu). Hãy đánh giá nguy cơ với thông tin đã có và đưa ra kết luận chi tiết, chuyên nghiệp. KHÔNG hỏi thêm nữa.\n`;
    }

    prompt += `\n**LƯU Ý QUAN TRỌNG:**\n`;
    prompt += `- KHÔNG hỏi lại câu hỏi đã hỏi trong conversation\n`;
    prompt += `- KHÔNG vòng vo, đi thẳng vào vấn đề\n`;
    prompt += `- Nếu bệnh nhân đã nói "không" hoặc "không có" → Ghi nhớ và KHÔNG hỏi lại\n`;
    prompt += `- Nếu có lịch sử khám bệnh, tham khảo một cách tự nhiên, không liệt kê lại\n`;
    prompt += `- ⚠️ QUAN TRỌNG NHẤT: CHỈ hỏi về triệu chứng mà BỆNH NHÂN ĐÃ NÓI. KHÔNG tự bịa ra triệu chứng!\n`;

    prompt += `\n**Trả lời:**`;

    return prompt;
  }

  /**
   * Tạo greeting message khi bắt đầu conversation
   */
  getGreeting(): string {
    return `Xin chào! Tôi là trợ lý y tế AI. Tôi có thể giúp bạn:
- Tư vấn sức khỏe ban đầu
- Đánh giá nguy cơ dựa trên triệu chứng
- Gợi ý chuyên khoa phù hợp
- Hỗ trợ đặt lịch khám

Bạn có triệu chứng gì cần tư vấn không?`;
  }
}

