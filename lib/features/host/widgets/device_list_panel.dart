import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme.dart';
import '../../../models/connected_device.dart';
import '../../../models/join_method.dart';
import '../../../providers/providers.dart';
import 'device_tile.dart';

class DeviceListPanel extends ConsumerWidget {
  final List<ConnectedDevice> devices;
  const DeviceListPanel({super.key, required this.devices});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Container(
      margin: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: SBColors.surface1,
        borderRadius: SBRadius.lg,
        border: Border.all(color: SBColors.border1),
      ),
      child: Column(
        children: [
          // Header with live count
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: SBColors.border1)),
            ),
            child: Row(
              children: [
                Text('Connected Listeners', style: TextStyle(
                  fontFamily: SBFonts.syne, fontWeight: FontWeight.w700, fontSize: 16, color: SBColors.textPrimary,
                )),
                const Spacer(),
                // Live count badge
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 300),
                  child: Container(
                    key: ValueKey(devices.length),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    decoration: BoxDecoration(
                      color: devices.isEmpty ? SBColors.surface3 : SBColors.blueAccent,
                      borderRadius: SBRadius.full,
                      border: Border.all(
                        color: devices.isEmpty ? SBColors.border2 : SBColors.blue.withOpacity(0.4),
                      ),
                    ),
                    child: Text(
                      '${devices.length} / 10',
                      style: TextStyle(
                        fontFamily: SBFonts.jetbrains,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: devices.isEmpty ? SBColors.textTertiary : SBColors.blue,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Device list or empty state
          Expanded(
            child: devices.isEmpty
                ? _EmptyState()
                : ListView.separated(
                    padding: const EdgeInsets.all(12),
                    itemCount: devices.length,
                    separatorBuilder: (_, __) => SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      return DeviceTile(
                        device: devices[index],
                        onKick: () => ref.read(devicesProvider.notifier).removeDevice(devices[index].id),
                        onVolumeChanged: (v) => ref.read(devicesProvider.notifier).updateVolume(devices[index].id, v),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.headset_off_rounded, size: 40, color: SBColors.textTertiary.withOpacity(0.5)),
          SizedBox(height: 12),
          Text('No listeners yet', style: TextStyle(
            fontFamily: SBFonts.dmSans, fontSize: 15, color: SBColors.textTertiary,
          )),
          SizedBox(height: 4),
          Text('Share the QR code to invite listeners', style: TextStyle(
            fontFamily: SBFonts.dmSans, fontSize: 12, color: SBColors.textTertiary,
          )),
        ],
      ),
    );
  }
}
