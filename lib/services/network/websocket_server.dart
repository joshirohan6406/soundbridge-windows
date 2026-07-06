import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:shelf/shelf_io.dart' as io;
import 'package:shelf_web_socket/shelf_web_socket.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../../core/constants.dart';
import '../../models/audio_mode.dart';
import '../../models/audio_zone.dart';
import '../../models/chat_message.dart';
import '../../models/join_method.dart';
import '../../models/now_playing.dart';
import '../logging/sb_logger.dart';
import '../session/session_manager.dart';

class WebSocketServer {
  HttpServer? _server;
  final SessionManager sessionManager;
  final Map<String, WebSocketChannel> _clients = {};
  final Map<String, String> _pendingDevices = {};

  void Function(String deviceId, int latencyMs)? onLatencyReport;
  void Function(String deviceId, double lossRatio)? onLossReport;
  void Function(ChatMessage message)? onChatMessage;
  void Function(String deviceId, List<double> eqGains)? onEqUpdate;

  final List<ChatMessage> _chatHistory = [];
  List<ChatMessage> get chatHistory => List.unmodifiable(_chatHistory);

  WebSocketServer({required this.sessionManager});

  Future<void> start() async {
    if (_server != null) {
      return;
    }
    final handler = webSocketHandler(
      (WebSocketChannel channel, String? protocol) {
        _handleConnection(channel);
      },
    );
    _server = await io.serve(
      handler,
      InternetAddress.anyIPv4,
      SBConstants.controlPort,
    );
  }

