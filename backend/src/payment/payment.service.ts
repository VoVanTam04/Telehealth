import { Injectable, Logger, BadRequestException, NotFoundException } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { InjectRepository } from '@nestjs/typeorm';
import { Repository } from 'typeorm';
import * as crypto from 'crypto';
import { HttpService } from '@nestjs/axios';
import { firstValueFrom } from 'rxjs';
import { PayOSWebhookDto } from './dto/payos-webhook.dto';
import { Appointment } from '../appointment/appointment.entity';
import { AppointmentsService } from '../appointment/appointments.service';

@Injectable()
export class PaymentService {
  private readonly logger = new Logger(PaymentService.name);
  private readonly checksumKey: string;
  private readonly clientId: string;
  private readonly apiKey: string;
  private readonly payOSApiUrl: string;

  constructor(
    private readonly configService: ConfigService,
    @InjectRepository(Appointment)
    private readonly appointmentRepo: Repository<Appointment>,
    private readonly appointmentsService: AppointmentsService,
    private readonly httpService: HttpService,
  ) {
    // Lấy thông tin payOS từ environment variables
    this.checksumKey = this.configService.get<string>('PAYOS_CHECKSUM_KEY') || '';
    this.clientId = this.configService.get<string>('PAYOS_CLIENT_ID') || '';
    this.apiKey = this.configService.get<string>('PAYOS_API_KEY') || '';
    
    // PayOS API URL
    this.payOSApiUrl = this.configService.get<string>('PAYOS_API_URL') || 'https://api-merchant.payos.vn/v2';
    
    if (!this.checksumKey) {
      this.logger.warn('PAYOS_CHECKSUM_KEY is not set. Webhook signature verification will fail.');
    } else {
      this.logger.log(`PAYOS_CHECKSUM_KEY loaded (length: ${this.checksumKey.length})`);
    }
  }

  /**
   * Verify signature từ payOS webhook
   * Logic: Sort keys -> Format key=value -> Join & -> HMAC SHA256
   * QUAN TRỌNG: Phải bao gồm cả giá trị null (convert thành chuỗi "null")
   */
  /**
   * Verify signature từ payOS webhook
   * Thử nghiệm nhiều strategy để đảm bảo tương thích với cách PayOS hash
   */
  verifySignature(data: any, signature: string): boolean {
    if (!this.checksumKey || !data || !signature) {
      this.logger.warn('Data or signature is missing');
      return false;
    }

    try {
      const sortedKeys = Object.keys(data).sort();
      
      // --- Strategy 1: Bao gồm cả null (Convert null -> "null") ---
      // Đây là cách hiện tại bạn đang dùng (đã fail)
      const dataString1 = sortedKeys.map(key => {
        const value = data[key];
        return `${key}=${value}`; 
      }).join('&');

      // --- Strategy 2: Bỏ qua null và undefined (Cách thường gặp) ---
      // PayOS có thể loại bỏ hoàn toàn các key có giá trị null khỏi chuỗi hash
      const dataString2 = sortedKeys.map(key => {
        const value = data[key];
        if (value === null || value === undefined) {
            return null; // Skip
        }
        return `${key}=${value}`;
      }).filter(item => item !== null).join('&');

      // --- Strategy 3: Convert null -> "" (Chuỗi rỗng) ---
      // Ít gặp hơn nhưng có thể xảy ra
      const dataString3 = sortedKeys.map(key => {
        const value = data[key];
        const valStr = (value === null || value === undefined) ? '' : value;
        return `${key}=${valStr}`;
      }).join('&');

      // Tính toán Hash cho cả 3 trường hợp
      const hmac1 = crypto.createHmac('sha256', this.checksumKey).update(dataString1).digest('hex');
      const hmac2 = crypto.createHmac('sha256', this.checksumKey).update(dataString2).digest('hex');
      const hmac3 = crypto.createHmac('sha256', this.checksumKey).update(dataString3).digest('hex');

      // So sánh (Case-insensitive)
      const sigLower = signature.toLowerCase();
      
      if (hmac1 === sigLower) {
        // this.logger.log('✅ Signature verified (Method: Include Null)');
        return true;
      }
      if (hmac2 === sigLower) {
        // this.logger.log('✅ Signature verified (Method: Skip Null)');
        return true;
      }
      if (hmac3 === sigLower) {
         // this.logger.log('✅ Signature verified (Method: Empty String Null)');
         return true;
      }

      // Nếu vẫn fail, log chi tiết để debug
      this.logger.error(`❌ Signature mismatch! Received: ${sigLower}`);
      this.logger.debug(`Method 1 (Include Null): ${hmac1}`);
      this.logger.debug(`Method 2 (Skip Null):    ${hmac2}`);
      this.logger.debug(`Method 3 (Empty Null):    ${hmac3}`);
      this.logger.debug(`String 1 used: ${dataString1}`);
      this.logger.debug(`String 2 used: ${dataString2}`);
      
      return false;

    } catch (error: any) {
      this.logger.error(`Error verifying signature: ${error.message}`, error.stack);
      return false;
    }
  }

