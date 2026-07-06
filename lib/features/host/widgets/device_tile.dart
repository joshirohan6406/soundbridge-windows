import 'package:flutter/material.dart';
import '../../../core/theme.dart';
import '../../../models/connected_device.dart';
import '../../../models/join_method.dart';

class DeviceTile extends StatelessWidget {
  final ConnectedDevice device;
  final VoidCallback onKick;
  final ValueChanged<double> onVolumeChanged;

  const DeviceTile({
    super.key,
    required this.device,
    required this.onKick,
    required this.onVolumeChanged,
  });

  Color get _latencyColor => latencyColor(device.latencyMs);

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: SBColors.surface2,
        borderRadius: SBRadius.md,
        border: Border.all(color: SBColors.border1),
      ),
      child: ClipRRect(
        borderRadius: SBRadius.md,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              width: 3,
              color: _latencyColor,
            ),
            Expanded(
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: SBColors.blueAccent,
                            shape: BoxShape.circle,
                            border:
                                Border.all(color: SBColors.blue.withValues(alpha: 0.3)),
                          ),
                          child: Center(
                            child: Text(
                              device.displayName.isNotEmpty
                                  ? device.displayName[0].toUpperCase()
                                  : '?',
                              style: TextStyle(
                                fontFamily: SBFonts.syne,
                                fontWeight: FontWeight.w700,
                                fontSize: 16,
                                color: SBColors.blue,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(device.displayName,
                                  style: TextStyle(
                                    fontFamily: SBFonts.dmSans,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 14,
                                    color: SBColors.textPrimary,
                                  )),
                              const SizedBox(height: 2),
                              Row(
                                children: [
                                  Text(device.ip,
                                      style: TextStyle(
                                        fontFamily: SBFonts.jetbrains,
                                        fontSize: 11,
                                        color: SBColors.textTertiary,
                                      )),
                                  const SizedBox(width: 8),
                                  _JoinMethodBadge(method: device.joinMethod),
                                ],
                              ),
                            ],
                          ),
                        ),
                        _LatencyBadge(ms: device.latencyMs),
                        const SizedBox(width: 12),
                        IconButton(
                          onPressed: () => _confirmKick(context),
                          icon: const Icon(Icons.close_rounded, size: 16),
                          color: SBColors.textTertiary,
                          hoverColor: SBColors.red.withValues(alpha: 0.15),
                          style: IconButton.styleFrom(
                            padding: const EdgeInsets.all(6),
                            minimumSize: Size.zero,
                          ),
                          tooltip: 'Kick from session',
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        const Icon(Icons.volume_up_rounded,
                            size: 14, color: SBColors.textTertiary),
                        const SizedBox(width: 8),
                        Expanded(
                          child: SliderTheme(
                            data: SliderTheme.of(context).copyWith(
                              activeTrackColor: SBColors.blue,
                              inactiveTrackColor: SBColors.surface3,
                              thumbColor: SBColors.blue,
                              overlayColor: SBColors.blueAccent,
                              trackHeight: 3,
                              thumbShape: const RoundSliderThumbShape(
                                  enabledThumbRadius: 7),
                            ),
                            child: Slider(
                              value: device.volume,
                              min: 0,
                              max: 2,
                              onChanged: onVolumeChanged,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text('${(device.volume * 100).round()}%',
                            style: TextStyle(
                              fontFamily: SBFonts.jetbrains,
                              fontSize: 11,
                              color: SBColors.textTertiary,
                            )),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmKick(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: SBColors.surface1,
        shape: const RoundedRectangleBorder(borderRadius: SBRadius.lg),
        title: Text('Kick device?',
            style: TextStyle(
                fontFamily: SBFonts.syne,
                fontWeight: FontWeight.w700,
                color: SBColors.textPrimary)),
        content: Text('Remove ${device.displayName} from this session?',
            style: const TextStyle(color: SBColors.textSecondary)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: SBColors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Kick'),
          ),
        ],
      ),
    );
    if (ok == true) onKick();
  }
}

class _LatencyBadge extends StatelessWidget {
  final int ms;
  const _LatencyBadge({required this.ms});

  @override
  Widget build(BuildContext context) {
    final color = latencyColor(ms);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: SBRadius.full,
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Text(
        ms == 0 ? '--' : '${ms}ms',
        style: TextStyle(
            fontFamily: SBFonts.jetbrains,
            fontSize: 11,
            color: color,
            fontWeight: FontWeight.w700),
      ),
    );
  }
}

class _JoinMethodBadge extends StatelessWidget {
  final JoinMethod method;
  const _JoinMethodBadge({required this.method});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: const BoxDecoration(
        color: SBColors.surface3,
        borderRadius: SBRadius.sm,
      ),
      child: Text(
        method.label,
        style: TextStyle(
            fontFamily: SBFonts.jetbrains,
            fontSize: 10,
            color: SBColors.textTertiary),
      ),
    );
  }
}
