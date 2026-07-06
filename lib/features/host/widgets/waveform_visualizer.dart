import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme.dart';
import '../../../providers/providers.dart';

class WaveformVisualizer extends ConsumerWidget {
  const WaveformVisualizer({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bars = ref.watch(waveformProvider);

    return Container(
      height: 72,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: const BoxDecoration(
        color: SBColors.surface1,
        border: Border(top: BorderSide(color: SBColors.border1)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.graphic_eq_rounded,
            color: SBColors.textTertiary,
            size: 16,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: bars.map((amp) {
                return Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 1),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 50),
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.bottomCenter,
                          end: Alignment.topCenter,
                          colors: [SBColors.blue, SBColors.teal],
                        ),
                        borderRadius: BorderRadius.vertical(
                          top: Radius.circular(3),
                        ),
                      ),
                      height: (amp * 52).clamp(4, 52),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(width: 10),
          Text(
            'AUDIO',
            style: TextStyle(
              fontFamily: SBFonts.jetbrains,
              fontSize: 10,
              color: SBColors.textTertiary,
            ),
          ),
        ],
      ),
    );
  }
}
