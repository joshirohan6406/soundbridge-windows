import 'package:flutter/material.dart';
import '../../../core/theme.dart';
import '../../../models/session.dart';
import '../../../services/join/qr_service.dart';

class QrDisplayCard extends StatefulWidget {
  final Session session;
  const QrDisplayCard({super.key, required this.session});

  @override
  State<QrDisplayCard> createState() => _QrDisplayCardState();
}

class _QrDisplayCardState extends State<QrDisplayCard> with SingleTickerProviderStateMixin {
  late AnimationController _shimmerCtrl;
  late Animation<double> _shimmer;
  final _qrService = QrService();

  @override
  void initState() {
    super.initState();
    _shimmerCtrl = AnimationController(vsync: this, duration: const Duration(seconds: 2))..repeat();
    _shimmer = Tween<double>(begin: 0.0, end: 1.0).animate(_shimmerCtrl);
  }

  @override
  void dispose() {
    _shimmerCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: SBColors.surface1,
        borderRadius: SBRadius.lg,
        border: Border.all(color: SBColors.border2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.qr_code_2_rounded, color: SBColors.blue, size: 18),
              const SizedBox(width: 8),
              Text('Scan to Join', style: TextStyle(
                fontFamily: SBFonts.syne, fontWeight: FontWeight.w700, fontSize: 16, color: SBColors.textPrimary,
              )),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: const BoxDecoration(
                  color: SBColors.blueAccent,
                  borderRadius: SBRadius.full,
                ),
                child: Text('LIVE', style: TextStyle(
                  fontFamily: SBFonts.jetbrains, fontSize: 10, color: SBColors.blue, fontWeight: FontWeight.w700,
                )),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // QR Code with animated shimmer border
          Center(
            child: AnimatedBuilder(
              animation: _shimmer,
              builder: (context, child) {
                return Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    borderRadius: SBRadius.md,
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        SBColors.blue.withValues(
                          alpha: 0.3 + 0.5 * _shimmer.value,
                        ),
                        SBColors.teal.withValues(
                          alpha: 0.3 + 0.5 * (1 - _shimmer.value),
                        ),
                        SBColors.blue.withValues(
                          alpha: 0.3 + 0.5 * _shimmer.value,
                        ),
                      ],
                    ),
                  ),
                  child: ClipRRect(
                    borderRadius: SBRadius.sm,
                    child: _qrService.buildQrWidget(widget.session, size: 220),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 16),

          // Host name
          Row(
            children: [
              const Icon(Icons.computer_rounded, color: SBColors.textSecondary, size: 14),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  widget.session.hostName,
                  style: TextStyle(
                    fontFamily: SBFonts.dmSans, fontSize: 13, color: SBColors.textSecondary,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),

          // IP info
          Row(
            children: [
              const Icon(Icons.wifi_rounded, color: SBColors.textTertiary, size: 14),
              const SizedBox(width: 6),
              Text(
                '${widget.session.ip}:${widget.session.audioPort}',
                style: TextStyle(
                  fontFamily: SBFonts.jetbrains, fontSize: 12, color: SBColors.textTertiary,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
