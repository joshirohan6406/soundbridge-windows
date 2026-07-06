import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soundbridge_windows/main.dart';

void main() {
  testWidgets('SoundBridge app launches', (WidgetTester tester) async {
    await tester.pumpWidget(const SoundBridgeApp());
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}
