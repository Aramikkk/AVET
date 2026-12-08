import 'package:avet/state/collector_pace.dart';
import 'package:flutter_test/flutter_test.dart';

/// how many of a timer's calls, one every [every] seconds for a minute, are acted on
int _done(CollectorPace p, String what, int every) {
  final start = DateTime(2026);
  var n = 0;
  for (var s = 0; s < 60; s += every) {
    if (p.due(what, start.add(Duration(seconds: s)))) n++;
  }
  return n;
}

void main() {
  test('with the screen on every round is made', () {
    final p = CollectorPace();
    expect(_done(p, 'probe', 3), 20);
    expect(_done(p, 'connections', 2), 30);
    expect(_done(p, 'save', 10), 6);
  });

  test('with the screen off ten times fewer, and none is dropped', () {
    final p = CollectorPace()..screen(false);
    expect(_done(p, 'probe', 3), 2);
    expect(_done(p, 'connections', 2), 3);
    expect(_done(p, 'save', 10), 1);
  });

  test('the screen on again: the next round at once', () {
    final p = CollectorPace()..screen(false);
    final now = DateTime(2026);
    expect(p.due('probe', now), isTrue);
    expect(p.due('probe', now.add(const Duration(seconds: 3))), isFalse);
    p.screen(true);
    expect(p.due('probe', now.add(const Duration(seconds: 6))), isTrue);
  });
}
