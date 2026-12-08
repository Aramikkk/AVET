import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// On Windows the title bar and the frame of the window take the app's own colour: the system's accent (a bright blue
/// bar and line around a dark app) did not go with it. Told to the runner when the colour changes, not at every build.
const _channel = MethodChannel('avet/window');
int? _told;

void paintWindow(Color ground, bool dark) {
  if (defaultTargetPlatform != TargetPlatform.windows) return;
  final colour = ground.toARGB32();
  if (colour == _told) return;
  _told = colour;
  _channel
      .invokeMethod<void>('chrome', {'color': colour, 'dark': dark})
      .catchError((_) {});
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
