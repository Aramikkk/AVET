import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:avet/platform/window_chrome.dart';
import 'package:avet/platform/windows_config.dart';
import 'package:avet/platform/windows_system.dart';

/// What on the phone the Android side does behind the channel `avet/vpn`, done on Windows: the core is a program of its
/// own beside the app, started and stopped here, its folder is the app's, and the things only a phone has are answered
/// with "nothing to do".
class WindowsHost {
  WindowsHost({
    required this.dir,
    required this.core,
    required this.version,
    this.autostarted = false,
  });

  /// started by Windows at the logon: asks the app, once, to connect
  bool autostarted;

  /// the core's door past the tunnel, while it runs
  int? _direct;

  /// the app's files, and the core's working folder (its memory and broken.json live there)
  final String dir;

  /// the core's program (avet-core.exe)
  final String core;

  /// the installed build: its name and number
  final (String, int) version;

  Process? _process;
  bool _running = false;
  String? _error;
  IOSink? _log;

  Future<Object?> handle(String method, Object? args) async {
    switch (method) {
      case 'dir':
        return dir;
      case 'prepare':
        return true;
      case 'start':
        await _start(args! as Map);
        return true;
      case 'stop':
        await _stop();
        return true;
      case 'status':
        return <Object?, Object?>{
          'running': _running,
          'error': _error,
          'network': 'wifi',
          'switches': 0,
        };
      case 'online':
        return _online();
      case 'version':
        return <String, Object?>{'name': version.$1, 'code': version.$2};
      case 'batteryFree':
        return true;
      case 'takeConnect':
        final want = autostarted;
        autostarted = false;
        return want;
      case 'speedDirect':
        final m = args is Map ? args : null;
        return directSpeed(
          proxy: _running ? _direct : null,
          full: m?['full'] == true,
          minMbit: (m?['minMbit'] as num?)?.toDouble() ?? 0,
        );
      case 'installedApps':
        return programs();
      case 'autostart':
        return setAutostart(
          (args as Map?)?['on'] == true,
          Platform.resolvedExecutable,
        );
      case 'autostartState':
        return autostartOn();
      case 'ipForwarding':
        return ipForwardingOn();
      case 'disableIpForwarding':
        return disableIpForwarding();
      case 'updateDir':
        return (Directory('$dir/update')..createSync(recursive: true)).path;
      case 'sha256':
        return fileSha256('${(args! as Map)['path']}');
      case 'saveToDownloads':
        return _saveToDownloads('${(args! as Map)['path']}');
      case 'install':
        return _install('${(args! as Map)['path']}');
      case 'diag':
        _diag('app: ${(args as Map?)?['text'] ?? ''}');
        return null;
      default:
        return null;
    }
  }

  /// The app's own journal (on the phone the Android side keeps it): what it did and when, for the days it goes wrong.
  /// Started anew when it has grown large, the one before it kept.
  void _diag(String line) {
    try {
      final file = File('$dir/diag.log');
      if (file.existsSync() && file.lengthSync() > 1 << 20) {
        file.renameSync('$dir/diag.1.log');
      }
      final at = DateTime.now().toString();
      // (each on a line of its own)
      final entry = StringBuffer()..writeln('$at $line');
      File('$dir/diag.log').writeAsStringSync('$entry', mode: FileMode.append);
    } catch (_) {}
  }

  String _saveToDownloads(String path) {
    try {
      final home = Platform.environment['USERPROFILE']!;
      final name = path.split(RegExp(r'[\\/]')).last;
      File(path).copySync('$home/Downloads/$name');
      return 'ok';
    } catch (e) {
      return 'error:$e';
    }
  }

  /// Launches the downloaded installer and, only once it has started, stops the core and closes the program (a failed
  /// launch leaves the VPN as it was).
  Future<String> _install(String path) async {
    const args = '/SILENT /NORESTART /CLOSEAPPLICATIONS';
    var res = await runWindowsInstaller(path, args);
    if (res == 'missing') {
      try {
        await Process.start(path, [
          '/SILENT',
          '/NORESTART',
          '/CLOSEAPPLICATIONS',
        ], mode: ProcessStartMode.detached);
        res = 'ok';
      } catch (e) {
        return 'error:$e';
      }
    }
    if (res != 'ok') return res;
    await _stop();
    Timer(const Duration(milliseconds: 600), () => exit(0));
    return 'ok';
  }

  Future<bool> _online() async {
    try {
      final all = await NetworkInterface.list();
      // (the tunnel's own adapter is no way out)
      return all.any((i) => !i.name.toLowerCase().startsWith('tun'));
    } catch (_) {
      return true;
    }
  }

