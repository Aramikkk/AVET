import 'package:avet/ui/branch_swiper.dart';
import 'package:avet/ui/motion.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// A swipe let go short of the next tab springs back: when it has come to rest no tab may be left a still picture of
/// itself (the home screen then stood frozen, its ping half way through a roll, until the next touch).
void main() {
  testWidgets('a swipe that springs back leaves every tab live', (
    tester,
  ) async {
    var index = 1;
    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (context, set) => BranchSwiper(
            index: index,
            onGoto: (i) => set(() => index = i),
            children: [
              for (var i = 0; i < 3; i++)
                ColoredBox(color: Colors.primaries[i], child: Text('tab $i')),
            ],
          ),
        ),
      ),
    );
    for (final dx in [-60.0, 70.0, -35.0, 25.0]) {
      final g = await tester.startGesture(const Offset(400, 300));
      await g.moveBy(Offset(dx / 2, 0));
      await tester.pump(const Duration(milliseconds: 16));
      await g.moveBy(Offset(dx / 2, 0));
      await tester.pump(const Duration(milliseconds: 400));
      await g.up();
      await tester.pumpAndSettle();
      expect(index, 1, reason: 'a short slow swipe stays on its tab');
      final frozen = tester
          .widgetList<Frozen>(find.byType(Frozen))
          .where((f) => f.frozen);
      expect(frozen, isEmpty, reason: 'swipe by $dx left a tab as a picture');
    }
  });
}
