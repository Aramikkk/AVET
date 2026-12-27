import 'dart:io';

import 'package:avet/state/engine.dart';
import 'package:avet/ui/home_atlas.dart';
import 'package:avet/ui/motion.dart';
import 'package:avet/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('LTE preserves monochrome accents in both modes', () {
    for (final dark in [false, true]) {
      for (final style in [0, 1, 2, 3]) {
        expect(Palette.accentFor(Palette.monoAccent, style, dark, mobile: true),
            Palette.accentFor(Palette.monoAccent, style, dark));
      }
    }
    expect(Palette.accentFor(0, 3, true, mobile: true),
        isNot(Palette.accentFor(0, 3, true)));
  });
  test('no accent uses white at night and black by day', () {
    final old = Palette.red;
    addTearDown(() => Palette.red = old);
    Palette.red = Palette.accentFor(Palette.monoAccent, 3, true);
    expect(Palette.ink(true), const Color(0xFFFFFFFF));
    expect(AtlasHome.onAccent(), Colors.black);
    expect(AtlasHome.shades(true), (const Color(0xFFFFFFFF), const Color(0xFFFFFFFF)));
    Palette.red = Palette.accentFor(Palette.monoAccent, 3, false);
    expect(Palette.ink(false), const Color(0xFF000000));
    expect(AtlasHome.shades(false), (const Color(0xFF000000), const Color(0xFF000000)));
    expect(AtlasHome.onAccent(), Colors.white);
    expect(Palette.soft(false).b, Palette.soft(false).r);
    Palette.red = Colors.red;
    expect(Palette.ink(true), const Color(0xFFF2F2EE));
  });
  test(
    'every accent has a name, and "no colour" keeps its place before the bright ones',
    () {
      expect(Palette.accentNames.length, Palette.accents.length);
      expect(Palette.accentNames[Palette.inkAccent], 'Без цвета');
      expect(
        Palette.accentOn(Palette.inkAccent, true),
        const Color(0xFFF2F2EE),
      );
      expect(Palette.brightAccents, Palette.inkAccent + 1);
    },
  );

  test(
    'the garnet and the bordeaux are no longer offered: the nearest red takes their place',
    () {
      expect(
        RuleSettings.fromJson({'lookV': 1, 'accent': 3, 'accentV': 4}).accent,
        2,
      );
      expect(
        RuleSettings.fromJson({'lookV': 1, 'accent': 5, 'accentV': 4}).accent,
        4,
      );
      expect(
        RuleSettings.fromJson({'lookV': 1, 'accent': 26, 'accentV': 4}).accent,
        26,
      );
      // the gold, the cornflower, the cobalt and the lavender go too
      for (final (from, to) in [(9, 10), (17, 18), (19, 18), (22, 21)]) {
        expect(
          RuleSettings.fromJson({
            'lookV': 1,
            'accent': from,
            'accentV': 4,
          }).accent,
          to,
        );
      }
    },
  );

  test('a colour of an older list goes to the same or the nearest of the new', () {
    // the first list: green (5) stays green (12), sky blue (11) stays sky blue (16), "no colour" stays the last
    expect(RuleSettings.fromJson({'lookV': 1, 'accent': 5}).accent, 12);
    expect(RuleSettings.fromJson({'lookV': 1, 'accent': 11}).accent, 16);
    expect(
      RuleSettings.fromJson({'lookV': 1, 'accent': 17}).accent,
      Palette.inkAccent,
    );
    // the list of reds and blues only (2): its blue (6) is the blue now (18)
    expect(
      RuleSettings.fromJson({'lookV': 1, 'accent': 6, 'accentV': 2}).accent,
      18,
    );
    // the list of before the wine reds (3): raspberry, coral and pink go to ruby and scarlet, amber to gold, the others
    // by their names
    expect(
      RuleSettings.fromJson({'lookV': 1, 'accent': 3, 'accentV': 3}).accent,
      2,
    );
    expect(
      RuleSettings.fromJson({'lookV': 1, 'accent': 4, 'accentV': 3}).accent,
      1,
    );
    expect(
      RuleSettings.fromJson({'lookV': 1, 'accent': 8, 'accentV': 3}).accent,
      10, // (amber went to the gold, and the gold, no longer offered, to the yellow)
    );
    expect(
      RuleSettings.fromJson({'lookV': 1, 'accent': 6, 'accentV': 3}).accent,
      7,
    );
    expect(
      RuleSettings.fromJson({'lookV': 1, 'accent': 18, 'accentV': 3}).accent,
      18,
    );
    expect(
      RuleSettings.fromJson({'lookV': 1, 'accent': 7, 'accentV': 4}).accent,
      7,
    );
    expect(RuleSettings.fromJson({'lookV': 1}).accent, -1);
  });

  test('the presets name the colours asked for', () {
    expect(Palette.accentNames[RuleSettings.presets[0]![1]], 'Красный');
    expect(Palette.accentNames[RuleSettings.presets[1]![1]], 'Ледяной');
    expect(Palette.accentNames[RuleSettings.presets[2]![1]], 'Лайм');
    expect(Palette.accentNames[RuleSettings.presets[4]![1]], 'Без акцента');
  });

  test('Фарфор Warm Pebble day & Warm Basalt night palettes have zero blue cast or milky yellow glare', () {
    final oldStyle = Palette.style;
    addTearDown(() => Palette.style = oldStyle);
    Palette.style = 4;
    final paper = Palette.paper(false);
    final plate = Palette.plate(false);
    expect(paper, const Color(0xFFDBD8D3));
    expect(plate, const Color(0xFFEAE7E2));
    expect(paper.b, lessThanOrEqualTo(paper.r));
    expect(plate.b, lessThanOrEqualTo(plate.r));
    expect(Palette.paper(true), const Color(0xFF171615));
    expect(Palette.plate(true), const Color(0xFF242322));

    // Steel ('Сталь', index 45) keeps its smoky slate-steel saturation character by day while gaining deeper contrast on light porcelain
    final steelIndex = Palette.accentNames.indexOf('Сталь');
    expect(steelIndex, 45);
    final steelNight = HSLColor.fromColor(
      Palette.accentFor(steelIndex, 4, true),
    );
    final steelDay = HSLColor.fromColor(
      Palette.accentFor(steelIndex, 4, false),
    );
    expect((steelDay.hue - steelNight.hue).abs(), lessThan(1.5));
    expect(steelDay.saturation, closeTo(steelNight.saturation * 1.2, 0.08));
    expect(steelDay.lightness, lessThan(0.43));
  });

  test('every look keeps its own volume, accent and sheet', () {
    // no file: Glass begins with Liquid, red and the standard sheet, in the grotesk figures
    final fresh = RuleSettings.fromJson({});
    expect([fresh.style, fresh.depth, fresh.bg, fresh.digits], [0, 3, 2, 0]);
    expect(Palette.accentNames[fresh.accent], 'Красный');
    // every look begins with Liquid and the standard sheet: Studio lime, Mosaic icy
    final studio = fresh.switchedTo(2);
    expect([studio.depth, studio.bg], [3, 2]);
    expect(Palette.accentNames[studio.accent], 'Лайм');
    final mosaic = studio.switchedTo(1);
    expect([mosaic.depth, mosaic.bg], [3, 2]);
    expect(Palette.accentNames[mosaic.accent], 'Ледяной');
    // a change made in a look stays with that look
    final changed = mosaic.copyWith(depth: 1, bg: 0).switchedTo(0);
    expect([changed.depth, changed.bg], [3, 2]);
    final again = changed.switchedTo(1);
    expect([again.depth, again.bg], [1, 0]);
    // and it is stored
    final back = RuleSettings.fromJson(again.toJson());
    expect(back.switchedTo(2).depth, 3);
    expect(back.switchedTo(0).bg, 2);
  });
  test('the launcher icon setting is kept and defaults to on', () {
    expect(const RuleSettings().tintIcon, isTrue);
    final on = RuleSettings.fromJson(
      (const RuleSettings().copyWith(tintIcon: true)).toJson(),
    );
    expect(on.tintIcon, isTrue);
    expect(RuleSettings.fromJson(const {}).tintIcon, isTrue);
    expect(
      RuleSettings.fromJson(
        (const RuleSettings().copyWith(tintIcon: false)).toJson(),
      ).tintIcon,
      isFalse,
    );
  });

  test('the text: 105% of before is 100% now, the weights moved a step', () {
    expect(RuleSettings.fromJson({'fontScaleV2': 1.05}).fontScale, 1.0);
    expect(RuleSettings.fromJson({'fontScaleV2': 1.15}).fontScale, 1.1);
    expect(RuleSettings.fromJson({}).fontScale, 1.0);
    expect(RuleSettings.fromJson({'textWeight': 0}).textWeight, 1);
    expect(RuleSettings.fromJson({'textWeight': 1}).textWeight, 2);
    expect(RuleSettings.fromJson({}).textWeight, 1);
    final r = RuleSettings.fromJson({'fontScaleV2': 1.05, 'textWeight': 0});
    final again = RuleSettings.fromJson(r.toJson());
    expect([again.fontScale, again.textWeight], [1.0, 1]);
  });

  test('fresh installs default to Sand with Material 3 and no accent', () {
    const fresh = RuleSettings();
    expect(fresh.style, 4);
    expect(fresh.sandM3, isTrue);
    expect(fresh.accent, Palette.monoAccent);
    expect(fresh.depth, 0);
    expect(fresh.bg, 2);
    final atlas = fresh.switchedTo(3);
    expect([atlas.style, atlas.depth, atlas.accent, atlas.bg], [3, 0, 18, 2]);
  });

  test('Android launcher icon assets cover every Palette accent index', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();
    final mainActivity = File(
      'android/app/src/main/kotlin/app/avet/MainActivity.kt',
    ).readAsStringSync();
    final count = Palette.accents.length;
    expect(mainActivity.contains('0 until $count'), isTrue);
    for (var i = 0; i < count; i++) {
      expect(manifest.contains('android:name=".IconA$i"'), isTrue,
          reason: 'Missing .IconA$i in AndroidManifest.xml');
      expect(
        File('android/app/src/main/res/mipmap-anydpi-v26/ic_launcher_a$i.xml')
            .existsSync(),
        isTrue,
        reason: 'Missing ic_launcher_a$i.xml',
      );
      expect(
        File('android/app/src/main/res/drawable-nodpi/ic_launcher_fg_a$i.png')
            .existsSync(),
        isTrue,
        reason: 'Missing day ic_launcher_fg_a$i.png',
      );
      expect(
        File(
          'android/app/src/main/res/drawable-night-nodpi/ic_launcher_fg_a$i.png',
        ).existsSync(),
        isTrue,
        reason: 'Missing night ic_launcher_fg_a$i.png',
      );
    }
  });

  testWidgets('Frozen.invalidate clears cached snapshots while keeping frozen state', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Frozen(
          frozen: true,
          child: ColoredBox(color: Colors.red, child: SizedBox(width: 40, height: 40)),
        ),
      ),
    );
    await tester.pump();
    expect(Frozen.holding, 1);
    Frozen.invalidate();
    await tester.pump();
    expect(Frozen.holding, 1);
    await tester.pumpWidget(const SizedBox());
    expect(Frozen.holding, 0);
  });

  testWidgets('Frozen releases holding state cleanly when unfreezing and when route settles occluded', (
    tester,
  ) async {
    final oldStyle = Palette.style;
    Palette.style = 4;
    addTearDown(() => Palette.style = oldStyle);

    Widget wrap(bool frozen) => MaterialApp(
      home: Frozen(
        frozen: frozen,
        child: const ColoredBox(
          color: Colors.blue,
          child: SizedBox(width: 40, height: 40),
        ),
      ),
    );
    await tester.pumpWidget(wrap(true));
    await tester.pump();
    expect(Frozen.holding, 1);

    await tester.pumpWidget(wrap(false));
    await tester.pump();
    expect(Frozen.holding, 0);

    // Push two routes via openPage and let transitions finish: covered routes must NOT keep holding snapshots.
    final navKey = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navKey,
        home: const Scaffold(body: SizedBox(width: 100, height: 100)),
      ),
    );
    openPage(navKey.currentContext!, const Scaffold(body: Text('P1')));
    await tester.pumpAndSettle();
    expect(Frozen.holding, 0);

    openPage(navKey.currentContext!, const Scaffold(body: Text('P2')));
    await tester.pumpAndSettle();
    expect(Frozen.holding, 0);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));
  });
}
