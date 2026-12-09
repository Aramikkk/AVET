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

class MiniApp extends ConsumerWidget {
  const MiniApp({super.key});

  static ThemeData _theme(Brightness b) =>
      ThemeData(brightness: b, colorSchemeSeed: accent, useMaterial3: true);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = ref.watch(engineProvider.select((e) => e.rules.theme));
    MiniLook.index = ref.watch(engineProvider.select((e) => e.rules.miniLook));
    return MaterialApp(
      title: 'AVET Mini',
      debugShowCheckedModeBanner: false,
      scaffoldMessengerKey: messengerKey,
      theme: _theme(Brightness.light),
      darkTheme: _theme(Brightness.dark),
      themeMode: switch (theme) {
        1 => ThemeMode.light,
        2 => ThemeMode.dark,
        _ => ThemeMode.system,
      },
      home: const Home(),
    );
  }
}
