import 'dart:io';
import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:uuid/uuid.dart';
import '../../models/session.dart';
import '../../models/connected_device.dart';
import '../../models/audio_mode.dart';
import '../../models/join_method.dart';
import '../../core/constants.dart';

/// Central session state manager for the host.
/// Maintains the device registry, session lifecycle, and authentication.
class SessionManager {
  Session? _session;
  final Map<String, ConnectedDevice> _devices = {};
  String? _passwordHash;

  // Callbacks wired up by providers
  void Function(ConnectedDevice device)? onDeviceJoined;
  void Function(ConnectedDevice device)? onDeviceUpdated;
  void Function(String deviceId, String reason)? onDeviceLeft;
  void Function()? onSessionEnded;

  Session? get currentSession => _session;
  List<ConnectedDevice> get devices => _devices.values.toList();
  int get deviceCount => _devices.length;
  bool get hasSession => _session != null;

  /// Creates a new session with the host's actual OS hostname.
  Future<Session> createSession({
    required String ip,
    AudioMode mode = AudioMode.music,
    String? password,
  }) async {
    final hostName = _getHostName();
    final id = const Uuid().v4();

    if (password != null && password.isNotEmpty) {
      _passwordHash = sha256.convert(utf8.encode(password)).toString();
    } else {
      _passwordHash = null;
    }

    _session = Session(
      id: id,
      hostName: hostName,
      ip: ip,
      audioPort: SBConstants.audioPort,
      controlPort: SBConstants.controlPort,
      httpPort: SBConstants.httpPort,
      mode: mode,
      hasPassword: password != null && password.isNotEmpty,
      startedAt: DateTime.now(),
    );

    _devices.clear();
    return _session!;
  }

  /// Gets the actual OS hostname of the device.
  String _getHostName() {
    try {
      return Platform.localHostname;
    } catch (_) {
      return 'SoundBridge Host';
    }
  }

  /// Validates a device join request. Returns null if OK, error string otherwise.
  String? validateJoin({
    required String deviceId,
    String? passwordHash,
    int maxDevices = 10,
  }) {
    if (_session == null) {
      return 'no_session';
    }
    final existingDevice = _devices.containsKey(deviceId);
    if (!existingDevice && _devices.length >= maxDevices) {
      return 'session_full';
    }
    if (_passwordHash != null && passwordHash != _passwordHash) {
      return 'wrong_password';
    }
    return null;
  }

  /// Registers a device that has completed the join handshake.
  ConnectedDevice registerDevice({
    required String deviceId,
    required String displayName,
    required String ip,
    required JoinMethod joinMethod,
  }) {
    final existed = _devices.containsKey(deviceId);
    final device = ConnectedDevice(
      id: deviceId,
      displayName: displayName,
      ip: ip,
      joinMethod: joinMethod,
      joinedAt: DateTime.now(),
    );
    _devices[deviceId] = device;
    if (existed) {
      onDeviceUpdated?.call(device);
    } else {
      onDeviceJoined?.call(device);
    }
    return device;
  }

  /// Removes a device (kick or voluntary leave).
  void removeDevice(String deviceId, {String reason = 'voluntary'}) {
    if (_devices.containsKey(deviceId)) {
      _devices.remove(deviceId);
      onDeviceLeft?.call(deviceId, reason);
    }
  }

  /// Updates latency for a device.
  void updateLatency(String deviceId, int latencyMs) {
    final device = _devices[deviceId];
    if (device == null) {
      return;
    }
    device.addLatency(latencyMs);
    onDeviceUpdated?.call(device);
  }

  /// Updates volume for a device.
  void setVolume(String deviceId, double volume) {
    final device = _devices[deviceId];
    if (device == null) {
      return;
    }
    device.volume = volume.clamp(0.0, 2.0);
    onDeviceUpdated?.call(device);
  }

  /// Switches the audio mode.
  void setMode(AudioMode mode) {
    if (_session != null) {
      _session = _session!.copyWith(mode: mode);
    }
  }

  /// Ends the session and clears all state.
  void endSession() {
    _devices.clear();
    _session = null;
    _passwordHash = null;
    onSessionEnded?.call();
  }

  bool verifyPassword(String hash) =>
      _passwordHash == null || _passwordHash == hash;
}
