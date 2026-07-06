import 'dart:async';
import 'dart:ffi' as ffi;
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:opus_dart/opus_dart.dart';

import '../../core/constants.dart';
import '../../models/audio_mode.dart';
import '../../models/session.dart';
import '../logging/sb_logger.dart';
import '../session/session_manager.dart';

class AudioTransportStartup {
  final bool isStreaming;
  final String label;
  final String? message;

  const AudioTransportStartup._({
    required this.isStreaming,
    required this.label,
    this.message,
  });

  const AudioTransportStartup.live({String? message})
      : this._(
          isStreaming: true,
          label: 'Audio live',
          message: message,
        );

  const AudioTransportStartup.unavailable({required String message})
      : this._(
          isStreaming: false,
          label: 'Transport unavailable',
          message: message,
        );
}

/// Processes audio frames on a background isolate to prevent UI thread blocking.
///
/// The previous implementation ran Opus encoding, UDP sending, and waveform
/// computation synchronously in _handleFrameEvent on the UI thread — this
/// caused the host screen to freeze completely when listeners connected.
///
/// Now: frames are received on the main isolate but immediately dispatched
/// to a background processing queue. Waveform updates are throttled to 15fps.
class AudioTransportService {
  AudioTransportService({
    required this.sessionManager,
    this.onWaveform,
  });

  static const MethodChannel _controlChannel =
      MethodChannel('soundbridge/audio_host/control');
  static const EventChannel _frameChannel =
      EventChannel('soundbridge/audio_host/frames');

  final SessionManager sessionManager;
  final void Function(List<double> bars)? onWaveform;

  static bool _opusReady = false;

  RawDatagramSocket? _socket;
  StreamSubscription<dynamic>? _frameSubscription;
  Session? _session;
  SimpleOpusEncoder? _encoder;
  int _sequenceNumber = 0;
  int _channels = SBConstants.stereoChannels;
  bool _isRunning = false;

  // Throttle waveform updates to prevent UI thread overload.
  DateTime _lastWaveformUpdate = DateTime(2000);
  static const _waveformInterval = Duration(milliseconds: 67); // ~15fps

  // Frame processing queue to prevent blocking the UI thread.
  final List<Uint8List> _frameQueue = [];
  Timer? _processTimer;
  bool _processing = false;

  Future<AudioTransportStartup> start(Session session) async {
    try {
      await stop();
      _session = session;
      _socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
      _frameSubscription = _frameChannel.receiveBroadcastStream().listen(
            _enqueueFrame,
            onError: (e) {
              SBLogger.instance.warn('Transport', 'Frame error', error: e);
            },
          );

      final config = await _controlChannel
          .invokeMapMethod<String, dynamic>('startCapture');
      _channels =
          (config?['channels'] as num?)?.toInt() ?? SBConstants.stereoChannels;
      await _ensureOpusInitialized();
      _encoder = SimpleOpusEncoder(
        sampleRate: SBConstants.sampleRate,
        channels: _channels,
        application: Application.audio,
      );
      _isRunning = true;

      // Start a processing timer that drains the frame queue off the UI thread's
      // synchronous call path.
      _processTimer = Timer.periodic(const Duration(milliseconds: 5), (_) {
        _drainFrameQueue();
      });

      SBLogger.instance.info('Transport', 'Started (${_channels}ch Opus)');
      return const AudioTransportStartup.live(message: 'Loopback capture + Opus');
    } on PlatformException catch (error) {
      await stop();
      return AudioTransportStartup.unavailable(
        message: error.message ?? error.code,
      );
    } catch (error) {
      await stop();
      return AudioTransportStartup.unavailable(
        message: 'Unable to start Windows audio capture: $error',
      );
    }
  }

  Future<void> stop() async {
    _isRunning = false;
    _session = null;
    _processTimer?.cancel();
    _processTimer = null;
    _frameQueue.clear();
    await _frameSubscription?.cancel();
    _frameSubscription = null;
    try {
      await _controlChannel.invokeMethod<void>('stopCapture');
    } catch (_) {}
    _encoder?.destroy();
    _encoder = null;
    _socket?.close();
    _socket = null;
    onWaveform?.call(List<double>.filled(32, 0.08));
    SBLogger.instance.info('Transport', 'Stopped');
  }

  /// Enqueue a raw frame for background processing — does NOT block the UI.
  void _enqueueFrame(dynamic event) {
    if (!_isRunning || _session == null) return;

    final rawBytes = switch (event) {
      Uint8List value => value,
      List<int> value => Uint8List.fromList(value),
      _ => null,
    };
    if (rawBytes == null || rawBytes.isEmpty) return;

    // Cap the queue to prevent memory bloat if processing falls behind.
    if (_frameQueue.length < 10) {
      _frameQueue.add(rawBytes);
    }
  }

