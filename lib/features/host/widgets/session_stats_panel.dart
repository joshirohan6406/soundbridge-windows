import 'package:flutter/material.dart';
import '../../../core/theme.dart';
import '../../../models/session.dart';

class SessionStatsPanel extends StatefulWidget {
  final Session session;
  final int deviceCount;

  const SessionStatsPanel({
    super.key,
    required this.session,
    required this.deviceCount,
  });

  @override
  State<SessionStatsPanel> createState() => _SessionStatsPanelState();
}

class _SessionStatsPanelState extends State<SessionStatsPanel> {
  late final Stream<Duration> _durationStream;

  @override
  void initState() {
    super.initState();
    _durationStream = Stream.periodic(
      const Duration(seconds: 1),
      (_) => DateTime.now().difference(widget.session.startedAt),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: SBColors.surface1,
        borderRadius: SBRadius.lg,
        border: Border.all(color: SBColors.border1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Session Stats',
            style: TextStyle(
              fontFamily: SBFonts.syne,
              fontWeight: FontWeight.w700,
              fontSize: 14,
              color: SBColors.textPrimary,
            ),
          ),
          const SizedBox(height: 12),
          StreamBuilder<Duration>(
            stream: _durationStream,
            initialData: Duration.zero,
            builder: (context, snapshot) {
              final dur = snapshot.data ?? Duration.zero;
              final hh = dur.inHours.toString().padLeft(2, '0');
              final mm = (dur.inMinutes % 60).toString().padLeft(2, '0');
              final ss = (dur.inSeconds % 60).toString().padLeft(2, '0');
              return _StatRow(
                label: 'Duration',
                value: '$hh:$mm:$ss',
                icon: Icons.timer_rounded,
              );
            },
          ),
          const SizedBox(height: 8),
          _StatRow(
            label: 'Listeners',
            value: '${widget.deviceCount} / 10',
            icon: Icons.headset_rounded,
          ),
          const SizedBox(height: 8),
          _StatRow(
            label: 'Mode',
            value: widget.session.mode.label,
            icon: Icons.tune_rounded,
          ),
          const SizedBox(height: 8),
          const _StatRow(
            label: 'Bitrate',
            value: '96 kbps',
            icon: Icons.speed_rounded,
          ),
          const SizedBox(height: 8),
          const _StatRow(
            label: 'Codec',
            value: 'Opus / 48kHz',
            icon: Icons.music_note_rounded,
          ),
        ],
      ),
    );
  }
}

class _StatRow extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;

  const _StatRow({
    required this.label,
    required this.value,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 14, color: SBColors.textTertiary),
        const SizedBox(width: 8),
        Text(
          label,
          style: TextStyle(
            fontFamily: SBFonts.dmSans,
            fontSize: 12,
            color: SBColors.textSecondary,
          ),
        ),
        const Spacer(),
        Text(
          value,
          style: TextStyle(
            fontFamily: SBFonts.jetbrains,
            fontSize: 12,
            color: SBColors.textPrimary,
            fontWeight: FontWeight.w400,
          ),
        ),
      ],
    );
  }
}
