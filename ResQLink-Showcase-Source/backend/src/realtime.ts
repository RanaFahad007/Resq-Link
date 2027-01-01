import type { Server as HttpServer } from "node:http";
import { Server } from "socket.io";
import { config } from "./config.js";
import { sessionUser } from "./auth.js";

let io: Server | null = null;

/**
 * Clients join rooms chosen by the server from their session. They receive
 * "changed" hints and re-read the record through the API, so the access rules
 * live in one place.
 */
export function startRealtime(server: HttpServer) {
  io = new Server(server, { cors: { origin: config.webOrigins } });
  io.use(async (socket, next) => {
    try {
      const session = await sessionUser(String(socket.handshake.auth?.token ?? ""));
      if (!session) return next(new Error("unauthorized"));
      socket.data.user = session.user;
      next();
    } catch {
      next(new Error("unavailable"));
    }
  });
  io.on("connection", (socket) => {
    const { user } = socket.data;
    socket.join(`user:${user.id}`);
    if (user.role === "admin") socket.join("admin");
    if (user.role === "bank" && user.bankId) socket.join(`bank:${user.bankId}`);
    if (user.role === "hospital" && user.hospitalId) socket.join(`hospital:${user.hospitalId}`);
  });
  return io;
}

type Audience = { users?: (string | undefined)[]; bankId?: string; hospitalId?: string };

function rooms(to: Audience) {
  return [
    "admin",
    ...(to.users ?? []).filter(Boolean).map((id) => `user:${id}`),
    ...(to.bankId ? [`bank:${to.bankId}`] : []),
    ...(to.hospitalId ? [`hospital:${to.hospitalId}`] : []),
  ];
}

export function emitChanged(entity: string, id: string, to: Audience) {
  io?.to(rooms(to)).emit("changed", { entity, id });
}

export function emitFix(tripId: string, payload: unknown, to: Audience) {
  io?.to(rooms(to)).emit("trip:fix", { tripId, ...(payload as object) });
}

export function emitNotification(userId: string, payload: unknown) {
  io?.to(`user:${userId}`).emit("notification", payload);
}

/** Drops live connections when an account is suspended or signs out everywhere. */
export function disconnectUser(userId: string) {
  io?.in(`user:${userId}`).disconnectSockets(true);
}
