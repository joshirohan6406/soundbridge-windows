import 'audio_mode.dart';

class Session {
  final String id;
  final String hostName; // actual OS hostname
  final String ip;
  final int audioPort;
  final int controlPort;
  final int httpPort;
  final AudioMode mode;
  final bool hasPassword;
  final DateTime startedAt;

  const Session({
    required this.id,
    required this.hostName,
    required this.ip,
    required this.audioPort,
    required this.controlPort,
    required this.httpPort,
    required this.mode,
    this.hasPassword = false,
    required this.startedAt,
  });

  Map<String, dynamic> toQrPayload() => {
    'app': 'soundbridge',
    'v': '1',
    'ip': ip,
    'audioPort': audioPort,
    'controlPort': controlPort,
    'httpPort': httpPort,
    'sessionId': id,
    'hostName': hostName,
  };

  Session copyWith({AudioMode? mode}) => Session(
    id: id,
    hostName: hostName,
    ip: ip,
    audioPort: audioPort,
    controlPort: controlPort,
    httpPort: httpPort,
    mode: mode ?? this.mode,
    hasPassword: hasPassword,
    startedAt: startedAt,
  );
}
