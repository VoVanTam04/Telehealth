import {
  Injectable,
  NestInterceptor,
  ExecutionContext,
  CallHandler,
} from '@nestjs/common';
import { Observable } from 'rxjs';
import { tap } from 'rxjs/operators';
import { AuditLogService } from './audit-log.service';
import { Request } from 'express';

/**
 * Decorator để đánh dấu endpoint cần audit log
 * Usage: @AuditLog('VIEW_PATIENT_RECORD', 'medical_record')
 */
export function AuditLog(action: string, resourceType: string) {
  return function (target: any, propertyKey: string, descriptor: PropertyDescriptor) {
    Reflect.defineMetadata('audit_action', action, descriptor.value);
    Reflect.defineMetadata('audit_resource_type', resourceType, descriptor.value);
    return descriptor;
  };
}

@Injectable()
export class AuditLogInterceptor implements NestInterceptor {
  constructor(private readonly auditLogService: AuditLogService) {}

  intercept(context: ExecutionContext, next: CallHandler): Observable<any> {
    const request = context.switchToHttp().getRequest<Request>();
    const handler = context.getHandler();
    
    const action = Reflect.getMetadata('audit_action', handler);
    const resourceType = Reflect.getMetadata('audit_resource_type', handler);

    // Chỉ log nếu có decorator @AuditLog
    if (!action || !resourceType) {
      return next.handle();
    }

    const userId = (request as any).user?.id || null;
    const resourceId = this.extractResourceId(request);
    const ipAddress = request.ip || request.headers['x-forwarded-for'] || request.socket.remoteAddress;
    const userAgent = request.headers['user-agent'];

    // Log bất đồng bộ (không chặn request)
    this.auditLogService.log(
      action,
      resourceType,
      resourceId,
      userId,
      ipAddress as string,
      userAgent,
      {
        method: request.method,
        path: request.path,
        query: request.query,
      },
    ).catch(err => {
      console.error('Failed to log audit:', err);
    });

    return next.handle();
  }

  private extractResourceId(request: Request): number | null {
    // Lấy ID từ params hoặc body
    const id = request.params?.id || request.params?.appointmentId || request.params?.patientId || request.params?.recordId;
    return id ? Number(id) : null;
  }
}

