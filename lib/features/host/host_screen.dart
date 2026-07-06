import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme.dart';
import '../../providers/providers.dart';
import 'widgets/audio_mode_selector.dart';
import 'widgets/device_list_panel.dart';
import 'widgets/qr_display_card.dart';
import 'widgets/resync_button.dart';
import 'widgets/session_stats_panel.dart';
import 'widgets/waveform_visualizer.dart';

class HostScreen extends ConsumerWidget {
  const HostScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sessionState = ref.watch(sessionProvider);
    final session = sessionState.session;
    final devices = ref.watch(devicesProvider);

    // If session is null and we aren't actively ending, redirect to home.
    // Do NOT auto-redirect here — let _endSession handle navigation
    // to avoid disposing the dialog mid-flight.
    if (session == null) {
      return const Scaffold(
        backgroundColor: SBColors.bg,
        body: Center(
          child: CircularProgressIndicator(color: SBColors.teal),
        ),
      );
    }

    return Scaffold(
      backgroundColor: SBColors.bg,
      body: Column(
        children: [
          _TitleBar(
            session: session,
            devices: devices,
          ),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 320,
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      children: [
                        QrDisplayCard(session: session),
                        const SizedBox(height: 16),
                        SessionStatsPanel(
                          session: session,
                          deviceCount: devices.length,
                        ),
                        const SizedBox(height: 16),
                        ResyncButton(
                          onPressed: () =>
                              ref.read(sessionProvider.notifier).resyncAll(),
                        ),
                      ],
                    ),
                  ),
                ),
                Container(width: 1, color: SBColors.border1),
                Expanded(
                  child: Column(
                    children: [
                      AudioModeSelector(
                        currentMode: session.mode,
                        onModeChanged: (mode) {
                          ref.read(sessionProvider.notifier).changeMode(mode);
                        },
                      ),
                      Expanded(
                        child: DeviceListPanel(devices: devices),
                      ),
                      const WaveformVisualizer(),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TitleBar extends ConsumerStatefulWidget {
  final dynamic session;
  final List<dynamic> devices;

  const _TitleBar({
    required this.session,
    required this.devices,
  });

  @override
  ConsumerState<_TitleBar> createState() => _TitleBarState();
}

class _TitleBarState extends ConsumerState<_TitleBar> {
  bool _ending = false;

  Future<void> _endSession() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: SBColors.surface1,
        shape: const RoundedRectangleBorder(borderRadius: SBRadius.lg),
        title: Text(
          'End Session?',
          style: TextStyle(
            fontFamily: SBFonts.syne,
            fontWeight: FontWeight.w700,
            color: SBColors.textPrimary,
          ),
        ),
        content: Text(
          'All ${widget.devices.length} connected listener(s) will be disconnected.',
          style: const TextStyle(color: SBColors.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text(
              'Cancel',
              style: TextStyle(color: SBColors.textSecondary),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: SBColors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('End Session'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;

    setState(() => _ending = true);

    // Navigate FIRST, then clean up in background.
    // This prevents the state update from disposing this widget mid-flight.
    context.go('/');

    // Run cleanup after navigation — the provider handles everything.
    unawaited(ref.read(sessionProvider.notifier).endSession());
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 60,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      decoration: const BoxDecoration(
        color: SBColors.surface1,
        border: Border(bottom: BorderSide(color: SBColors.border1)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: SBColors.tealAccent,
              borderRadius: SBRadius.full,
              border: Border.all(color: SBColors.teal.withValues(alpha: 0.3)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const _PulseDot(color: SBColors.teal),
                const SizedBox(width: 6),
                Text(
                  'STREAMING LIVE',
                  style: TextStyle(
                    fontFamily: SBFonts.jetbrains,
                    fontSize: 11,
                    color: SBColors.teal,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Text(
              widget.session.hostName,
              style: TextStyle(
                fontFamily: SBFonts.syne,
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: SBColors.textPrimary,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Text(
            widget.session.id.substring(0, 8).toUpperCase(),
            style: TextStyle(
              fontFamily: SBFonts.jetbrains,
              fontSize: 12,
              color: SBColors.textTertiary,
            ),
          ),
          const SizedBox(width: 20),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: SBColors.red.withValues(alpha: 0.15),
              foregroundColor: SBColors.red,
              side: const BorderSide(color: SBColors.red, width: 1),
              shape: const RoundedRectangleBorder(borderRadius: SBRadius.md),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            ),
            onPressed: _ending ? null : _endSession,
            icon: _ending
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: SBColors.red,
                    ),
                  )
                : const Icon(Icons.stop_circle_rounded, size: 18),
            label: Text(
              _ending ? 'Ending...' : 'End Session',
              style: TextStyle(
                fontFamily: SBFonts.dmSans,
                fontWeight: FontWeight.w600,
                fontSize: 14,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PulseDot extends StatefulWidget {
  final Color color;

  const _PulseDot({required this.color});

  @override
  State<_PulseDot> createState() => _PulseDotState();
}

class _PulseDotState extends State<_PulseDot>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _anim;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 1),
    )..repeat(reverse: true);
    _anim = Tween<double>(begin: 0.4, end: 1.0).animate(
      CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _anim,
      builder: (_, __) => Opacity(
        opacity: _anim.value,
        child: Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(
            color: widget.color,
            shape: BoxShape.circle,
          ),
        ),
      ),
    );
  }
}
