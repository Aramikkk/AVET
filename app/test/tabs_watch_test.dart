import 'package:avet/ui/branch_swiper.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('a swipe just let go is not taken for a stuck tab', (
    tester,
  ) async {
    final lines = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('avet/vpn'),
      (call) async {
        if (call.method == 'diag') {
          lines.add((call.arguments as Map)['text'] as String);
        }
        return null;
      },
    );
    var tab = 1;
    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (context, set) => BranchSwiper(
            index: tab,
            onGoto: (i) => set(() => tab = i),
            children: const [
              ColoredBox(color: Colors.red),
              ColoredBox(color: Colors.green),
              ColoredBox(color: Colors.blue),
            ],
          ),
        ),
      ),
    );
    // (the watch goes by the real clock: the tabs have stood for a while)
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 1100)),
    );
    final finger = await tester.startGesture(const Offset(600, 300));
    await finger.moveBy(const Offset(-40, 0));
    await finger.moveBy(const Offset(-200, 0));
    await finger.up();
    // the watch's clock ticks before the frame that carries the swipe on
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();

    expect(tab, 2);
    expect(lines.where((l) => l.contains('off its place')), isEmpty);
    await tester.pumpWidget(const SizedBox());
  });
}