  void registerPendingDevice(String deviceId, String ip) {
    if (deviceId.isEmpty || ip.isEmpty) {
      return;
    }
    _pendingDevices[deviceId] = _normalizeIp(ip);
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
              if (deviceId == null || deviceId!.isEmpty) {
                break;
              }
              final displayName = data['displayName'] as String? ?? 'Listener';
              final joinMethod = data['joinMethod'] as String? ?? 'qr';
              final pendingIp = _pendingDevices.remove(deviceId);

              final existingChannel = _clients[deviceId!];
              if (existingChannel != null && existingChannel != channel) {
                unawaited(existingChannel.sink.close());
              }
              _clients[deviceId!] = channel;

              final providedIp = data['ip'] as String? ?? '';
              final resolvedIp = _normalizeIp(
                providedIp.isNotEmpty ? providedIp : (pendingIp ?? ''),
              );
              final method = _parseJoinMethod(joinMethod);
              final device = sessionManager.registerDevice(
                deviceId: deviceId!,
                displayName: displayName,
                ip: resolvedIp,
                joinMethod: method,
              );

              _sendTo(deviceId!, {
                'type': SBConstants.msgJoinAck,
                'mode': sessionManager.currentSession?.mode.name ?? 'music',
                'bufferMs': sessionManager.currentSession?.mode.bufferMs ?? 120,
                'hostName': sessionManager.currentSession?.hostName ??
                    'SoundBridge Host',
                'clockOffsetUs': 0,
                'sampleRate': SBConstants.sampleRate,
                'channels': SBConstants.stereoChannels,
                'codec': SBConstants.codecOpus,
              });

              _broadcastExcept(deviceId!, {
                'type': SBConstants.msgDeviceJoined,
                'device': device.toJson(),
              });
              break;

            case SBConstants.msgLatencyReport:
              final did = data['deviceId'] as String? ?? deviceId ?? '';
              final latency = (data['latencyMs'] as num?)?.toInt() ?? 0;
              final lossRatio = (data['lossRatio'] as num?)?.toDouble() ?? 0.0;
              sessionManager.updateLatency(did, latency);
              onLatencyReport?.call(did, latency);
              onLossReport?.call(did, lossRatio);
              break;

            case SBConstants.msgChat:
              final msg = ChatMessage.fromJson(data);
              _chatHistory.add(msg);
              if (_chatHistory.length > 200) _chatHistory.removeAt(0);
              onChatMessage?.call(msg);
              // Relay to all other listeners.
              _broadcastExcept(deviceId ?? '', {
                'type': SBConstants.msgChat,
                ...msg.toJson(),
              });
              break;

            case SBConstants.msgEqUpdate:
              final did = data['deviceId'] as String? ?? deviceId ?? '';
              final gains = (data['gains'] as List<dynamic>?)
                      ?.map((e) => (e as num).toDouble())
                      .toList() ??
                  [];
              onEqUpdate?.call(did, gains);
              break;

            case SBConstants.msgPing:
              _sendRaw(channel, {
                'type': SBConstants.msgPong,
                'timestamp': DateTime.now().microsecondsSinceEpoch,
              });
              break;

            case SBConstants.msgDeviceLeft:
              final did = data['deviceId'] as String? ?? deviceId ?? '';
              _removeClient(did, reason: 'voluntary');
              break;
          }
        } catch (e) {
          SBLogger.instance.warn('WsServer', 'Message handling error', error: e);
        }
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
    _broadcastAll({
      'type': SBConstants.msgDeviceLeft,
      'deviceId': deviceId,
      'reason': reason,
    });
  }

  void broadcastModeChange(AudioMode mode) {
    _broadcastAll({
      'type': SBConstants.msgModeChange,
      'mode': mode.name,
      'bufferMs': mode.bufferMs,
    });
  }

  void broadcastResync() {
    final epoch = DateTime.now().microsecondsSinceEpoch;
    _broadcastAll({
      'type': SBConstants.msgResync,
      'newEpochUs': epoch,
    });
  }

  Future<void> broadcastSessionEnd({String reason = 'host_ended'}) async {
    _broadcastAll({
      'type': SBConstants.msgSessionEnd,
      'reason': reason,
    });
    // Short delay to let the message flush before closing connections.
    await Future.delayed(const Duration(milliseconds: 100));
    await _closeAllClients();
  }

  void sendSetVolume(String deviceId, double volume) {
    _sendTo(deviceId, {
      'type': SBConstants.msgSetVolume,
      'deviceId': deviceId,
      'volume': volume,
    });
  }

  /// Broadcast a chat message from the host to all listeners.
  void broadcastChat(ChatMessage message) {
    _chatHistory.add(message);
    if (_chatHistory.length > 200) _chatHistory.removeAt(0);
    _broadcastAll({
      'type': SBConstants.msgChat,
      ...message.toJson(),
    });
  }

  /// Broadcast Now Playing metadata to all listeners.
  void broadcastNowPlaying(NowPlaying nowPlaying) {
    _broadcastAll({
      'type': SBConstants.msgNowPlaying,
      ...nowPlaying.toJson(),
    });
  }

  /// Broadcast a zone update to all listeners.
  void broadcastZoneUpdate(AudioZone zone) {
    _broadcastAll({
      'type': SBConstants.msgZoneUpdate,
      ...zone.toJson(),
    });
  }

  /// Broadcast a zone assignment to a specific listener.
  void sendZoneAssignment(String deviceId, String zoneId) {
    _sendTo(deviceId, {
      'type': SBConstants.msgZoneAssign,
      'zoneId': zoneId,
    });
  }

  /// Broadcast a bitrate change to all listeners.
  void broadcastBitrateChange(int bitrateKbps) {
    _broadcastAll({
      'type': SBConstants.msgBitrateChange,
      'bitrateKbps': bitrateKbps,
    });
  }

  /// Broadcast a sync pulse for multi-listener synchronization.
  void broadcastSyncPulse() {
    final now = DateTime.now().microsecondsSinceEpoch;
    _broadcastAll({
      'type': SBConstants.msgSyncPulse,
      'hostTimestampUs': now,
    });
  }

  void kickDevice(String deviceId) {
    _sendTo(deviceId, {
      'type': SBConstants.msgSessionEnd,
      'reason': 'kicked',
    });
    final channel = _clients[deviceId];
    if (channel != null) {
      unawaited(channel.sink.close());
    }
    _removeClient(deviceId, reason: 'kicked');
  }

  void _sendTo(String deviceId, Map<String, dynamic> data) {
    final channel = _clients[deviceId];
    if (channel != null) {
      _sendRaw(channel, data);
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
    // Close all connections in parallel with a timeout — a stuck client
    // must not block the entire shutdown.
    final closeFutures = _clients.values.map((channel) async {
      try {
        await channel.sink.close().timeout(
              const Duration(seconds: 1),
              onTimeout: () {},
            );
      } catch (_) {}
    });
    await Future.wait(closeFutures);
    _clients.clear();
    _pendingDevices.clear();
  }

  Future<void> stop() async {
    if (_server == null) {
      return;
    }
    await _closeAllClients();
    await _server?.close(force: true);
    _server = null;
  }

  void _sendRaw(WebSocketChannel channel, Map<String, dynamic> data) {
    try {
      channel.sink.add(jsonEncode(data));
    } catch (_) {}
  }

  JoinMethod _parseJoinMethod(String value) {
    switch (value) {
      case 'nfc':
        return JoinMethod.nfc;
      case 'deeplink':
        return JoinMethod.deeplink;
      default:
        return JoinMethod.qr;
    }
  }

  String _normalizeIp(String ip) {
    if (ip.startsWith('::ffff:')) {
      return ip.substring(7);
    }
    return ip;
  }
}
