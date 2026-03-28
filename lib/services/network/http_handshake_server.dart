import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as io;
import 'package:shelf_router/shelf_router.dart';
import '../../core/constants.dart';
import '../session/session_manager.dart';
import '../network/clock_sync_service.dart';

/// HTTP server on port 5557.
/// Handles the one-time join handshake + NTP-style clock sync.
class HttpHandshakeServer {
  HttpServer? _server;
  final SessionManager sessionManager;
  final ClockSyncService clockSync;

  // Callback: called when a device completes the HTTP handshake.
  // Returns the device's IP.
  void Function(String deviceId, String displayName, String ip, String joinMethod, int clientTimeUs)? onJoinRequest;

  HttpHandshakeServer({required this.sessionManager, required this.clockSync});

  Future<void> start() async {
    final router = Router();

    router.post('/join', _handleJoin);
    router.get('/ping', _handlePing);

    final handler = Pipeline()
        .addMiddleware(logRequests())
        .addHandler(router.call);

    _server = await io.serve(handler, InternetAddress.anyIPv4, SBConstants.httpPort);
  }

  Future<Response> _handleJoin(Request request) async {
    try {
      final body = await request.readAsString();
      final data = jsonDecode(body) as Map<String, dynamic>;

      final deviceId = data['deviceId'] as String? ?? '';
      final displayName = data['displayName'] as String? ?? 'Listener';
      final joinMethod = data['joinMethod'] as String? ?? 'qr';
      final clientTimeUs = (data['clientTimeUs'] as num?)?.toInt() ?? 0;
      final passwordHash = data['passwordHash'] as String?;

      // Validate join
      final error = sessionManager.validateJoin(
        deviceId: deviceId,
        passwordHash: passwordHash,
      );

      if (error != null) {
        return Response.forbidden(
          jsonEncode({'error': error}),
          headers: {'Content-Type': 'application/json'},
        );
      }

      final session = sessionManager.currentSession!;
      final serverTimeUs = clockSync.nowUs;

      // Notify via callback (WebSocket server will then send DEVICE_JOINED)
      onJoinRequest?.call(deviceId, displayName, request.context['shelf.io.connection_info'] != null
          ? (request.context['shelf.io.connection_info'] as HttpConnectionInfo).remoteAddress.address
          : request.url.host,
          joinMethod, clientTimeUs);

      return Response.ok(
        jsonEncode({
          'serverTimeUs': serverTimeUs,
          'mode': session.mode.name,
          'bufferMs': session.mode.bufferMs,
          'hostName': session.hostName,
          'sessionId': session.id,
          'requiresPassword': session.hasPassword,
        }),
        headers: {'Content-Type': 'application/json'},
      );
    } catch (e) {
      return Response.internalServerError(body: jsonEncode({'error': e.toString()}));
    }
  }

  Future<Response> _handlePing(Request request) async {
    return Response.ok(
      jsonEncode({'serverTimeUs': clockSync.nowUs, 'status': 'ok'}),
      headers: {'Content-Type': 'application/json'},
    );
  }

  Future<void> stop() async {
    await _server?.close(force: true);
    _server = null;
  }
}
