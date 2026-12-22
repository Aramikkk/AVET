import 'package:avet/ui/branch_swiper.dart';
import 'package:avet/ui/motion.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Widget buildHarness({
    required int tab,
    required ValueChanged<int> onGoto,
    ValueNotifier<double>? position,
  }) {
    return MaterialApp(
      home: Scaffold(
        body: SizedBox(
          width: 400,
          height: 800,
          child: BranchSwiper(
            index: tab,
            position: position,
            onGoto: onGoto,
            children: const [
              ColoredBox(color: Colors.red, child: Center(child: Text('Tab 0'))),
              ColoredBox(
                color: Colors.green,
                child: Center(child: Text('Tab 1')),
              ),
              ColoredBox(
                color: Colors.blue,
                child: Center(child: Text('Tab 2')),
              ),
              ColoredBox(
                color: Colors.orange,
                child: Center(child: Text('Tab 3')),
              ),
            ],
          ),
        ),
      ),
    );
  }

  testWidgets(
    'dock-tap transitions freeze incoming tab mid-motion and unfreeze on settle',
    (tester) async {
      final oldReduce = reduceMotionNow;
      reduceMotionNow = false;
      addTearDown(() => reduceMotionNow = oldReduce);

      var tab = 1;
      late StateSetter setHost;
      final pos = ValueNotifier<double>(1.0);
      addTearDown(pos.dispose);

      await tester.pumpWidget(
        StatefulBuilder(
          builder: (context, set) {
            setHost = set;
            return buildHarness(
              tab: tab,
              position: pos,
              onGoto: (i) => set(() => tab = i),
            );
          },
        ),
      );
      await tester.pump();
      expect(Frozen.holding, 0);

      // 1 -> 2
      setHost(() => tab = 2);
      await tester.pump(); // frame 0: outgoing frozen, incoming live for TickerMode rebuild
      await tester.pump(const Duration(milliseconds: 16)); // ticker starts
      await tester.pump(const Duration(milliseconds: 100)); // mid-transition
      expect(Frozen.holding, greaterThanOrEqualTo(1));

      await tester.pumpAndSettle();
      expect(tab, 2);
      expect(pos.value, closeTo(2.0, 0.01));
      expect(Frozen.holding, 0);

      // 2 -> 3
      setHost(() => tab = 3);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pump(const Duration(milliseconds: 220));
      expect(Frozen.holding, 2);

      await tester.pumpAndSettle();
      expect(tab, 3);
      expect(pos.value, closeTo(3.0, 0.01));
      expect(Frozen.holding, 0);

      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'mid-flight dock-tap interruption settles cleanly on target tab with zero held snapshots',
    (tester) async {
      final oldReduce = reduceMotionNow;
      reduceMotionNow = false;
      addTearDown(() => reduceMotionNow = oldReduce);

      var tab = 1;
      late StateSetter setHost;
      final pos = ValueNotifier<double>(1.0);
      addTearDown(pos.dispose);

      await tester.pumpWidget(
        StatefulBuilder(
          builder: (context, set) {
            setHost = set;
            return buildHarness(
              tab: tab,
              position: pos,
              onGoto: (i) => set(() => tab = i),
            );
          },
        ),
      );
      await tester.pump();

      setHost(() => tab = 2);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pump(const Duration(milliseconds: 110));

      // Interrupt mid-flight towards tab 3
      setHost(() => tab = 3);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pumpAndSettle();

      expect(tab, 3);
      expect(pos.value, closeTo(3.0, 0.01));
      expect(Frozen.holding, 0);

      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'swipe gesture and release settles cleanly with zero held snapshots',
    (tester) async {
      final oldReduce = reduceMotionNow;
      reduceMotionNow = false;
      addTearDown(() => reduceMotionNow = oldReduce);

      var tab = 2;
      final pos = ValueNotifier<double>(2.0);
      addTearDown(pos.dispose);

      await tester.pumpWidget(
        StatefulBuilder(
          builder: (context, set) => buildHarness(
            tab: tab,
            position: pos,
            onGoto: (i) => set(() => tab = i),
          ),
        ),
      );
      await tester.pump();
      expect(Frozen.holding, 0);

      final g = await tester.startGesture(const Offset(350, 400));
      await g.moveBy(const Offset(-60, 0));
      await tester.pump();
      await g.moveBy(const Offset(-160, 0));
      await tester.pump();
      expect(Frozen.holding, greaterThanOrEqualTo(1));

      await g.up();
      await tester.pumpAndSettle();
      expect(tab, 3);
      expect(pos.value, closeTo(3.0, 0.01));
      expect(Frozen.holding, 0);

      await tester.pumpWidget(const SizedBox());
    },
  );
}
