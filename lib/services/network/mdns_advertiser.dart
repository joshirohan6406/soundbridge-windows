import 'dart:async';
import 'dart:convert';
import 'dart:io';
import '../../core/constants.dart';
import '../../models/session.dart';
import '../logging/sb_logger.dart';

/// Broadcasts this host's session information on the local network so that
/// listeners running SessionDiscoveryService can auto-discover it.
///
/// Sends a JSON beacon via UDP broadcast on port 5558 every 3 seconds.
class MdnsAdvertiser {
  Timer? _timer;
  RawDatagramSocket? _socket;
  Session? _session;

  Future<void> start(Session session) async {
    await stop();
    _session = session;

    try {
      _socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
      _socket!.broadcastEnabled = true;

      _timer = Timer.periodic(const Duration(seconds: 3), (_) => _sendBeacon());
      _sendBeacon(); // Send immediately.
      SBLogger.instance.info('mDNS', 'Advertising started for ${session.hostName}');
    } catch (e) {
      SBLogger.instance.warn('mDNS', 'Failed to start advertising', error: e);
    }
  }

  void _sendBeacon() {
    if (_socket == null || _session == null) return;

    final payload = jsonEncode({
      'app': SBConstants.appId,
      'v': SBConstants.protocolVersion,
      'sessionId': _session!.id,
      'hostName': _session!.hostName,
      'audioPort': _session!.audioPort,
      'controlPort': _session!.controlPort,
      'httpPort': _session!.httpPort,
    });

    try {
      _socket!.send(
        utf8.encode(payload),
        InternetAddress('255.255.255.255'),
        5558,
      );
    } catch (e) {
      SBLogger.instance.debug('mDNS', 'Beacon send failed', error: e);
    }
  }

  Future<void> stop() async {
    _timer?.cancel();
    _timer = null;
    _socket?.close();
    _socket = null;
    _session = null;
    SBLogger.instance.info('mDNS', 'Advertising stopped');
  }
}
