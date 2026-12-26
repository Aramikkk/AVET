import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// On Windows the title bar and the frame of the window take the app's own colour: the system's accent (a bright blue
/// bar and line around a dark app) did not go with it. Told to the runner when the colour changes, not at every build.
const _channel = MethodChannel('avet/window');
int? _toldColor;
bool? _toldDark;
int _paintGen = 0;

void paintWindow(Color ground, bool dark) {
  if (defaultTargetPlatform != TargetPlatform.windows) return;
  final colour = ground.toARGB32();
  if (colour == _toldColor && dark == _toldDark) return;
  final gen = ++_paintGen;
  unawaited(_sendChrome(colour, dark, gen));
}

Future<void> _sendChrome(int colour, bool dark, int gen) async {
  for (var attempt = 0; attempt < 6; attempt++) {
    if (gen != _paintGen) return;
    try {
      await _channel.invokeMethod<void>('chrome', {
        'color': colour,
        'dark': dark,
      });
      if (gen == _paintGen) {
        _toldColor = colour;
        _toldDark = dark;
      }
      return;
    } catch (_) {
      await Future<void>.delayed(const Duration(milliseconds: 120));
    }
  }
}

/// Launches a Windows installer with UAC elevation (`ShellExecuteExW` + `runas`).
Future<String> runWindowsInstaller(String path, String args) async {
  if (defaultTargetPlatform != TargetPlatform.windows) return 'error:platform';
  try {
    return (await _channel.invokeMethod<String>('runInstaller', {
          'path': path,
          'args': args,
        })) ??
        'error';
  } on MissingPluginException {
    return 'missing';
  } catch (e) {
    return 'error:$e';
  }
}

/// The window of Windows for picking a program; null when none was picked.
Future<String?> pickProgram() async {
  try {
    final file = await _channel.invokeMethod<String>('pickProgram');
    return file == null || file.isEmpty ? null : file;
  } catch (_) {
    return null;
  }
}

/// The window of Windows for picking an `.avet` or `.json` backup file; null when cancelled.
Future<String?> pickBackupFilePath() async {
  try {
    final file = await _channel.invokeMethod<String>('pickBackupFile');
    return file == null || file.isEmpty ? null : file;
  } catch (_) {
    return null;
  }
}

String? _lastTrayKey;

/// Updates the Windows tray tooltip and popup menu state (no-op off Windows or when unchanged).
void updateTrayState({
  required bool running,
  required String server,
  required String ping,
  required String activeTag,
  required List<({String tag, String label})> countries,
}) {
  if (defaultTargetPlatform != TargetPlatform.windows) return;
  final key =
      '$running|$server|$ping|$activeTag|${countries.map((c) => '${c.tag}=${c.label}').join(',')}';
  if (key == _lastTrayKey) return;
  _lastTrayKey = key;
  _channel
      .invokeMethod<void>('trayState', {
        'running': running,
        'server': server,
        'ping': ping,
        'activeTag': activeTag,
        'countries': [
          for (final c in countries) {'tag': c.tag, 'label': c.label},
        ],
      })
      .catchError((_) {});
}

/// Registers a callback invoked when the user clicks an action in the Windows tray menu.
void setTrayActionHandler(
  Future<void> Function(String action, String tag)? handler,
) {
  if (defaultTargetPlatform != TargetPlatform.windows) return;
  if (handler == null) {
    _channel.setMethodCallHandler(null);
    return;
  }
  _channel.setMethodCallHandler((call) async {
    if (call.method == 'trayAction' && call.arguments is Map) {
      final args = call.arguments as Map;
      final action = '${args['action'] ?? ''}';
      final tag = '${args['tag'] ?? ''}';
      await handler(action, tag);
    }
  });
}

/// A program's icon as Windows has it (PNG), by the program's path; null when it has none.
Future<Uint8List?> programIcon(String path) async {
  try {
    final got = await _channel.invokeMapMethod<String, Object?>('icon', path);
    if (got == null) return null;
    final done = Completer<ui.Image>();
    ui.decodeImageFromPixels(
      got['pixels']! as Uint8List,
      got['width']! as int,
      got['height']! as int,
      ui.PixelFormat.bgra8888,
      done.complete,
    );
    final image = await done.future;
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return png?.buffer.asUint8List();
  } catch (_) {
    return null;
  }
}

/// Whether the app runs on a computer (what only a phone has is not shown there).
bool get onComputer => defaultTargetPlatform == TargetPlatform.windows;

/// What the network is called on the screens; a computer's is not told apart (it may be on a cable).
String networkName(String network) => onComputer
    ? 'Сеть'
    : network == 'mobile'
    ? 'LTE'
    : 'Wi-Fi';