  /**
   * Xử lý webhook từ payOS
   * Tìm appointment theo orderCode và cập nhật trạng thái thanh toán
   */
  async handleWebhook(webhookDto: any): Promise<void> {
    this.logger.log(`Received webhook: ${JSON.stringify(webhookDto, null, 2)}`);

    // Kiểm tra payload có đầy đủ không
    if (!webhookDto || !webhookDto.data || !webhookDto.signature) {
      throw new BadRequestException('Invalid webhook payload structure');
    }

    const { data, signature } = webhookDto;
    this.logger.log(`Webhook code: ${webhookDto.code}, orderCode: ${data?.orderCode}`);

    // 1. Verify signature
    const isValid = this.verifySignature(data, signature);
    
    if (!isValid) {
      this.logger.error('Invalid webhook signature');
      // Đã bật lại việc throw error để bảo mật
      throw new BadRequestException('Invalid webhook signature');
    }

    // 2. Kiểm tra code: 00 = thành công
    if (webhookDto.code !== '00') {
      this.logger.warn(`Payment failed or cancelled: code=${webhookDto.code}, desc=${webhookDto.desc}`);
      return; // Không cập nhật nếu thanh toán thất bại
    }

    const orderCode = data.orderCode;
    if (!orderCode) {
      throw new BadRequestException('Missing orderCode in webhook data');
    }

    // 3. Tìm appointment
    let appointment = await this.appointmentRepo.findOne({
      where: { paymentRef: orderCode.toString() },
    });
    
    // Fallback: Thử extract appointmentId từ orderCode nếu không tìm thấy qua paymentRef
    if (!appointment) {
      const orderCodeStr = orderCode.toString();
      // Logic: OrderCode thường là appointmentId + timestamp
      // Thử các độ dài appointmentId khác nhau
      for (let len = 1; len <= Math.min(10, orderCodeStr.length - 8); len++) {
        const possibleAppointmentId = parseInt(orderCodeStr.substring(0, len), 10);
        if (possibleAppointmentId > 0) {
          appointment = await this.appointmentRepo.findOne({
            where: { id: possibleAppointmentId },
          });
          if (appointment) {
            this.logger.log(`Found appointment ${appointment.id} by extracting from orderCode ${orderCode}`);
            break;
          }
        }
      }
    }

    if (!appointment) {
      this.logger.warn(`Appointment not found for orderCode: ${orderCode}`);
      throw new NotFoundException(`Appointment not found for orderCode: ${orderCode}`);
    }

    // 4. Kiểm tra xem đã thanh toán chưa (tránh cập nhật nhiều lần)
    if (appointment.paymentStatus === 'PAID') {
      this.logger.log(`Appointment ${appointment.id} already paid. Skipping update.`);
      return;
    }

    // 5. Cập nhật trạng thái thanh toán
    await this.appointmentsService.updatePayment(appointment.id, {
      paymentStatus: 'PAID',
      paymentRef: orderCode.toString(),
    });

    this.logger.log(`Successfully updated payment for appointment ${appointment.id}, orderCode: ${orderCode}`);
  }

