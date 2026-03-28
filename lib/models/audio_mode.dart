enum AudioMode {
  movie(
    label: 'Movie',
    bufferMs: 200,
    maxLatencyMs: 400,
    description: 'Lip-sync accuracy',
  ),
  music(
    label: 'Music',
    bufferMs: 120,
    maxLatencyMs: 240,
    description: 'Balanced listening',
  ),
  gaming(
    label: 'Gaming',
    bufferMs: 60,
    maxLatencyMs: 120,
    description: 'Reaction-critical',
  ),
  custom(
    label: 'Custom',
    bufferMs: 150,
    maxLatencyMs: 300,
    description: 'Manual precision',
  );

  final String label;
  final int bufferMs;
  final int maxLatencyMs;
  final String description;

  const AudioMode({
    required this.label,
    required this.bufferMs,
    required this.maxLatencyMs,
    required this.description,
  });

  int get modeCode => index;

  static AudioMode fromString(String s) {
    return AudioMode.values.firstWhere((m) => m.name == s, orElse: () => AudioMode.music);
  }
}
