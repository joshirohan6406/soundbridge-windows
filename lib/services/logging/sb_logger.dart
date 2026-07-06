import 'dart:collection';
import 'dart:io';

/// Structured logging service for SoundBridge.
///
/// Maintains an in-memory ring buffer of log entries and optionally
/// writes to a file. Provides severity-based filtering and structured
/// metadata for each entry.
class SBLogger {
  SBLogger._();
  static final SBLogger _instance = SBLogger._();
  static SBLogger get instance => _instance;

  static const int _maxEntries = 500;
  final Queue<LogEntry> _entries = Queue<LogEntry>();
  IOSink? _fileSink;

  List<LogEntry> get entries => List.unmodifiable(_entries);

  /// Initialize optional file logging.
  Future<void> initFile(String path) async {
    try {
      final file = File(path);
      await file.parent.create(recursive: true);
      _fileSink = file.openWrite(mode: FileMode.append);
      info('Logger', 'File logging started → $path');
    } catch (e) {
      // File logging is best-effort.
    }
  }

  void debug(String source, String message, {Object? error}) =>
      _log(LogLevel.debug, source, message, error: error);

  void info(String source, String message, {Object? error}) =>
      _log(LogLevel.info, source, message, error: error);

  void warn(String source, String message, {Object? error}) =>
      _log(LogLevel.warn, source, message, error: error);

  void error(String source, String message, {Object? error}) =>
      _log(LogLevel.error, source, message, error: error);

  void _log(LogLevel level, String source, String message, {Object? error}) {
    final entry = LogEntry(
      timestamp: DateTime.now(),
      level: level,
      source: source,
      message: message,
      error: error?.toString(),
    );

    _entries.addLast(entry);
    while (_entries.length > _maxEntries) {
      _entries.removeFirst();
    }

    // ignore: avoid_print
    print('[SB/${level.name}] $source: $message${error != null ? ' | $error' : ''}');
    _fileSink?.writeln(entry.toLine());
  }

  /// Flush and close the log file.
  Future<void> dispose() async {
    await _fileSink?.flush();
    await _fileSink?.close();
    _fileSink = null;
  }
}

enum LogLevel { debug, info, warn, error }

class LogEntry {
  final DateTime timestamp;
  final LogLevel level;
  final String source;
  final String message;
  final String? error;

  const LogEntry({
    required this.timestamp,
    required this.level,
    required this.source,
    required this.message,
    this.error,
  });

  String toLine() {
    final ts = timestamp.toIso8601String();
    final errPart = error != null ? ' | $error' : '';
    return '[$ts] ${level.name.toUpperCase()} $source: $message$errPart';
  }
}
