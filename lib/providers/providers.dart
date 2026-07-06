import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../models/session.dart';
import '../models/connected_device.dart';
import '../models/audio_mode.dart';
import '../models/audio_zone.dart';
import '../models/chat_message.dart';
import '../models/now_playing.dart';
import '../services/audio/audio_transport_service.dart';
import '../services/session/session_manager.dart';
import '../services/network/websocket_server.dart';
import '../services/network/http_handshake_server.dart';
import '../services/network/clock_sync_service.dart';
import '../services/network/mdns_advertiser.dart';
import '../services/logging/sb_logger.dart';
import '../services/join/qr_service.dart';

// ─── QR Service Provider ──────────────────────────────────────────────────────
final qrServiceProvider = Provider<QrService>((ref) => QrService());

// ─── Session State ─────────────────────────────────────────────────────────────
class SessionState {
  final Session? session;
  final bool isStreaming;
  final String transportLabel;
  final String? statusMessage;
  final String? error;

  const SessionState({
    this.session,
    this.isStreaming = false,
    this.transportLabel = 'Session offline',
    this.statusMessage,
    this.error,
  });

  SessionState copyWith({
    Session? session,
    bool? isStreaming,
    String? transportLabel,
    String? statusMessage,
    String? error,
  }) =>
      SessionState(
        session: session ?? this.session,
        isStreaming: isStreaming ?? this.isStreaming,
        transportLabel: transportLabel ?? this.transportLabel,
        statusMessage: statusMessage ?? this.statusMessage,
        error: error ?? this.error,
      );
}

class SessionNotifier extends StateNotifier<SessionState> {
  final SessionManager _sessionManager;
  final WebSocketServer _wsServer;
  final HttpHandshakeServer _httpServer;
  final AudioTransportService _audioTransport;
  final MdnsAdvertiser _mdnsAdvertiser;
  final Ref _ref;

  SessionNotifier(
    this._sessionManager,
    this._wsServer,
    this._httpServer,
    this._audioTransport,
    this._mdnsAdvertiser,
    this._ref,
  ) : super(const SessionState()) {
    _httpServer.onJoinRequest =
        (deviceId, displayName, ip, joinMethod, clientTimeUs) {
      _wsServer.registerPendingDevice(deviceId, ip);
    };
    // Wire device join/leave callbacks to devices provider
    _sessionManager.onDeviceJoined = (device) {
      _ref.read(devicesProvider.notifier).upsertDevice(device);
    };
    _sessionManager.onDeviceUpdated = (device) {
      _ref.read(devicesProvider.notifier).upsertDevice(device);
    };
    _sessionManager.onDeviceLeft = (deviceId, reason) {
      _ref.read(devicesProvider.notifier).removeDevice(deviceId);
    };
    _sessionManager.onSessionEnded = () {
      state = const SessionState();
    };
    // Keep the provider wired for any explicit latency callbacks from the socket layer.
    _wsServer.onLatencyReport = (deviceId, latencyMs) {
      _ref.read(devicesProvider.notifier).updateLatency(deviceId, latencyMs);
    };
    // Chat relay: incoming messages from listeners → chat provider.
    _wsServer.onChatMessage = (msg) {
      _ref.read(chatProvider.notifier).addMessage(msg);
    };
    // Adaptive bitrate: react to packet loss reports.
    _wsServer.onLossReport = (deviceId, lossRatio) {
      _ref.read(adaptiveBitrateProvider.notifier).reportLoss(lossRatio);
    };
  }

  Future<void> startSession(
      {String? ip, AudioMode mode = AudioMode.music}) async {
    try {
      final resolvedIp = ip ?? await _getLocalIp();
      final session =
          await _sessionManager.createSession(ip: resolvedIp, mode: mode);

      // Start servers
      await _wsServer.start();
      await _httpServer.start();
      final transportStartup = await _audioTransport.start(session);
      if (!transportStartup.isStreaming) {
        await _audioTransport.stop();
        await _wsServer.stop();
        await _httpServer.stop();
        _sessionManager.endSession();
        throw Exception(transportStartup.message ?? transportStartup.label);
      }

      state = SessionState(
        session: session,
        isStreaming: transportStartup.isStreaming,
        transportLabel: transportStartup.label,
      );

      // Start mDNS advertising so listeners can auto-discover.
      await _mdnsAdvertiser.start(session);
      SBLogger.instance.info('Session', 'Session started: ${session.id}');
    } catch (e) {
      SBLogger.instance.error('Session', 'Start failed', error: e);
      state = SessionState(error: e.toString());
    }
  }

