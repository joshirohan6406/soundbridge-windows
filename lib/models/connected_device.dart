import 'join_method.dart';

enum DeviceStatus { connected, reconnecting, disconnected }

class ConnectedDevice {
  final String id;
  final String displayName;
  final String ip;
  final JoinMethod joinMethod;
  int latencyMs;
  double volume; // 0.0 to 1.0
  int delayOffsetMs; // -500 to +500
  DeviceStatus status;
  final DateTime joinedAt;
  List<int> latencyHistory; // last 20 readings

  ConnectedDevice({
    required this.id,
    required this.displayName,
    required this.ip,
    required this.joinMethod,
    this.latencyMs = 0,
    this.volume = 1.0,
    this.delayOffsetMs = 0,
    this.status = DeviceStatus.connected,
    required this.joinedAt,
    List<int>? latencyHistory,
  }) : latencyHistory = latencyHistory ?? [];

  void addLatency(int ms) {
    latencyHistory.add(ms);
    if (latencyHistory.length > 20) latencyHistory.removeAt(0);
    latencyMs = ms;
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': displayName,
    'ip': ip,
    'joinMethod': joinMethod.name,
    'latencyMs': latencyMs,
  };
}
