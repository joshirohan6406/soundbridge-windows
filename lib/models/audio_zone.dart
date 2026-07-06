import 'audio_mode.dart';

/// Represents an audio zone for multi-room routing.
class AudioZone {
  final String id;
  final String name;
  final double volume;
  final List<double> eqGains;
  final AudioMode mode;
  final List<String> deviceIds;

  const AudioZone({
    required this.id,
    required this.name,
    this.volume = 1.0,
    this.eqGains = const [0, 0, 0, 0, 0],
    this.mode = AudioMode.music,
    this.deviceIds = const [],
  });

  AudioZone copyWith({
    String? name,
    double? volume,
    List<double>? eqGains,
    AudioMode? mode,
    List<String>? deviceIds,
  }) =>
      AudioZone(
        id: id,
        name: name ?? this.name,
        volume: volume ?? this.volume,
        eqGains: eqGains ?? this.eqGains,
        mode: mode ?? this.mode,
        deviceIds: deviceIds ?? this.deviceIds,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'volume': volume,
        'eqGains': eqGains,
        'mode': mode.name,
        'deviceIds': deviceIds,
      };

  factory AudioZone.fromJson(Map<String, dynamic> json) {
    return AudioZone(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? 'Zone',
      volume: (json['volume'] as num?)?.toDouble() ?? 1.0,
      eqGains: (json['eqGains'] as List<dynamic>?)
              ?.map((e) => (e as num).toDouble())
              .toList() ??
          [0, 0, 0, 0, 0],
      mode: AudioMode.fromString(json['mode'] as String? ?? 'music'),
      deviceIds: (json['deviceIds'] as List<dynamic>?)
              ?.map((e) => e as String)
              .toList() ??
          [],
    );
  }
}