  Future<void> endSession() async {
    // Clean up services — each step is independently guarded.
    try { await _mdnsAdvertiser.stop(); } catch (_) {}
    try {
      await _wsServer.broadcastSessionEnd(reason: 'host_ended')
          .timeout(const Duration(seconds: 2), onTimeout: () {});
    } catch (_) {}
    try { await _audioTransport.stop(); } catch (_) {}
    try {
      await _wsServer.stop()
          .timeout(const Duration(seconds: 2), onTimeout: () {});
    } catch (_) {}
    try { await _httpServer.stop(); } catch (_) {}
    _sessionManager.endSession();

    // Clear UI state after all services are stopped.
    _ref.read(devicesProvider.notifier).clearAll();
    _ref.read(waveformProvider.notifier).reset();
    _ref.read(chatProvider.notifier).clear();
    state = const SessionState();
    SBLogger.instance.info('Session', 'Session ended');
  }

  void changeMode(AudioMode mode) {
    _sessionManager.setMode(mode);
    _wsServer.broadcastModeChange(mode);
    if (state.session != null) {
      state = state.copyWith(session: state.session!.copyWith(mode: mode));
    }
  }

  void resyncAll() {
    _wsServer.broadcastResync();
  }

  void setDeviceVolume(String deviceId, double volume) {
    final normalized = volume.clamp(0.0, 2.0);
    _sessionManager.setVolume(deviceId, normalized);
    _wsServer.sendSetVolume(deviceId, normalized);
  }

  void kickDevice(String deviceId) {
    _wsServer.kickDevice(deviceId);
  }

  /// Send a chat message from the host.
  void sendChat(String text) {
    final msg = ChatMessage(
      id: const Uuid().v4(),
      senderId: 'host',
      senderName: state.session?.hostName ?? 'Host',
      text: text,
      timestamp: DateTime.now(),
      isFromHost: true,
    );
    _wsServer.broadcastChat(msg);
    _ref.read(chatProvider.notifier).addMessage(msg);
  }

  /// Broadcast Now Playing metadata.
  void updateNowPlaying(NowPlaying np) {
    _wsServer.broadcastNowPlaying(np);
  }

  /// Broadcast a sync pulse for multi-listener sync.
  void sendSyncPulse() {
    _wsServer.broadcastSyncPulse();
  }

  Future<String> _getLocalIp() async {
    try {
      final interfaces =
          await NetworkInterface.list(type: InternetAddressType.IPv4);
      for (final interface in interfaces) {
        for (final addr in interface.addresses) {
          if (!addr.isLoopback && addr.address.startsWith('192.168')) {
            return addr.address;
          }
        }
      }
      // fallback: any non-loopback IPv4
      for (final interface in interfaces) {
        for (final addr in interface.addresses) {
          if (!addr.isLoopback) return addr.address;
        }
      }
    } catch (_) {}
    return '127.0.0.1';
  }
}

// ─── Devices State ────────────────────────────────────────────────────────────
class DevicesNotifier extends StateNotifier<List<ConnectedDevice>> {
  DevicesNotifier() : super([]);

  void upsertDevice(ConnectedDevice device) {
    final snapshot = device.copyWith();
    final index = state.indexWhere((d) => d.id == device.id);
    if (index == -1) {
      state = [...state, snapshot];
      return;
    }

    final next = [...state];
    next[index] = snapshot;
    state = next;
  }

  void removeDevice(String deviceId) {
    state = state.where((d) => d.id != deviceId).toList();
  }

  void updateLatency(String deviceId, int latencyMs) {
    state = [
      for (final d in state)
        if (d.id == deviceId)
          d.copyWith(
            latencyMs: latencyMs,
            latencyHistory: [...d.latencyHistory, latencyMs]
              ..removeRange(
                0,
                ([...d.latencyHistory, latencyMs].length - 20).clamp(0, 9999),
              ),
          )
        else
          d,
    ];
  }

  void updateVolume(String deviceId, double volume) {
    state = [
      for (final d in state)
        if (d.id == deviceId)
          d.copyWith(volume: volume.clamp(0.0, 2.0))
        else
          d,
    ];
  }

  void clearAll() => state = [];
}

// ─── Waveform State ───────────────────────────────────────────────────────────
class WaveformNotifier extends StateNotifier<List<double>> {
  WaveformNotifier() : super(List.filled(32, 0.08));

  void setLevels(List<double> levels) {
    state = List.unmodifiable(levels);
  }

  void reset() {
    state = List.filled(32, 0.08);
  }
}

// ─── Provider Declarations ────────────────────────────────────────────────────
final _clockSyncProvider =
    Provider<ClockSyncService>((ref) => ClockSyncService());

final _sessionManagerProvider =
    Provider<SessionManager>((ref) => SessionManager());

