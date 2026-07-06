import 'join_method.dart';

enum DeviceStatus { connected, reconnecting, disconnected }

class ConnectedDevice {
  final String id;
  final String displayName;
  final String ip;
  final JoinMethod joinMethod;
  int latencyMs;
  double volume; // 0.0 to 2.0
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

  ConnectedDevice copyWith({
    String? id,
    String? displayName,
    String? ip,
    JoinMethod? joinMethod,
    int? latencyMs,
    double? volume,
    int? delayOffsetMs,
    DeviceStatus? status,
    DateTime? joinedAt,
    List<int>? latencyHistory,
  }) {
    return ConnectedDevice(
      id: id ?? this.id,
      displayName: displayName ?? this.displayName,
      ip: ip ?? this.ip,
      joinMethod: joinMethod ?? this.joinMethod,
      latencyMs: latencyMs ?? this.latencyMs,
      volume: volume ?? this.volume,
      delayOffsetMs: delayOffsetMs ?? this.delayOffsetMs,
      status: status ?? this.status,
      joinedAt: joinedAt ?? this.joinedAt,
      latencyHistory: latencyHistory ?? List<int>.from(this.latencyHistory),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'displayName': displayName,
        'ip': ip,
        'joinMethod': joinMethod.name,
        'latencyMs': latencyMs,
        'volume': volume,
        'status': status.name,
      };
}
