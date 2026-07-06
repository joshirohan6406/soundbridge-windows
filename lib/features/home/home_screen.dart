import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme.dart';
import '../../models/audio_mode.dart';
import '../../providers/providers.dart';
import '../../widgets/animated_logo.dart';
import '../../widgets/sb_button.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  bool _starting = false;

  Future<void> _startSession() async {
    setState(() => _starting = true);
    await ref
        .read(sessionProvider.notifier)
        .startSession(mode: AudioMode.music);
    if (mounted) {
      final session = ref.read(sessionProvider);
      if (session.session != null) {
        context.go('/host');
      } else if (session.error != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: ${session.error}'),
            backgroundColor: SBColors.red,
          ),
        );
      }
    }
    if (mounted) {
      setState(() => _starting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: SBColors.bg,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const AnimatedLogo(size: 120),
            const SizedBox(height: 32),
            Text(
              'SoundBridge',
              style: Theme.of(context).textTheme.displayMedium?.copyWith(
                    fontFamily: SBFonts.syne,
                    fontSize: 48,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -1,
                    color: SBColors.textPrimary,
                  ),
            ),
            const SizedBox(height: 8),
            Text(
              'Local Audio Sharing - Zero Internet',
              style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                    color: SBColors.textSecondary,
                    fontSize: 16,
                  ),
            ),
            const SizedBox(height: 48),
            const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _FeaturePill(icon: Icons.wifi_off_rounded, label: '100% Offline'),
                SizedBox(width: 12),
                _FeaturePill(icon: Icons.group_rounded, label: '10 Listeners'),
                SizedBox(width: 12),
                _FeaturePill(icon: Icons.sync_rounded, label: 'Sub-250ms'),
              ],
            ),
            const SizedBox(height: 48),
            SbButton(
              label: _starting ? 'Starting...' : 'Start Session',
              onPressed: _starting ? null : _startSession,
              icon: _starting ? null : Icons.play_arrow_rounded,
              isLoading: _starting,
              width: 260,
            ),
            const SizedBox(height: 16),
            Text(
              'Start hosting - share audio with nearby listeners',
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: SBColors.textTertiary),
            ),
          ],
        ),
      ),
    );
  }
}

class _FeaturePill extends StatelessWidget {
  final IconData icon;
  final String label;

  const _FeaturePill({
    required this.icon,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: SBColors.surface2,
        borderRadius: SBRadius.full,
        border: Border.all(color: SBColors.border2),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: SBColors.teal),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontFamily: SBFonts.dmSans,
              fontSize: 13,
              color: SBColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
