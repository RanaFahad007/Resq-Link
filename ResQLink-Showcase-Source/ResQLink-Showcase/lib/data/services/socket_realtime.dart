import 'dart:async';
import 'package:socket_io_client/socket_io_client.dart' as io;
import '../../domain/entities/entities.dart';
import '../../domain/repositories/repositories.dart';

class SocketRealtime implements Realtime {
  SocketRealtime(String apiUrl) : _origin = apiUrl.replaceFirst(RegExp(r'/api/?$'), '');

  final String _origin;
  final _events = StreamController<LiveEvent>.broadcast();
  io.Socket? _socket;

  @override
  Stream<LiveEvent> get events => _events.stream;
  @override
  bool get connected => _socket?.connected ?? false;

  @override
  void connect(String token) {
    disconnect();
    final socket = io.io(
      _origin,
      io.OptionBuilder()
          .setTransports(['websocket'])
          .setAuth({'token': token})
          .enableForceNew()
          .disableAutoConnect()
          .build(),
    );
    void send(String name, [Object? data]) =>
        _events.add(LiveEvent(name, data is Map ? Json.from(data) : {}));
    // Hints sent while offline are lost, so screens reload after a reconnection.
    socket.onConnect((_) => send('connected'));
    socket.onDisconnect((reason) => send('disconnected', {'byServer': reason == 'io server disconnect'}));
    for (final name in ['changed', 'trip:fix', 'notification']) {
      socket.on(name, (data) => send(name, data as Object?));
    }
    _socket = socket..connect();
  }

  @override
  void disconnect() {
    _socket?.dispose();
    _socket = null;
  }
}
