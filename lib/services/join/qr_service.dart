import 'dart:convert';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:flutter/material.dart';
import '../../models/session.dart';

class QrService {
  /// Generates the QR payload JSON string from a session.
  String buildPayload(Session session) {
    return jsonEncode(session.toQrPayload());
  }

  /// Returns a QrImageView widget for display.
  Widget buildQrWidget(Session session, {double size = 200}) {
    return QrImageView(
      data: buildPayload(session),
      version: QrVersions.auto,
      size: size,
      backgroundColor: Colors.white,
      eyeStyle: const QrEyeStyle(
        eyeShape: QrEyeShape.square,
        color: Color(0xFF060810),
      ),
      dataModuleStyle: const QrDataModuleStyle(
        dataModuleShape: QrDataModuleShape.square,
        color: Color(0xFF060810),
      ),
    );
  }
}
