import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme.dart';
import '../../../models/audio_mode.dart';

class AudioModeSelector extends ConsumerWidget {
  final AudioMode currentMode;
  final ValueChanged<AudioMode> onModeChanged;

  const AudioModeSelector({
    super.key,
    required this.currentMode,
    required this.onModeChanged,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: SBColors.border1)),
      ),
      child: Row(
        children: [
          Text('Mode', style: TextStyle(
            fontFamily: SBFonts.dmSans, fontWeight: FontWeight.w500, fontSize: 13, color: SBColors.textSecondary,
          )),
          const SizedBox(width: 16),
          ...AudioMode.values.map((mode) => Padding(
            padding: const EdgeInsets.only(right: 8),
            child: _ModeTab(
              mode: mode,
              isSelected: currentMode == mode,
              onTap: () => onModeChanged(mode),
            ),
          )),
        ],
      ),
    );
  }
}

class _ModeTab extends StatefulWidget {
  final AudioMode mode;
  final bool isSelected;
  final VoidCallback onTap;

  const _ModeTab({required this.mode, required this.isSelected, required this.onTap});

  @override
  State<_ModeTab> createState() => _ModeTabState();
}

class _ModeTabState extends State<_ModeTab> with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _fill;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 180));
    _fill = Tween<double>(begin: 0, end: 1).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut));
    if (widget.isSelected) _ctrl.value = 1;
  }

  @override
  void didUpdateWidget(_ModeTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isSelected != oldWidget.isSelected) {
      widget.isSelected ? _ctrl.forward() : _ctrl.reverse();
    }
  }

  @override
  void dispose() { _ctrl.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: widget.onTap,
      child: AnimatedBuilder(
        animation: _fill,
        builder: (_, __) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(
            color: Color.lerp(Colors.transparent, SBColors.blueAccent, _fill.value),
            borderRadius: SBRadius.md,
            border: Border.all(
              color: Color.lerp(SBColors.border2, SBColors.blue, _fill.value)!,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(widget.mode.label, style: TextStyle(
                fontFamily: SBFonts.dmSans,
                fontWeight: FontWeight.w600,
                fontSize: 13,
                color: Color.lerp(SBColors.textSecondary, SBColors.blue, _fill.value),
              )),
              Text('${widget.mode.bufferMs}ms', style: TextStyle(
                fontFamily: SBFonts.jetbrains,
                fontSize: 10,
                color: Color.lerp(
                  SBColors.textTertiary,
                  SBColors.blue.withValues(alpha: 0.7),
                  _fill.value,
                ),
              )),
            ],
          ),
        ),
      ),
    );
  }
}
