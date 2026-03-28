import 'dart:async';

/// Provides microsecond-precision timestamps for the session clock.
class ClockSyncService {
  final DateTime _epoch;

  ClockSyncService() : _epoch = DateTime.now();

  /// Current time in microseconds since session epoch.
  int get nowUs => DateTime.now().microsecondsSinceEpoch;

  /// Absolute epoch start (for reference).
  DateTime get epochStart => _epoch;
}
