import 'dart:ffi' show Abi;
import 'dart:ui' show PlatformDispatcher;

import 'package:avet/mini_rules.dart';
import 'package:avet/state/diag.dart';
import 'package:avet/state/engine.dart';
import 'package:avet/ui/glass.dart';
import 'package:avet/ui/home.dart';
import 'package:avet/ui/toast.dart';
import 'package:avet/update/update.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  Engine.hold = miniRules;
  Engine.wholeCis = true;
  // each kind of phone has its own build, and its own file saying what the newest is
  Updates.manifest = Abi.current() == Abi.androidArm
      ? 'latest-mini-v7a.json'
      : 'latest-mini.json';
  final previous = FlutterError.onError;
  FlutterError.onError = (details) {
    diag('error: ${details.exceptionAsString().split('\n').first}');
    previous?.call(details);
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    diag('error: ${error.toString().split('\n').first}');
    return false;
  };
  runApp(const ProviderScope(child: MiniApp()));
}

class MiniLookTheme extends ThemeExtension<MiniLookTheme> {
  const MiniLookTheme(this.lookIndex);

  final int lookIndex;

  @override
  MiniLookTheme copyWith({int? lookIndex}) =>
      MiniLookTheme(lookIndex ?? this.lookIndex);

  @override
  MiniLookTheme lerp(ThemeExtension<MiniLookTheme>? other, double t) =>
      other is MiniLookTheme && t >= 0.5 ? other : this;

  @override
  bool operator ==(Object other) =>
      other is MiniLookTheme && other.lookIndex == lookIndex;

  @override
  int get hashCode => lookIndex.hashCode;
}

class MiniApp extends ConsumerWidget {
  const MiniApp({super.key});

  static ThemeData themeFor(Brightness b) {
    final kind = MiniLook.now.kind;
    final ext = MiniLookTheme(MiniLook.index);
    if (kind == 'm3' || kind == 'sand') {
      final dark = b == Brightness.dark;
      final base = ColorScheme.fromSeed(
        seedColor: const Color(0xFF777777),
        brightness: b,
        dynamicSchemeVariant: DynamicSchemeVariant.monochrome,
      );
      final scheme = kind == 'm3'
          ? base.copyWith(
              primary: dark ? const Color(0xFFE2E2E2) : const Color(0xFF2B2B2B),
              onPrimary: dark ? const Color(0xFF141414) : Colors.white,
              secondaryContainer: dark
                  ? const Color(0xFF343434)
                  : const Color(0xFFDFDFDF),
              onSecondaryContainer: dark
                  ? Colors.white
                  : const Color(0xFF141414),
            )
          : base.copyWith(
              primary: accent,
              onPrimary: Colors.white,
              secondaryContainer: dark
                  ? const Color(0xFF42221B)
                  : const Color(0xFFF3CFC4),
              onSecondaryContainer: dark
                  ? const Color(0xFFFFD8CC)
                  : const Color(0xFF5A1D0E),
            );
      return ThemeData(
        brightness: b,
        colorScheme: scheme,
        useMaterial3: true,
        extensions: [ext],
      );
    }
    return ThemeData(
      brightness: b,
      colorSchemeSeed: accent,
      useMaterial3: true,
      extensions: [ext],
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = ref.watch(engineProvider.select((e) => e.rules.theme));
    MiniLook.index = ref.watch(engineProvider.select((e) => e.rules.miniLook));
    return MaterialApp(
      title: 'AVET Mini',
      debugShowCheckedModeBanner: false,
      scaffoldMessengerKey: messengerKey,
      theme: themeFor(Brightness.light),
      darkTheme: themeFor(Brightness.dark),
      themeMode: switch (theme) {
        1 => ThemeMode.light,
        2 => ThemeMode.dark,
        _ => ThemeMode.system,
      },
      home: const Home(),
    );
  }
}