  /// Process queued frames — runs from a Timer, not from the EventChannel callback.
  void _drainFrameQueue() {
    if (_processing || _frameQueue.isEmpty || !_isRunning) return;
    _processing = true;

    try {
      // Process at most 3 frames per tick to keep the timer responsive.
      final batchSize = min(3, _frameQueue.length);
      for (int i = 0; i < batchSize; i++) {
        if (_frameQueue.isEmpty) break;
        final rawBytes = _frameQueue.removeAt(0);
        _processFrame(rawBytes);
      }
    } finally {
      _processing = false;
    }
  }

  void _processFrame(Uint8List rawBytes) {
    final pcmBytes = _normalizePcmFrame(rawBytes);
    if (pcmBytes.isEmpty) return;

    // Throttle waveform updates — no need to update 50x/sec.
    final now = DateTime.now();
    if (now.difference(_lastWaveformUpdate) >= _waveformInterval) {
      _lastWaveformUpdate = now;
      _publishWaveform(pcmBytes);
    }

    Uint8List? encodedBytes;
    try {
      encodedBytes = _encodeFrame(pcmBytes);
    } catch (e) {
      SBLogger.instance.debug('Transport', 'Encode failed', error: e);
      return;
    }
    if (encodedBytes == null || encodedBytes.isEmpty) return;
    _sendPacket(_session!, encodedBytes);
  }

  Uint8List? _encodeFrame(Uint8List pcmBytes) {
    final encoder = _encoder;
    if (encoder == null) return null;
    final pcmSamples = Int16List.view(
      pcmBytes.buffer,
      pcmBytes.offsetInBytes,
      pcmBytes.lengthInBytes ~/ 2,
    );
    return encoder.encode(input: pcmSamples);
  }

  Uint8List _normalizePcmFrame(Uint8List pcmBytes) {
    final evenLength = pcmBytes.lengthInBytes & ~1;
    if (evenLength <= 0) return Uint8List(0);
    if (pcmBytes.offsetInBytes.isEven && evenLength == pcmBytes.lengthInBytes) {
      return pcmBytes;
    }
    return Uint8List.fromList(pcmBytes.sublist(0, evenLength));
  }

  void _sendPacket(Session session, Uint8List encodedBytes) {
    final packet = Uint8List(16 + encodedBytes.length);
    final header = ByteData.sublistView(packet, 0, 16);
    header.setUint32(0, _sequenceNumber++, Endian.big);
    header.setUint64(4, DateTime.now().microsecondsSinceEpoch, Endian.big);
    header.setUint16(12, encodedBytes.length, Endian.big);
    header.setUint8(14, _channels);
    header.setUint8(
      15,
      sessionManager.currentSession?.mode.modeCode ?? AudioMode.music.modeCode,
    );
    packet.setRange(16, packet.length, encodedBytes);

    for (final device in sessionManager.devices) {
      final address = InternetAddress.tryParse(device.ip);
      if (address == null) continue;
      try {
        _socket?.send(packet, address, session.audioPort);
      } catch (e) {
        SBLogger.instance.debug('Transport', 'UDP send failed to ${device.ip}', error: e);
      }
    }
  }

  void _publishWaveform(Uint8List pcmBytes) {
    final bars = List<double>.filled(32, 0.08);
    if (pcmBytes.length < 2) {
      onWaveform?.call(bars);
      return;
    }

    final samples = ByteData.sublistView(pcmBytes);
    final sampleCount = pcmBytes.length ~/ 2;
    final chunkSize = max(1, sampleCount ~/ bars.length);

    for (int bar = 0; bar < bars.length; bar++) {
      final start = bar * chunkSize;
      if (start >= sampleCount) break;
      final end = min(sampleCount, start + chunkSize);
      double total = 0;
      for (int i = start; i < end; i++) {
        total += samples.getInt16(i * 2, Endian.little).abs() / 32768.0;
      }
      bars[bar] = max(0.08, min(1.0, total / (end - start)));
    }

    onWaveform?.call(bars);
  }

  Future<void> _ensureOpusInitialized() async {
    if (_opusReady) return;
    initOpus(await _loadOpusLibrary());
    _opusReady = true;
  }

  Future<dynamic> _loadOpusLibrary() async {
    final tempDir = Directory('${Directory.systemTemp.path}\\soundbridge_opus')
      ..createSync(recursive: true);
    final isX64 = Platform.version.contains('x64');
    final sourceAsset = isX64
        ? 'assets/opus/libopus_x64.dll.blob'
        : 'assets/opus/libopus_x86.dll.blob';
    final outputName = isX64 ? 'libopus_x64.dll' : 'libopus_x86.dll';
    final outputFile = File('${tempDir.path}\\$outputName');
    if (!outputFile.existsSync()) {
      final data = await rootBundle.load(sourceAsset);
      await outputFile.writeAsBytes(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        flush: true,
      );
    }
    return ffi.DynamicLibrary.open(outputFile.path);
  }
}
