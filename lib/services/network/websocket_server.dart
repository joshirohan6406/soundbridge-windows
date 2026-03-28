import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:shelf/shelf_io.dart' as io;
import 'package:shelf_web_socket/shelf_web_socket.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import '../../core/constants.dart';
import '../../models/audio_mode.dart';
import '../../models/join_method.dart';
import '../session/session_manager.dart';

/// WebSocket control server on port 5556.
/// Handles bidirectional control messages: JOIN_CONFIRM, LATENCY_REPORT, PING/PONG.
/// Broadcasts: DEVICE_JOINED, DEVICE_LEFT, MODE_CHANGE, RESYNC, SESSION_END.
class WebSocketServer {
  HttpServer? _server;
  final SessionManager sessionManager;
  final Map<String, WebSocketChannel> _clients = {}; // deviceId → channel
  final Map<String, String> _pendingDevices = {}; // IP → deviceId (from HTTP handshake)

  // Callback when LATENCY_REPORT received
  void Function(String deviceId, int latencyMs)? onLatencyReport;

  WebSocketServer({required this.sessionManager});

  Future<void> start() async {
    final handler = webSocketHandler((WebSocketChannel channel, String? protocol) {
      _handleConnection(channel);
    });
    _server = await io.serve(handler, InternetAddress.anyIPv4, SBConstants.controlPort);
  }

  void _handleConnection(WebSocketChannel channel) {
    String? deviceId;

    channel.stream.listen(
      (message) async {
        try {
          final data = jsonDecode(message as String) as Map<String, dynamic>;
          final type = data['type'] as String? ?? '';

          switch (type) {
            case SBConstants.msgJoinConfirm:
              deviceId = data['deviceId'] as String? ?? '';
              final displayName = data['displayName'] as String? ?? 'Listener';
              final joinMethod = data['joinMethod'] as String? ?? 'qr';

              // Register the WebSocket client
              _clients[deviceId!] = channel;

              // Register device in session (triggers onDeviceJoined callback)
              final ip = data['ip'] as String? ?? '';
              final method = _parseJoinMethod(joinMethod);
              final device = sessionManager.registerDevice(
                deviceId: deviceId!,
                displayName: displayName,
                ip: ip,
                joinMethod: method,
              );

              // Send JOIN_ACK to the new client
              _sendTo(deviceId!, {
                'type': SBConstants.msgJoinAck,
                'mode': sessionManager.currentSession?.mode.name ?? 'music',
                'bufferMs': sessionManager.currentSession?.mode.bufferMs ?? 120,
                'hostName': sessionManager.currentSession?.hostName ?? 'SoundBridge Host',
                'clockOffsetUs': 0,
              });

              // Broadcast DEVICE_JOINED to all OTHER clients
              _broadcastExcept(deviceId!, {
                'type': SBConstants.msgDeviceJoined,
                'device': device.toJson(),
              });
              break;

            case SBConstants.msgLatencyReport:
              final did = data['deviceId'] as String? ?? deviceId ?? '';
              final latency = (data['latencyMs'] as num?)?.toInt() ?? 0;
              sessionManager.updateLatency(did, latency);
              onLatencyReport?.call(did, latency);
              break;

            case SBConstants.msgPing:
              _sendTo(deviceId ?? '', {
                'type': SBConstants.msgPong,
                'timestamp': DateTime.now().microsecondsSinceEpoch,
              });
              break;

            case SBConstants.msgDeviceLeft:
              final did = data['deviceId'] as String? ?? deviceId ?? '';
              _removeClient(did, reason: 'voluntary');
              break;
          }
        } catch (_) {}
      },
      onDone: () {
        if (deviceId != null) {
          _removeClient(deviceId!, reason: 'timeout');
        }
      },
      onError: (_) {
        if (deviceId != null) {
          _removeClient(deviceId!, reason: 'error');
        }
      },
    );
  }

  void _removeClient(String deviceId, {required String reason}) {
    _clients.remove(deviceId);
    sessionManager.removeDevice(deviceId, reason: reason);
    // Broadcast DEVICE_LEFT to remaining clients
    _broadcastAll({
      'type': SBConstants.msgDeviceLeft,
      'deviceId': deviceId,
      'reason': reason,
    });
  }

  // ─── Broadcast methods called by providers/UI ─────────────────────────────

  /// Broadcast mode change to all connected clients.
  void broadcastModeChange(AudioMode mode) {
    _broadcastAll({
      'type': SBConstants.msgModeChange,
      'mode': mode.name,
      'bufferMs': mode.bufferMs,
    });
  }

  /// Broadcast resync to all clients.
  void broadcastResync() {
    final epoch = DateTime.now().microsecondsSinceEpoch;
    _broadcastAll({
      'type': SBConstants.msgResync,
      'newEpochUs': epoch,
    });
  }

  /// Send SESSION_END to all clients then close.
  Future<void> broadcastSessionEnd({String reason = 'host_ended'}) async {
    _broadcastAll({
      'type': SBConstants.msgSessionEnd,
      'reason': reason,
    });
    // Give clients a moment to receive the message
    await Future.delayed(const Duration(milliseconds: 300));
    await _closeAllClients();
  }

  /// Set volume for a specific device.
  void sendSetVolume(String deviceId, double volume) {
    _sendTo(deviceId, {
      'type': SBConstants.msgSetVolume,
      'deviceId': deviceId,
      'volume': volume,
    });
  }

  /// Kick a specific device.
  void kickDevice(String deviceId) {
    _sendTo(deviceId, {
      'type': SBConstants.msgSessionEnd,
      'reason': 'kicked',
    });
    _removeClient(deviceId, reason: 'kicked');
  }

  // ─── Helpers ─────────────────────────────────────────────────────────────

  void _sendTo(String deviceId, Map<String, dynamic> data) {
    final channel = _clients[deviceId];
    if (channel != null) {
      try {
        channel.sink.add(jsonEncode(data));
      } catch (_) {}
    }
  }

  void _broadcastAll(Map<String, dynamic> data) {
    final encoded = jsonEncode(data);
    for (final channel in _clients.values) {
      try {
        channel.sink.add(encoded);
      } catch (_) {}
    }
  }

  void _broadcastExcept(String excludeId, Map<String, dynamic> data) {
    final encoded = jsonEncode(data);
    for (final entry in _clients.entries) {
      if (entry.key != excludeId) {
        try {
          entry.value.sink.add(encoded);
        } catch (_) {}
      }
    }
  }

  Future<void> _closeAllClients() async {
    for (final channel in _clients.values) {
      try {
        await channel.sink.close();
      } catch (_) {}
    }
    _clients.clear();
  }

  Future<void> stop() async {
    await _closeAllClients();
    await _server?.close(force: true);
    _server = null;
  }

  JoinMethod _parseJoinMethod(String s) {
    switch (s) {
      case 'nfc': return JoinMethod.nfc;
      case 'deeplink': return JoinMethod.deeplink;
      default: return JoinMethod.qr;
    }
  }
}
