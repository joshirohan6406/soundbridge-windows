import 'package:flutter/material.dart';
import '../../../core/theme.dart';

class ResyncButton extends StatefulWidget {
  final VoidCallback onPressed;
  const ResyncButton({super.key, required this.onPressed});

  @override
  State<ResyncButton> createState() => _ResyncButtonState();
}

class _ResyncButtonState extends State<ResyncButton> with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  bool _syncing = false;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 600));
  }

  @override
  void dispose() { _ctrl.dispose(); super.dispose(); }

  Future<void> _resync() async {
    if (_syncing) return;
    setState(() => _syncing = true);
    _ctrl.forward(from: 0);
    widget.onPressed();
    await Future.delayed(const Duration(milliseconds: 700));
    if (mounted) setState(() => _syncing = false);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: _resync,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: SBColors.tealAccent,
          borderRadius: SBRadius.md,
          border: Border.all(color: SBColors.teal.withValues(alpha: 0.3)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedBuilder(
              animation: _ctrl,
              builder: (_, child) => Transform.rotate(
                angle: _ctrl.value * 2 * 3.14159,
                child: child,
              ),
              child: const Icon(Icons.sync_rounded, color: SBColors.teal, size: 16),
            ),
            const SizedBox(width: 8),
            Text('Force Resync All', style: TextStyle(
              fontFamily: SBFonts.dmSans, fontWeight: FontWeight.w600, fontSize: 13, color: SBColors.teal,
            )),
          ],
        ),
      ),
    );
  }
}