  Future<void> _start(Map<Object?, Object?> args) async {
    await _stop();
    _diag('core: starting');
    _error = null;
    // (asked before the start: starting a program that is not there took the whole app down on a Russian Windows)
    if (!File(core).existsSync()) {
      _error =
          'Нет файла ядра avet-core.exe: его мог удалить антивирус. Установите AVET заново';
      return;
    }
    _direct = await _freePort();
    final config = windowsConfig('${args['config']}', directPort: _direct);
    final secret = '${args['secret']}';
    final control = _controlPort(config);
    if (control != null && await _taken(control)) {
      _error =
          'Порт $control занят другой программой. Выключите другой VPN и попробуйте снова';
      return;
    }
    // the config carries the servers' keys: on disk only until the core has read it
    final file = File('$dir/run.json');
    try {
      Directory(dir).createSync(recursive: true);
      file.writeAsStringSync(config);
      final memory = (args['memoryMb'] as num?)?.toInt() ?? 0;
      final process = await Process.start(
        core,
        ['run', '-c', file.path, '-D', dir, '--disable-color'],
        workingDirectory: dir,
        environment: memory > 0 ? {'GOMEMLIMIT': '${memory}MiB'} : null,
      );
      _process = process;
      // (not box.log: that one the core writes itself, as the config says)
      _log = File('$dir/core.log').openWrite();
      final tail = <String>[];
      void line(String text) {
        _log?.writeln(text);
        tail.add(text);
        if (tail.length > 5) tail.removeAt(0);
      }

      const lines = LineSplitter();
      final out = process.stdout
          .transform(utf8.decoder)
          .transform(lines)
          .listen(line);
      final err = process.stderr
          .transform(utf8.decoder)
          .transform(lines)
          .listen(line);
      // (taken at once: asked for after the streams ended, they never complete)
      final said = Future.wait([
        out.asFuture<void>(),
        err.asFuture<void>(),
      ]).catchError((_) => <void>[]);
      var ended = false;
      unawaited(
        process.exitCode.then((code) {
          ended = true;
          if (identical(_process, process)) {
            // it ended by itself
            _process = null;
            _running = false;
            _error = 'Ядро остановилось: ${tail.isEmpty ? code : tail.last}';
          }
        }),
      );
      for (var i = 0; i < 100 && !ended; i++) {
        // (a config with no control, as no real one is: a second to see that the core did not refuse it)
        if (control == null ? i >= 10 : await _answers(control, secret)) break;
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      if (ended) {
        await said.timeout(const Duration(seconds: 2), onTimeout: () => []);
        final why = tail.isEmpty ? '' : tail.last;
        _error = why.contains('Access is denied') || why.contains('Отказано')
            ? 'Windows не дала создать туннель: запустите AVET с правами администратора'
            : 'Не удалось запустить: $why';
        return;
      }
      _running = true;
      _diag('core: up');
      unawaited(
        ipForwardingOn().then((on) {
          if (on) {
            _diag('warn: Windows IPEnableRouter=1 (IP forwarding enabled)');
          }
        }),
      );
      // the network's own automatic group from the start, as the Android service does
      if (control != null) {
        await _call(control, secret, 'PUT', '/proxies/select', {
          'name': 'auto-wifi',
        });
      }
    } catch (e) {
      _error = 'Не удалось запустить: $e';
      await _stop();
    } finally {
      try {
        file.deleteSync();
      } catch (_) {}
    }
  }

  Future<void> _stop() async {
    final process = _process;
    _process = null;
    _running = false;
    if (process != null) {
      process.kill();
      await process.exitCode.timeout(
        const Duration(seconds: 5),
        onTimeout: () => -1,
      );
    }
    final log = _log;
    _log = null;
    try {
      await log?.close();
    } catch (_) {}
  }

  Future<int?> _freePort() async {
    try {
      final s = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final port = s.port;
      await s.close();
      return port;
    } catch (_) {
      return null;
    }
  }

  /// the port of the core's local control, as the config names it
  int? _controlPort(String config) {
    try {
      final c = jsonDecode(config) as Map;
      final api = (c['experimental'] as Map)['clash_api'] as Map;
      return int.parse('${api['external_controller']}'.split(':').last);
    } catch (_) {
      return null;
    }
  }

  Future<bool> _taken(int port) async {
    try {
      final s = await ServerSocket.bind(InternetAddress.loopbackIPv4, port);
      await s.close();
      return false;
    } catch (_) {
      return true;
    }
  }

  Future<bool> _answers(int port, String secret) async {
    try {
      return await _call(port, secret, 'GET', '/version') == 200;
    } catch (_) {
      return false;
    }
  }

  Future<int> _call(
    int port,
    String secret,
    String method,
    String path, [
    Object? body,
  ]) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 2)
      ..findProxy = ((_) => 'DIRECT');
    try {
      final req = await client.openUrl(
        method,
        Uri.parse('http://127.0.0.1:$port$path'),
      );
      req.headers.set('Authorization', 'Bearer $secret');
      if (body != null) {
        req.headers.contentType = ContentType.json;
        req.write(jsonEncode(body));
      }
      final res = await req.close().timeout(const Duration(seconds: 3));
      await res.drain<void>();
      return res.statusCode;
    } finally {
      client.close(force: true);
    }
  }
}
