// src/realtime/realtime.gateway.ts
import {
  WebSocketGateway, WebSocketServer, SubscribeMessage, MessageBody, ConnectedSocket,
} from '@nestjs/websockets';
import { Server, Socket } from 'socket.io';

@WebSocketGateway({
  namespace: '/realtime',
  cors: { origin: '*', methods: ['GET', 'POST'] },
})
export class RealtimeGateway {
  @WebSocketServer() server: Server;

  @SubscribeMessage('join')
  handleJoin(@MessageBody() data: any, @ConnectedSocket() client: Socket) {
    const rooms: string[] = Array.isArray(data?.rooms) ? data.rooms : [];
    rooms.forEach((r) => client.join(r));
  }

  @SubscribeMessage('leave')
  handleLeave(@MessageBody() data: any, @ConnectedSocket() client: Socket) {
    const rooms: string[] = Array.isArray(data?.rooms) ? data.rooms : [];
    rooms.forEach((r) => client.leave(r));
  }

  emitToDoctor(doctorId: number, event: string, payload: any) {
    this.server.to(`doctor:${doctorId}`).emit(event, payload);
  }

  // ✅ NEW: phát tới bệnh nhân (room user:<id>)
  emitToUser(userId: number, event: string, payload: any) {
    this.server.to(`user:${userId}`).emit(event, payload);
  }

  // ✅ NEW: phát tới phòng hẹn (room appointment:<id>)
  emitToAppt(apptId: number, event: string, payload: any) {
    this.server.to(`appointment:${apptId}`).emit(event, payload);
  }

}
