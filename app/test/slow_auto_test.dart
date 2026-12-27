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

  group('reconcileTempPick', () {
    final now = DateTime(2026, 12, 27, 10, 12);

    test('preserves active temp pick and syncs stale UI state from live core', () async {
      TempPickRecord? stored = (
        tag: 'SE',
        until: now.add(const Duration(minutes: 10)),
        auto: 'auto-wifi',
      );
      String? synced;
      String? chosen;
      var cleared = false;

      await reconcileTempPick(
        read: () => stored,
        liveSelected: () async => 'SE',
        onLive: (live) => synced = live,
        chooseAuto: (auto) async => chosen = auto,
        clear: () {
          cleared = true;
          stored = null;
        },
        fallbackAuto: (saved) => saved ?? 'auto',
        now: now,
      );

      expect(cleared, isFalse);
      expect(stored, isNotNull);
      expect(chosen, isNull);
      expect(synced, 'SE');
    });

    test('clears temp pick when live core selection changed manually', () async {
      TempPickRecord? stored = (
        tag: 'SE',
        until: now.add(const Duration(minutes: 10)),
        auto: 'auto-wifi',
      );
      String? chosen;
      var cleared = false;

      await reconcileTempPick(
        read: () => stored,
        liveSelected: () async => 'DE',
        chooseAuto: (auto) async => chosen = auto,
        clear: () {
          cleared = true;
          stored = null;
        },
        fallbackAuto: (saved) => saved ?? 'auto',
        now: now,
      );

      expect(cleared, isTrue);
      expect(stored, isNull);
      expect(chosen, isNull);
    });

    test('returns expired temp pick to auto, clears it, and logs', () async {
      TempPickRecord? stored = (
        tag: 'SE',
        until: now.subtract(const Duration(minutes: 1)),
        auto: 'auto-wifi',
      );
      String? chosen;
      String? logged;
      var cleared = false;

      await reconcileTempPick(
        read: () => stored,
        liveSelected: () async => 'SE',
        chooseAuto: (auto) async => chosen = auto,
        clear: () {
          cleared = true;
          stored = null;
        },
        fallbackAuto: (saved) => saved ?? 'auto',
        log: (msg) => logged = msg,
        now: now,
      );

      expect(chosen, 'auto-wifi');
      expect(cleared, isTrue);
      expect(stored, isNull);
      expect(logged, 'ping: the while on SE is over, back to auto-wifi');
    });

    test('preserves expired temp pick when chooseAuto throws', () async {
      TempPickRecord? stored = (
        tag: 'SE',
        until: now.subtract(const Duration(minutes: 1)),
        auto: 'auto-wifi',
      );
      var cleared = false;
      String? logged;

      await reconcileTempPick(
        read: () => stored,
        liveSelected: () async => 'SE',
        chooseAuto: (_) async => throw StateError('ipc down'),
        clear: () {
          cleared = true;
          stored = null;
        },
        fallbackAuto: (saved) => saved ?? 'auto',
        log: (msg) => logged = msg,
        now: now,
      );

      expect(cleared, isFalse);
      expect(stored, isNotNull);
      expect(logged, isNull);
    });

    test('preserves temp pick when liveSelected throws', () async {
      TempPickRecord? stored = (
        tag: 'SE',
        until: now.add(const Duration(minutes: 10)),
        auto: 'auto-wifi',
      );
      var cleared = false;
      String? chosen;

      await reconcileTempPick(
        read: () => stored,
        liveSelected: () async => throw StateError('ipc down'),
        chooseAuto: (auto) async => chosen = auto,
        clear: () {
          cleared = true;
          stored = null;
        },
        fallbackAuto: (saved) => saved ?? 'auto',
        now: now,
      );

      expect(cleared, isFalse);
      expect(stored, isNotNull);
      expect(chosen, isNull);
    });
  });
}