final _audioTransportProvider = Provider<AudioTransportService>((ref) {
  return AudioTransportService(
    sessionManager: ref.read(_sessionManagerProvider),
    onWaveform: ref.read(waveformProvider.notifier).setLevels,
  );
});

final _wsServerProvider = Provider<WebSocketServer>((ref) {
  final sm = ref.read(_sessionManagerProvider);
  return WebSocketServer(sessionManager: sm);
});

final _httpServerProvider = Provider<HttpHandshakeServer>((ref) {
  final sm = ref.read(_sessionManagerProvider);
  final cs = ref.read(_clockSyncProvider);
  return HttpHandshakeServer(sessionManager: sm, clockSync: cs);
});

final _mdnsAdvertiserProvider = Provider<MdnsAdvertiser>(
  (ref) => MdnsAdvertiser(),
);

final devicesProvider =
    StateNotifierProvider<DevicesNotifier, List<ConnectedDevice>>(
  (ref) => DevicesNotifier(),
);

final sessionProvider =
    StateNotifierProvider<SessionNotifier, SessionState>((ref) {
  return SessionNotifier(
    ref.read(_sessionManagerProvider),
    ref.read(_wsServerProvider),
    ref.read(_httpServerProvider),
    ref.read(_audioTransportProvider),
    ref.read(_mdnsAdvertiserProvider),
    ref,
  );
});

final waveformProvider = StateNotifierProvider<WaveformNotifier, List<double>>(
  (ref) => WaveformNotifier(),
);

final audioModeProvider = StateProvider<AudioMode>((ref) => AudioMode.music);

// ─── Chat State ───────────────────────────────────────────────────────────────
class ChatNotifier extends StateNotifier<List<ChatMessage>> {
  ChatNotifier() : super([]);

  void addMessage(ChatMessage msg) {
    state = [...state, msg];
    if (state.length > 200) state = state.sublist(state.length - 200);
  }

  void clear() => state = [];
}

final chatProvider =
    StateNotifierProvider<ChatNotifier, List<ChatMessage>>(
  (ref) => ChatNotifier(),
);

// ─── Adaptive Bitrate ─────────────────────────────────────────────────────────
class AdaptiveBitrateState {
  final int currentBitrateKbps;
  final double avgLossRatio;

  const AdaptiveBitrateState({
    this.currentBitrateKbps = 64,
    this.avgLossRatio = 0.0,
  });
}

class AdaptiveBitrateNotifier extends StateNotifier<AdaptiveBitrateState> {
  AdaptiveBitrateNotifier() : super(const AdaptiveBitrateState());

  void reportLoss(double lossRatio) {
    // EMA smoothing.
    final smoothed = state.avgLossRatio * 0.7 + lossRatio * 0.3;
    int newBitrate = state.currentBitrateKbps;

    if (smoothed > 0.02) {
      // High loss → decrease bitrate.
      newBitrate = (state.currentBitrateKbps * 0.75).round().clamp(16, 128);
    } else if (smoothed < 0.005) {
      // Low loss → increase bitrate.
      newBitrate = (state.currentBitrateKbps * 1.15).round().clamp(16, 128);
    }

    state = AdaptiveBitrateState(
      currentBitrateKbps: newBitrate,
      avgLossRatio: smoothed,
    );
  }
}

final adaptiveBitrateProvider =
    StateNotifierProvider<AdaptiveBitrateNotifier, AdaptiveBitrateState>(
  (ref) => AdaptiveBitrateNotifier(),
);

// ─── Zone State ───────────────────────────────────────────────────────────────
class ZoneNotifier extends StateNotifier<List<AudioZone>> {
  ZoneNotifier() : super([]);

  void addZone(AudioZone zone) {
    state = [...state, zone];
  }

  void removeZone(String zoneId) {
    state = state.where((z) => z.id != zoneId).toList();
  }

  void updateZone(AudioZone zone) {
    state = [
      for (final z in state)
        if (z.id == zone.id) zone else z,
    ];
  }

  void assignDevice(String zoneId, String deviceId) {
    state = [
      for (final z in state)
        if (z.id == zoneId)
          z.copyWith(deviceIds: [...z.deviceIds, deviceId])
        else
          z,
    ];
  }

  void unassignDevice(String zoneId, String deviceId) {
    state = [
      for (final z in state)
        if (z.id == zoneId)
          z.copyWith(deviceIds: z.deviceIds.where((d) => d != deviceId).toList())
        else
          z,
    ];
  }

  void clearAll() => state = [];
}

final zoneProvider =
    StateNotifierProvider<ZoneNotifier, List<AudioZone>>(
  (ref) => ZoneNotifier(),
);

// ─── Now Playing State ────────────────────────────────────────────────────────
final nowPlayingProvider = StateProvider<NowPlaying>(
  (ref) => const NowPlaying(),
);
