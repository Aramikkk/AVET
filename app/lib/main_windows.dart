import 'dart:io';

import 'package:avet/main.dart' as app;
import 'package:avet/platform/windows_binding.dart';
import 'package:avet/platform/windows_host.dart';
import 'package:avet/update/update.dart';

/// AVET on Windows: the same app, with [WindowsHost] where the phone has its Android side. The files are in the user's
/// application data, the core is beside the program.
void main(List<String> args) {
  final data = Platform.environment['APPDATA'] ?? Directory.systemTemp.path;
  final here = File(Platform.resolvedExecutable).parent.path;
  final dir = '$data/AVET';
  Directory(dir).createSync(recursive: true);
  // the app's own updates are the computer's: the installer, not an APK
  Updates.manifest = 'latest-pc.json';
  final host = WindowsHost(
    autostarted: args.contains('--autostart'),
    dir: dir,
    core: '$here/avet-core.exe',
    version: (
      const String.fromEnvironment('AVET_VERSION', defaultValue: '0.0.0'),
      const int.fromEnvironment('AVET_BUILD'),
    ),
  );
  WindowsBinding.ensure(host);
  app.main();
}