  /**
   * Tạo payment link với payOS cho appointment
   */
  async createPaymentLink(appointmentId: number): Promise<{ checkoutUrl: string; orderCode: number; qrCode?: string }> {
    if (!this.clientId || !this.apiKey) {
      throw new BadRequestException('PayOS credentials not configured');
    }

    const appointment = await this.appointmentRepo.findOne({ where: { id: appointmentId } });
    if (!appointment) {
      throw new NotFoundException('Appointment not found');
    }

    if (!appointment.amount || appointment.amount <= 0) {
      throw new BadRequestException('Appointment amount must be greater than 0');
    }

    // Tạo orderCode unique: appointmentId + 8 số cuối của timestamp
    const timestamp = Date.now();
    const orderCode = parseInt(`${appointmentId}${timestamp.toString().slice(-8)}`, 10);
    
    const amount = appointment.amount;
    const description = `Thanh toán lịch hẹn #${appointmentId}`;
    
    const baseUrl = this.configService.get<string>('APP_BASE_URL') || 'http://localhost:3000';
    const returnUrl = `${baseUrl}/payment/success?appointmentId=${appointmentId}`;
    const cancelUrl = `${baseUrl}/payment/cancel?appointmentId=${appointmentId}`;

    const requestBody = {
      orderCode,
      amount,
      description,
      returnUrl,
      cancelUrl,
    };

    // Tạo signature cho request
    const signature = this.createRequestSignature(requestBody);
    
    try {
      this.logger.log(`Calling PayOS API to create link for Order: ${orderCode}`);
      
      const response = await firstValueFrom(
        this.httpService.post(
          `${this.payOSApiUrl}/payment-requests`,
          {
            ...requestBody,
            signature,
          },
          {
            headers: {
              'x-client-id': this.clientId,
              'x-api-key': this.apiKey,
              'Content-Type': 'application/json',
            },
            timeout: 30000,
          },
        ),
      );

      // Kiểm tra response
      const responseData = response.data.data || response.data;
      
      // Xử lý lỗi từ PayOS (nếu có)
      if (response.data.code && response.data.code !== '00') {
        // Xử lý Retry nếu trùng orderCode (Code 231)
        if (response.data.code === '231') {
            return this.retryCreatePaymentLink(appointmentId, amount, description, returnUrl, cancelUrl);
        }
        throw new Error(`PayOS API error: ${response.data.desc} (code: ${response.data.code})`);
      }

      let checkoutUrl = responseData.checkoutUrl || responseData.checkout_url;
      let qrCode = responseData.qrCode || responseData.qr_code;

      if (!checkoutUrl) {
        throw new Error('PayOS API did not return checkoutUrl');
      }
      
      // Lưu orderCode vào paymentRef
      appointment.paymentRef = orderCode.toString();
      await this.appointmentRepo.save(appointment);

      this.logger.log(`Created payment link successfully: ${checkoutUrl}`);
      
      return { checkoutUrl, orderCode, qrCode: qrCode || checkoutUrl };

    } catch (error: any) {
      this.logger.error(`Error creating payment link: ${error.message}`);
      if (error.response) {
        this.logger.error(`PayOS API error payload: ${JSON.stringify(error.response.data)}`);
      }
      throw new BadRequestException(`Failed to create payment link: ${error.message}`);
    }
  }

  /**
   * Helper để retry tạo payment link khi bị trùng orderCode
   */
  private async retryCreatePaymentLink(
      appointmentId: number, 
      amount: number, 
      description: string, 
      returnUrl: string, 
      cancelUrl: string
  ): Promise<{ checkoutUrl: string; orderCode: number; qrCode?: string }> {
      this.logger.warn('OrderCode exists, retrying with new timestamp...');
      await new Promise(resolve => setTimeout(resolve, 50)); // Delay nhẹ
      
      const newTimestamp = Date.now();
      const newOrderCode = parseInt(`${appointmentId}${newTimestamp.toString().slice(-8)}`, 10);
      
      const requestBody = {
          orderCode: newOrderCode,
          amount,
          description,
          returnUrl,
          cancelUrl,
      };
      const signature = this.createRequestSignature(requestBody);

      // Gọi lại API (Simplified version for brevity, you could refactor to a common call method)
      const response = await firstValueFrom(
        this.httpService.post(
          `${this.payOSApiUrl}/payment-requests`,
          { ...requestBody, signature },
          {
            headers: {
              'x-client-id': this.clientId,
              'x-api-key': this.apiKey,
              'Content-Type': 'application/json',
            },
          },
        ),
      );

      const responseData = response.data.data || response.data;
      if (response.data.code && response.data.code !== '00') {
          throw new Error(`Retry failed: ${response.data.desc}`);
      }

      const appointment = await this.appointmentRepo.findOne({ where: { id: appointmentId } });
      if (appointment) {
          appointment.paymentRef = newOrderCode.toString();
          await this.appointmentRepo.save(appointment);
      }

      return { 
          checkoutUrl: responseData.checkoutUrl || responseData.checkout_url, 
          orderCode: newOrderCode,
          qrCode: responseData.qrCode || responseData.qr_code
      };
  }

  /**
   * Tạo signature cho request đến payOS API
   * Logic giống hệt verifySignature:
   * Sort key -> format key=value -> join bằng & -> HMAC SHA256
   */
  private createRequestSignature(data: any): string {
    if (!this.checksumKey) {
      throw new Error('Checksum key is not configured');
    }

    const sortedKeys = Object.keys(data).sort();
    
    const dataArray = sortedKeys.map(key => {
        const value = data[key];
        return `${key}=${value}`;
    });

    const dataString = dataArray.join('&');
    
    const hmac = crypto.createHmac('sha256', this.checksumKey);
    hmac.update(dataString);
    return hmac.digest('hex');
  }
}