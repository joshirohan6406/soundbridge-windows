/// Now Playing metadata detected from the host system's active media.
class NowPlaying {
  final String title;
  final String artist;
  final String album;
  final int durationMs;
  final int positionMs;
  final bool isPlaying;

  const NowPlaying({
    this.title = '',
    this.artist = '',
    this.album = '',
    this.durationMs = 0,
    this.positionMs = 0,
    this.isPlaying = false,
  });

  bool get isEmpty => title.isEmpty && artist.isEmpty;

  Map<String, dynamic> toJson() => {
        'title': title,
        'artist': artist,
        'album': album,
        'durationMs': durationMs,
        'positionMs': positionMs,
        'isPlaying': isPlaying,
      };
}
