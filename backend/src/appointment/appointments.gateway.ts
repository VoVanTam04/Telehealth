import {
  WebSocketGateway,
  WebSocketServer,
  SubscribeMessage,
  MessageBody,
  ConnectedSocket,
  OnGatewayConnection,
  OnGatewayDisconnect,
} from '@nestjs/websockets';
import { Server, Socket } from 'socket.io';

@WebSocketGateway({
  cors: { origin: '*', credentials: false }, // Khi lên prod nhớ siết origin
  namespace: '/realtime',                    // => ws(s)://host/realtime
})
export class AppointmentsGateway
  implements OnGatewayConnection, OnGatewayDisconnect
{
  @WebSocketServer() server: Server;

  handleConnection(client: Socket) {
    // Bạn có thể verify JWT ở đây bằng client.handshake.auth.token
    // console.log('[WS] connected:', client.id);
  }

  handleDisconnect(client: Socket) {
    // console.log('[WS] disconnected:', client.id);
  }

  /** Client emit: socket.emit('join', { rooms: ['appointment:1','user:3','doctor:4'] }) */
  @SubscribeMessage('join')
  handleJoin(
    @MessageBody() data: { rooms: string[] },
    @ConnectedSocket() client: Socket,
  ) {
    const rooms = Array.isArray(data?.rooms) ? data.rooms : [];
    rooms.forEach((r) => client.join(r));
    return { ok: true, joined: rooms };
  }

  @SubscribeMessage('leave')
  handleLeave(
    @MessageBody() data: { rooms: string[] },
    @ConnectedSocket() client: Socket,
  ) {
    const rooms = Array.isArray(data?.rooms) ? data.rooms : [];
    rooms.forEach((r) => client.leave(r));
    return { ok: true, left: rooms };
  }

  /** Emit khi payment thay đổi */
  emitPaymentUpdated(payload: {
    id: number | string;
    patientId: number | string | null;  // 👈 cho phép null
  doctorId: number | string | null;   // 👈 cho phép null
    paymentStatus: 'UNPAID' | 'PAID';
    paymentRef?: string | null;
    status?: string | null;
    amount?: number | null;
  }) {
    const rooms = [
      `appointment:${payload.id}`,
      `user:${payload.patientId}`,
      `doctor:${payload.doctorId}`,
    ];
    rooms.forEach((room) => {
      this.server.to(room).emit('appointment.payment_updated', payload);
    });
  }
}
