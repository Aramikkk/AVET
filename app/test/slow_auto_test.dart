import 'package:avet/core/control.dart';
import 'package:avet/state/engine.dart';
import 'package:avet/state/slow_auto.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeCore extends Control {
  FakeCore() : super('');
  String selected = 'auto-mobile';
  String? pick, saved;
  int? old = 2500, alternative = 149;
  bool manualDuringTest = false;
  int calls = 0;
  @override
  Future<Object?> call(
    String method,
    String path, [
    Object? body,
    Duration answer = const Duration(seconds: 15),
  ]) async {
    calls++;
    if (path == '/proxies/select') return {'now': selected};
    if (path == '/proxies/auto-mobile') {
      return {
        'now': 'FI',
        'all': ['FI', 'DE'],
      };
    }
    if (path.contains('/delay?')) {
      if (manualDuringTest) selected = 'manual';
      return {'delay': path.startsWith('/proxies/FI/') ? old : alternative};
    }
    throw StateError(path);
  }

  @override
  Future<void> choose(String tag, {String select = 'select'}) async {
    pick = tag;
  }

  Future<void> check(SlowAuto s, {int? ms = 3248, String? source = 'FI'}) =>
      s.check(
        this,
        ms,
        url: 'https://example.org/',
        source: source,
        active: () => true,
        avoid: (_) => false,
        log: (_) {},
        save: (tag, group, until) {
          saved = '$group/$tag';
        },
      );
}

class _TempCore extends FakeCore {
  _TempCore() {
    selected = 'DE';
  }

  @override
  Future<Object?> call(
    String method,
    String path, [
    Object? body,
    Duration answer = const Duration(seconds: 15),
  ]) async {
    calls++;
    if (path == '/proxies/select') return {'now': selected};
    if (path == '/proxies/auto-mobile') {
      return {
        'now': 'FI',
        'all': ['FI', 'DE', 'SE'],
      };
    }
    if (path.contains('/delay?')) {
      if (path.startsWith('/proxies/DE/')) return {'delay': 2500};
      if (path.startsWith('/proxies/FI/')) return {'delay': 120};
      return {'delay': 300};
    }
    throw StateError(path);
  }
}

void main() {
  test('a temporary pick that turns slow is compared again in its Auto', () async {
    final c = _TempCore();
    final s = SlowAuto();
    Future<void> run(({String tag, String group})? temp) => s.check(
      c,
      3500,
      url: 'https://example.org/',
      source: 'DE',
      active: () => true,
      avoid: (_) => false,
      log: (_) {},
      save: (tag, group, until) => c.saved = '$group/$tag',
      temp: () => temp,
    );
    // no temporary pick known: a server chosen by hand is left alone
    await run(null);
    expect(c.pick, isNull);
    // a temporary pick of another server: left alone too
    await SlowAuto().check(
      c,
      3500,
      url: 'https://example.org/',
      source: 'DE',
      active: () => true,
      avoid: (_) => false,
      log: (_) {},
      save: (tag, group, until) {},
      temp: () => (tag: 'SE', group: 'auto-mobile'),
    );
    expect(c.pick, isNull);
    // the slow server is the temporary pick: the fastest other one of its Auto is taken
    await SlowAuto().check(
      c,
      3500,
      url: 'https://example.org/',
      source: 'DE',
      active: () => true,
      avoid: (_) => false,
      log: (_) {},
      save: (tag, group, until) => c.saved = '$group/$tag',
      temp: () => (tag: 'DE', group: 'auto-mobile'),
    );
    expect(c.pick, 'FI');
    expect(c.saved, 'auto-mobile/FI');
  });
  test('thresholds reset on recovery, loss and change of server', () {
    final s = SlowAuto();
    expect(
      [
        500,
        550,
        630,
        120,
        1000,
        1200,
        null,
        2000,
      ].map((x) => s.due(x, 'FI')).toList(),
      [false, false, true, false, false, true, false, true],
    );
    expect(s.due(1200, 'DE'), isFalse);
  });
  test('3248ms triggers temporary choice in the same group', () async {
    final c = FakeCore();
    await c.check(SlowAuto());
    expect(c.pick, 'DE');
    expect(c.saved, 'auto-mobile/DE');
  });
  test('background can leave a stalled server', () async {
    final c = FakeCore()..old = null;
    await c.check(SlowAuto(), source: null);
    expect(c.pick, 'DE');
  });
  test('preserve manual choices before and during comparison', () async {
    for (final c in [
      FakeCore()..selected = 'manual',
      FakeCore()..manualDuringTest = true,
    ]) {
      await c.check(SlowAuto());
      expect(c.pick, isNull);
    }
  });
  test('no switch on outage, small gain, recovery or obsolete probe', () async {
    for (final c in [
      FakeCore()..alternative = null,
      FakeCore()
        ..old = 600
        ..alternative = 420,
      FakeCore()..old = 180,
      FakeCore()..alternative = 900,
    ]) {
      await c.check(SlowAuto());
      expect(c.pick, isNull);
    }
    final c = FakeCore();
    await c.check(SlowAuto(), source: 'DE');
    expect(c.pick, isNull);
  });
  test('no healthy traffic overhead and no repeat storm', () async {
    final c = FakeCore()..alternative = null;
    final s = SlowAuto();
    await c.check(s, ms: 149);
    expect(c.calls, 0);
    await c.check(s);
    final n = c.calls;
    await c.check(s);
    expect(c.calls, n);
  });
  test('alternating high ping and timeout triggers switch; pure loss does not', () async {
    final s = SlowAuto();
    expect(s.due(null, 'FI'), isFalse);
    expect(s.due(null, 'FI'), isFalse);
    expect(s.due(null, 'FI'), isFalse);

    expect(s.due(600, 'FI'), isFalse);
    expect(s.due(null, 'FI'), isFalse);
    expect(s.due(650, 'FI'), isTrue);

    final c = FakeCore()..old = null;
    final s2 = SlowAuto();
    await c.check(s2, ms: 1800, source: 'FI');
    expect(c.pick, isNull);
    await c.check(s2, ms: null, source: 'FI');
    expect(c.pick, 'DE');
    expect(c.saved, 'auto-mobile/DE');
  });
  test('multi-server retest triggers on silence, >=2000ms spike, or 2 slow rounds', () {
    expect(Engine.siteNeedsRetest(null, 0), isTrue);
    expect(Engine.siteNeedsRetest(2000, 1), isTrue);
    expect(Engine.siteNeedsRetest(1200, 1), isFalse);
    expect(Engine.siteNeedsRetest(1200, 2), isTrue);
    expect(Engine.siteNeedsRetest(180, 0), isFalse);
  });
}
