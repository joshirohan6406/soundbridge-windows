import 'package:flutter/material.dart';
import '../../../core/theme.dart';
import '../../../models/connected_device.dart';
import '../../../models/join_method.dart';

class DeviceTile extends StatefulWidget {
  final ConnectedDevice device;
  final VoidCallback onKick;
  final ValueChanged<double> onVolumeChanged;

  const DeviceTile({
    super.key,
    required this.device,
    required this.onKick,
    required this.onVolumeChanged,
  });

  @override
  State<DeviceTile> createState() => _DeviceTileState();
}

class _DeviceTileState extends State<DeviceTile> with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<Offset> _slideIn;
  late Animation<double> _fadeIn;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 350));
    _slideIn = Tween<Offset>(begin: const Offset(0.3, 0), end: Offset.zero)
        .animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOutCubic));
    _fadeIn = Tween<double>(begin: 0.0, end: 1.0)
        .animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOut));
    _ctrl.forward();
  }

  @override
  void dispose() { _ctrl.dispose(); super.dispose(); }

  Color get _latencyColor => latencyColor(widget.device.latencyMs);

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _fadeIn,
      child: SlideTransition(
        position: _slideIn,
        child: Container(
          decoration: BoxDecoration(
            color: SBColors.surface2,
            borderRadius: SBRadius.md,
            border: Border(
              left: BorderSide(color: _latencyColor, width: 3),
              top: const BorderSide(color: SBColors.border1),
              right: const BorderSide(color: SBColors.border1),
              bottom: const BorderSide(color: SBColors.border1),
            ),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Column(
            children: [
              Row(
                children: [
                  // Avatar
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: SBColors.blueAccent,
                      shape: BoxShape.circle,
                      border: Border.all(color: SBColors.blue.withOpacity(0.3)),
                    ),
                    child: Center(
                      child: Text(
                        widget.device.displayName.isNotEmpty
                            ? widget.device.displayName[0].toUpperCase()
                            : '?',
                        style: TextStyle(
                          fontFamily: SBFonts.syne, fontWeight: FontWeight.w700, fontSize: 16, color: SBColors.blue,
                        ),
                      ),
                    ),
                  ),
                  SizedBox(width: 12),

                  // Name + info
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(widget.device.displayName,
                          style: TextStyle(
                            fontFamily: SBFonts.dmSans, fontWeight: FontWeight.w600, fontSize: 14, color: SBColors.textPrimary,
                          )),
                        SizedBox(height: 2),
                        Row(
                          children: [
                            Text(widget.device.ip,
                              style: TextStyle(
                                fontFamily: SBFonts.jetbrains, fontSize: 11, color: SBColors.textTertiary,
                              )),
                            SizedBox(width: 8),
                            _JoinMethodBadge(method: widget.device.joinMethod),
                          ],
                        ),
                      ],
                    ),
                  ),

                  // Latency
                  _LatencyBadge(ms: widget.device.latencyMs),
                  SizedBox(width: 12),

                  // Kick button
                  IconButton(
                    onPressed: () => _confirmKick(context),
                    icon: const Icon(Icons.close_rounded, size: 16),
                    color: SBColors.textTertiary,
                    hoverColor: SBColors.red.withOpacity(0.15),
                    style: IconButton.styleFrom(
                      padding: const EdgeInsets.all(6),
                      minimumSize: Size.zero,
                    ),
                    tooltip: 'Kick from session',
                  ),
                ],
              ),

              // Volume slider
              SizedBox(height: 10),
              Row(
                children: [
                  const Icon(Icons.volume_up_rounded, size: 14, color: SBColors.textTertiary),
                  SizedBox(width: 8),
                  Expanded(
                    child: SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        activeTrackColor: SBColors.blue,
                        inactiveTrackColor: SBColors.surface3,
                        thumbColor: SBColors.blue,
                        overlayColor: SBColors.blueAccent,
                        trackHeight: 3,
                        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
                      ),
                      child: Slider(
                        value: widget.device.volume,
                        min: 0,
                        max: 1,
                        onChanged: widget.onVolumeChanged,
                      ),
                    ),
                  ),
                  SizedBox(width: 8),
                  Text('${(widget.device.volume * 100).round()}%',
                    style: TextStyle(
                      fontFamily: SBFonts.jetbrains, fontSize: 11, color: SBColors.textTertiary,
                    )),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _confirmKick(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: SBColors.surface1,
        shape: RoundedRectangleBorder(borderRadius: SBRadius.lg),
        title: Text('Kick device?', style: TextStyle(fontFamily: SBFonts.syne, fontWeight: FontWeight.w700, color: SBColors.textPrimary)),
        content: Text('Remove ${widget.device.displayName} from this session?', style: TextStyle(color: SBColors.textSecondary)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: SBColors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Kick'),
          ),
        ],
      ),
    );
    if (ok == true) widget.onKick();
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
        color: color.withOpacity(0.15),
        borderRadius: SBRadius.full,
        border: Border.all(color: color.withOpacity(0.4)),
      ),
      child: Text(
        ms == 0 ? '—' : '${ms}ms',
        style: TextStyle(fontFamily: SBFonts.jetbrains, fontSize: 11, color: color, fontWeight: FontWeight.w700),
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
      decoration: BoxDecoration(
        color: SBColors.surface3,
        borderRadius: SBRadius.sm,
      ),
      child: Text(
        method.label,
        style: TextStyle(fontFamily: SBFonts.jetbrains, fontSize: 10, color: SBColors.textTertiary),
      ),
    );
  }
}
