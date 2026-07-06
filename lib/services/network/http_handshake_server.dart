import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as io;
import 'package:shelf_router/shelf_router.dart';

import '../../core/constants.dart';
import '../network/clock_sync_service.dart';
import '../session/session_manager.dart';

class HttpHandshakeServer {
  HttpServer? _server;
  final SessionManager sessionManager;
  final ClockSyncService clockSync;

  void Function(
    String deviceId,
    String displayName,
    String ip,
    String joinMethod,
    int clientTimeUs,
  )? onJoinRequest;

  HttpHandshakeServer({
    required this.sessionManager,
    required this.clockSync,
  });

  Future<void> start() async {
    if (_server != null) {
      return;
    }
    final router = Router();

    router.post('/join', _handleJoin);
    router.get('/ping', _handleTime);
    router.get('/time', _handleTime);

    final handler =
        const Pipeline().addMiddleware(logRequests()).addHandler(router.call);

    _server = await io.serve(
      handler,
      InternetAddress.anyIPv4,
      SBConstants.httpPort,
    );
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

      if (deviceId.isEmpty) {
        return Response(
          HttpStatus.badRequest,
          body: jsonEncode({'error': 'missing_device_id'}),
          headers: {'Content-Type': 'application/json'},
        );
      }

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
      final connectionInfo =
          request.context['shelf.io.connection_info'] as HttpConnectionInfo?;
      final remoteIp = _normalizeIp(
        connectionInfo?.remoteAddress.address ?? request.url.host,
      );

      onJoinRequest?.call(
        deviceId,
        displayName,
        remoteIp,
        joinMethod,
        clientTimeUs,
      );

      return Response.ok(
        jsonEncode({
          'serverTimeUs': serverTimeUs,
          'mode': session.mode.name,
          'bufferMs': session.mode.bufferMs,
          'hostName': session.hostName,
          'sessionId': session.id,
          'requiresPassword': session.hasPassword,
          'sampleRate': SBConstants.sampleRate,
          'channels': SBConstants.stereoChannels,
          'codec': SBConstants.codecOpus,
        }),
        headers: {'Content-Type': 'application/json'},
      );
    } catch (error) {
      return Response.internalServerError(
        body: jsonEncode({'error': error.toString()}),
      );
    }
  }

  Future<Response> _handleTime(Request request) async {
    return Response.ok(
      jsonEncode({
        'serverTimeUs': clockSync.nowUs,
        'status': 'ok',
      }),
      headers: {'Content-Type': 'application/json'},
    );
  }

  Future<void> stop() async {
    if (_server == null) {
      return;
    }
    await _server?.close(force: true);
    _server = null;
  }

  String _normalizeIp(String ip) {
    if (ip.startsWith('::ffff:')) {
      return ip.substring(7);
    }
    return ip;
  }
}
