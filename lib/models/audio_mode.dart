enum AudioMode {
  movie(
    label: 'Movie',
    bufferMs: 80,
    maxLatencyMs: 160,
    description: 'Lip-sync accuracy',
  ),
  music(
    label: 'Music',
    bufferMs: 60,
    maxLatencyMs: 120,
    description: 'Balanced listening',
  ),
  gaming(
    label: 'Gaming',
    bufferMs: 40,
    maxLatencyMs: 80,
    description: 'Reaction-critical',
  ),
  custom(
    label: 'Custom',
    bufferMs: 60,
    maxLatencyMs: 120,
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
    return AudioMode.values
        .firstWhere((m) => m.name == s, orElse: () => AudioMode.music);
  }
}
