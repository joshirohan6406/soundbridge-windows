// SoundBridge shared network constants
class SBConstants {
  // Network ports
  static const int audioPort = 5555;
  static const int controlPort = 5556;
  static const int httpPort = 5557;

  // Audio config (Opus)
  static const int sampleRate = 48000;
  static const int frameSizeMs = 20;
  static const int stereoChannels = 2;
  static const int monoChannels = 1;
  static const int bitrateStereo = 64000;
  static const int bitrateMono = 48000;
  static const String codecPcm16 = 'pcm16';
  static const String codecOpus = 'opus';

  // Jitter buffer defaults (ms)
  static const int bufferMovie = 140;
  static const int bufferMusic = 80;
  static const int bufferGaming = 40;

  // Protocol
  static const String appId = 'soundbridge';
  static const String protocolVersion = '2';
  static const String deepLinkScheme = 'soundbridge';

  // Heartbeat
  static const int pingIntervalSeconds = 2;
  static const int pongTimeoutSeconds = 6;

  // Clock sync
  static const int clockSyncIntervalSeconds = 30;
  static const int clockSyncSamples = 5;

  // Adaptive bitrate bounds
  static const int minBitrateKbps = 16;
  static const int maxBitrateKbps = 128;
  static const double lossThresholdIncrease = 0.005;
  static const double lossThresholdDecrease = 0.02;

  // mDNS
  static const String mdnsServiceType = '_soundbridge._tcp';
  static const String mdnsServiceName = 'SoundBridge';

  // ── WebSocket message types ──
  static const String msgJoinConfirm = 'JOIN_CONFIRM';
  static const String msgJoinAck = 'JOIN_ACK';
  static const String msgJoinReject = 'JOIN_REJECT';
  static const String msgDeviceJoined = 'DEVICE_JOINED';
  static const String msgDeviceLeft = 'DEVICE_LEFT';
  static const String msgModeChange = 'MODE_CHANGE';
  static const String msgResync = 'RESYNC';
  static const String msgSetVolume = 'SET_VOLUME';
  static const String msgSetDelay = 'SET_DELAY';
  static const String msgLatencyReport = 'LATENCY_REPORT';
  static const String msgSessionEnd = 'SESSION_END';
  static const String msgNfcStatus = 'NFC_STATUS';
  static const String msgPing = 'PING';
  static const String msgPong = 'PONG';

  // Chat
  static const String msgChat = 'CHAT';
  static const String msgChatAck = 'CHAT_ACK';

  // Now playing
  static const String msgNowPlaying = 'NOW_PLAYING';

  // Adaptive bitrate
  static const String msgBitrateReport = 'BITRATE_REPORT';
  static const String msgBitrateChange = 'BITRATE_CHANGE';

  // Multi-zone
  static const String msgZoneCreate = 'ZONE_CREATE';
  static const String msgZoneDelete = 'ZONE_DELETE';
  static const String msgZoneAssign = 'ZONE_ASSIGN';
  static const String msgZoneUpdate = 'ZONE_UPDATE';

  // Sync
  static const String msgSyncPulse = 'SYNC_PULSE';

  // Recording
  static const String msgRecordingStart = 'RECORDING_START';
  static const String msgRecordingStop = 'RECORDING_STOP';

  // EQ
  static const String msgEqUpdate = 'EQ_UPDATE';
}
