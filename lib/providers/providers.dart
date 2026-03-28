import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/session.dart';
import '../models/connected_device.dart';
import '../models/audio_mode.dart';
import '../models/join_method.dart';
import '../services/session/session_manager.dart';
import '../services/network/websocket_server.dart';
import '../services/network/http_handshake_server.dart';
import '../services/network/clock_sync_service.dart';
import '../services/join/qr_service.dart';

// ─── QR Service Provider ──────────────────────────────────────────────────────
final qrServiceProvider = Provider<QrService>((ref) => QrService());

// ─── Session State ─────────────────────────────────────────────────────────────
class SessionState {
  final Session? session;
  final bool isStreaming;
  final String? error;

  const SessionState({this.session, this.isStreaming = false, this.error});

  SessionState copyWith({Session? session, bool? isStreaming, String? error}) =>
      SessionState(
        session: session ?? this.session,
        isStreaming: isStreaming ?? this.isStreaming,
        error: error ?? this.error,
      );
}

class SessionNotifier extends StateNotifier<SessionState> {
  final SessionManager _sessionManager;
  final WebSocketServer _wsServer;
  final HttpHandshakeServer _httpServer;
  final ClockSyncService _clockSync;
  final Ref _ref;

  SessionNotifier(this._sessionManager, this._wsServer, this._httpServer, this._clockSync, this._ref)
      : super(const SessionState()) {
    // Wire device join/leave callbacks to devices provider
    _sessionManager.onDeviceJoined = (device) {
      _ref.read(devicesProvider.notifier).addDevice(device);
    };
    _sessionManager.onDeviceLeft = (deviceId, reason) {
      _ref.read(devicesProvider.notifier).removeDevice(deviceId);
    };
    _sessionManager.onSessionEnded = () {
      state = const SessionState();
    };
    // Wire latency updates
    _wsServer.onLatencyReport = (deviceId, latencyMs) {
      _ref.read(devicesProvider.notifier).updateLatency(deviceId, latencyMs);
    };
  }

  Future<void> startSession({String? ip, AudioMode mode = AudioMode.music}) async {
    try {
      final resolvedIp = ip ?? await _getLocalIp();
      final session = await _sessionManager.createSession(ip: resolvedIp, mode: mode);

      // Start servers
      await _wsServer.start();
      await _httpServer.start();

      state = SessionState(session: session, isStreaming: true);
    } catch (e) {
      state = SessionState(error: e.toString());
    }
  }

  Future<void> endSession() async {
    await _wsServer.broadcastSessionEnd(reason: 'host_ended');
    await _wsServer.stop();
    await _httpServer.stop();
    _sessionManager.endSession();
    _ref.read(devicesProvider.notifier).clearAll();
    state = const SessionState();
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

  Future<String> _getLocalIp() async {
    try {
      final interfaces = await NetworkInterface.list(type: InternetAddressType.IPv4);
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

  void addDevice(ConnectedDevice device) {
    state = [...state, device];
  }

  void removeDevice(String deviceId) {
    state = state.where((d) => d.id != deviceId).toList();
  }

  void updateLatency(String deviceId, int latencyMs) {
    state = [
      for (final d in state)
        if (d.id == deviceId)
          d..addLatency(latencyMs)
        else
          d,
    ];
    // Trigger rebuild
    state = List.from(state);
  }

  void updateVolume(String deviceId, double volume) {
    final idx = state.indexWhere((d) => d.id == deviceId);
    if (idx != -1) {
      state[idx].volume = volume;
      state = List.from(state);
    }
  }

  void clearAll() => state = [];
}

// ─── Waveform State ───────────────────────────────────────────────────────────
class WaveformNotifier extends StateNotifier<List<double>> {
  Timer? _timer;

  WaveformNotifier() : super(List.filled(32, 0.1)) {
    _startSimulation();
  }

  void _startSimulation() {
    final rng = Random();
    _timer = Timer.periodic(const Duration(milliseconds: 50), (_) {
      state = List.generate(32, (_) => 0.1 + rng.nextDouble() * 0.9);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}

// ─── Provider Declarations ────────────────────────────────────────────────────
final _clockSyncProvider = Provider<ClockSyncService>((ref) => ClockSyncService());

final _sessionManagerProvider = Provider<SessionManager>((ref) => SessionManager());

final _wsServerProvider = Provider<WebSocketServer>((ref) {
  final sm = ref.read(_sessionManagerProvider);
  return WebSocketServer(sessionManager: sm);
});

final _httpServerProvider = Provider<HttpHandshakeServer>((ref) {
  final sm = ref.read(_sessionManagerProvider);
  final cs = ref.read(_clockSyncProvider);
  return HttpHandshakeServer(sessionManager: sm, clockSync: cs);
});

final devicesProvider = StateNotifierProvider<DevicesNotifier, List<ConnectedDevice>>(
  (ref) => DevicesNotifier(),
);

final sessionProvider = StateNotifierProvider<SessionNotifier, SessionState>((ref) {
  return SessionNotifier(
    ref.read(_sessionManagerProvider),
    ref.read(_wsServerProvider),
    ref.read(_httpServerProvider),
    ref.read(_clockSyncProvider),
    ref,
  );
});

final waveformProvider = StateNotifierProvider<WaveformNotifier, List<double>>(
  (ref) => WaveformNotifier(),
);

final audioModeProvider = StateProvider<AudioMode>((ref) => AudioMode.music);
