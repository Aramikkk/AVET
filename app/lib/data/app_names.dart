import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:avet/platform/window_chrome.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';

/// The names the apps go by in the pictures: a package's well-known name, or the label the system gives the app whose uid
/// the core names a connection by.
abstract final class AppNames {
  static const _channel = MethodChannel('avet/vpn');

  /// Canonical decoded pixel width shared by every tab so Flutter's ImageCache never re-decodes the same icon per size.
  static const int iconCachePx = 96;

  static const int _maxCachedIcons = 200;
  static const int _trimIconsTo = 160;

  static const _known = {
    'org.telegram.messenger': 'Telegram',
    'org.telegram.messenger.web': 'Telegram',
    'com.instagram.android': 'Instagram',
    'com.whatsapp': 'WhatsApp',
    'com.google.android.youtube': 'YouTube',
    'com.android.chrome': 'Chrome',
    'com.yandex.browser': 'Яндекс Браузер',
    'com.vkontakte.android': 'ВКонтакте',
    'com.openai.chatgpt': 'ChatGPT',
    'com.anthropic.claude': 'Claude',
  };

  /// programs of Windows whose file's name is not what they are called
  static const _programs = {
    'chrome': 'Chrome',
    'msedge': 'Edge',
    'msedgewebview2': 'Edge WebView',
    'firefox': 'Firefox',
    'browser': 'Яндекс Браузер',
    'opera': 'Opera',
    'brave': 'Brave',
    'telegram': 'Telegram',
    'discord': 'Discord',
    'whatsapp': 'WhatsApp',
    'code': 'VS Code',
    'steam': 'Steam',
    'steamwebhelper': 'Steam',
    'epicgameslauncher': 'Epic Games',
    'claude': 'Claude',
    'svchost': 'Windows',
    'explorer': 'Проводник',
  };

  static final _resolved = <String, String>{};
  static final _asked = <String>{};
  static final _icons = <String, Uint8List>{};

  /// where the programs of a computer seen in the connections are: their icons are read from there
  static final _paths = <String, String>{};

  static String? _cacheDir;
  static Future<void> _writeQueue = Future<void>.value();

  static File? get _labelsFile =>
      _cacheDir == null ? null : File('$_cacheDir/app_cache/labels.json');

  static Directory? get _iconsDir =>
      _cacheDir == null ? null : Directory('$_cacheDir/app_cache/icons');

  static String _iconFileName(String key) =>
      'b64_${base64Url.encode(utf8.encode(key))}.png';

  static String? _decodeIconKey(String name) {
    if (!name.endsWith('.png')) return null;
    final stem = name.substring(0, name.length - 4);
    if (stem.startsWith('b64_')) {
      return utf8.decode(base64Url.decode(stem.substring(4)));
    }
    return Uri.decodeComponent(stem);
  }

  /// Shared image provider for an icon PNG so all screens hit the exact same ImageCache entry.
  static ImageProvider iconProvider(Uint8List bytes) =>
      ResizeImage.resizeIfNeeded(iconCachePx, null, MemoryImage(bytes));

  static void seen(String app, String path) => _paths[app] = path;

  @visibleForTesting
  static void resetForTest() {
    _resolved.clear();
    _asked.clear();
    _icons.clear();
    _paths.clear();
    _cacheDir = null;
  }

  /// Synchronously hydrates cached app labels and PNG icons from disk (without marking them asked, so fresh metadata
  /// is still checked once per session in the background), then warms Flutter's ImageCache.
  static void initCache(String dir) {
    _cacheDir = dir;
    try {
      final lf = _labelsFile;
      if (lf != null && lf.existsSync()) {
        final raw = jsonDecode(lf.readAsStringSync());
        if (raw is Map) {
          raw.forEach((k, v) {
            if (k is String && v is String && v.isNotEmpty) {
              _resolved[k] = v;
            }
          });
        }
      }
    } catch (_) {}
    try {
      final idir = _iconsDir;
      if (idir != null && idir.existsSync()) {
        for (final entity in idir.listSync()) {
          if (entity is! File) continue;
          try {
            final name = entity.uri.pathSegments.isEmpty
                ? ''
                : entity.uri.pathSegments.last;
            final key = _decodeIconKey(name);
            if (key == null || key.isEmpty) continue;
            final bytes = entity.readAsBytesSync();
            if (_isPng(bytes)) {
              _icons[key] = bytes;
            }
          } catch (_) {
            // Skip malformed or unreadable individual cache entries without aborting the rest.
          }
        }
      }
    } catch (_) {}
    if (_icons.isNotEmpty) {
      unawaited(warmIcons(_icons.values, limit: 60));
    }
  }

  static bool _isPng(Uint8List b) =>
      b.length >= 8 &&
      b[0] == 0x89 &&
      b[1] == 0x50 &&
      b[2] == 0x4E &&
      b[3] == 0x47;

  /// Pre-decodes up to [limit] valid PNG icons into Flutter's ImageCache with a short safety timeout.
  static Future<void> warmIcons(
    Iterable<Uint8List> list, {
    int limit = 60,
  }) async {
    try {
      PaintingBinding.instance;
    } catch (_) {
      return;
    }
    final active = <(ImageStream, ImageStreamListener)>[];
    final pending = <Future<void>>[];
    for (final bytes in list) {
      if (pending.length >= limit) break;
      if (!_isPng(bytes)) continue;
      final done = Completer<void>();
      final stream = iconProvider(bytes).resolve(ImageConfiguration.empty);
      late final ImageStreamListener listener;
      late final (ImageStream, ImageStreamListener) entry;
      void finish() {
        stream.removeListener(listener);
        active.remove(entry);
        if (!done.isCompleted) done.complete();
      }

      listener = ImageStreamListener(
        (_, _) => finish(),
        onError: (_, _) => finish(),
      );
      entry = (stream, listener);
      active.add(entry);
      stream.addListener(listener);
      pending.add(done.future);
    }
    if (pending.isEmpty) return;
    try {
      await Future.wait(pending).timeout(
        const Duration(milliseconds: 150),
        onTimeout: () => const [],
      );
    } finally {
      // Remove any listeners still pending when the timeout fires so streams never leak.
      for (final (stream, listener) in active.toList()) {
        stream.removeListener(listener);
      }
      active.clear();
    }
  }

  static Future<void> _atomicWriteBytes(File target, Uint8List bytes) async {
    final tmp = File('${target.path}.${DateTime.now().microsecondsSinceEpoch}.tmp');
    try {
      await tmp.writeAsBytes(bytes, flush: false);
      try {
        await tmp.rename(target.path);
      } catch (_) {
        if (target.existsSync()) {
          try {
            target.deleteSync();
          } catch (_) {}
        }
        await tmp.rename(target.path);
      }
    } catch (_) {
      try {
        if (tmp.existsSync()) tmp.deleteSync();
      } catch (_) {}
    }
  }

  static Future<void> _persistCache({
    Map<String, Uint8List>? newIcons,
    bool saveLabels = false,
  }) {
    final dir = _cacheDir;
    if (dir == null) return Future<void>.value();
    final labelsSnapshot = saveLabels ? jsonEncode(_resolved) : null;
    final iconsSnapshot =
        newIcons == null ? null : Map<String, Uint8List>.from(newIcons);
    _writeQueue = _writeQueue.then((_) async {
      if (_cacheDir != dir) return;
      try {
        final cacheRoot = Directory('$dir/app_cache');
        if (!cacheRoot.existsSync()) cacheRoot.createSync(recursive: true);
        if (labelsSnapshot != null) {
          await _atomicWriteBytes(
            File('$dir/app_cache/labels.json'),
            Uint8List.fromList(utf8.encode(labelsSnapshot)),
          );
        }
        if (iconsSnapshot != null && iconsSnapshot.isNotEmpty) {
          final idir = Directory('$dir/app_cache/icons');
          if (!idir.existsSync()) idir.createSync(recursive: true);
          for (final entry in iconsSnapshot.entries) {
            if (!_isPng(entry.value)) continue;
            final file = File('${idir.path}/${_iconFileName(entry.key)}');
            await _atomicWriteBytes(file, entry.value);
          }
          final entries = <(File, DateTime)>[];
          for (final entity in idir.listSync()) {
            if (entity is! File || !entity.path.endsWith('.png')) continue;
            try {
              entries.add((entity, entity.statSync().modified));
            } catch (_) {}
          }
          if (entries.length > _maxCachedIcons) {
            entries.sort((a, b) => a.$2.compareTo(b.$2));
            for (final (old, _) in entries.take(entries.length - _trimIconsTo)) {
              try {
                old.deleteSync();
              } catch (_) {}
            }
          }
        }
      } catch (_) {}
    });
    return _writeQueue;
  }

  /// Loads Android package labels for displaying the user's selected apps.
  static Future<void> loadInstalledLabels() async {
    var labelsChanged = false;
    try {
      final labels = await _channel.invokeMapMethod<String, String>(
        'installedLabels',
      );
      if (labels != null) {
        labels.forEach((pkg, label) {
          if (label.isNotEmpty && _resolved[pkg] != label) {
            _resolved[pkg] = label;
            labelsChanged = true;
          }
        });
        if (labelsChanged) unawaited(_persistCache(saveLabels: true));
        return;
      }
    } on MissingPluginException {
      // Older native host: fall back to installedApps below.
    } catch (_) {
      return;
    }
    try {
      final apps = await _channel.invokeListMethod<Map<Object?, Object?>>(
        'installedApps',
      );
      for (final app in apps ?? const <Map<Object?, Object?>>[]) {
        final pkg = app['pkg'];
        final label = app['label'];
        if (pkg is String && label is String && label.isNotEmpty) {
          if (_resolved[pkg] != label) {
            _resolved[pkg] = label;
            labelsChanged = true;
          }
        }
      }
      if (labelsChanged) unawaited(_persistCache(saveLabels: true));
    } catch (_) {}
  }

  /// An app's icon (PNG), once the system has given it.
  static Uint8List? iconOf(String app) => _icons[app];

  static bool _isUid(String app) => int.tryParse(app) != null;

  /// What an app (a package or a uid) is called.
  static String label(String app) {
    if (app.isEmpty) return 'Система';
    final named = _resolved[app] ?? _known[app];
    if (named != null) return named;
    if (_isUid(app)) return 'Приложение $app';
    // a program of Windows: by its file's name
    if (app.toLowerCase().endsWith('.exe')) {
      // (the days counted before kept the whole path)
      final file = app.substring(app.lastIndexOf(r'\') + 1);
      final name = file.substring(0, file.length - 4);
      if (name.isEmpty) return app;
      return _programs[name.toLowerCase()] ??
          name[0].toUpperCase() + name.substring(1);
    }
    final last = app.split('.').last;
    return last.isEmpty ? app : last[0].toUpperCase() + last.substring(1);
  }

  /// Whether [app] is a uid, or a program of a computer, not yet asked about.
  static bool needs(String app) =>
      (_isUid(app) || _paths.containsKey(app)) && !_asked.contains(app);

  /// Asks the system for the labels and icons of the uids among [apps], and for the icons of the programs (once each);
  /// true when something new or changed came.
  static Future<bool> resolve(Iterable<String> apps) async {
    var changed = false;
    var labelsDirty = false;
    final freshIcons = <String, Uint8List>{};

    final programs = {
      for (final a in apps)
        if (needs(a) && !_isUid(a)) a,
    };
    _asked.addAll(programs);
    for (final a in programs) {
      final icon = await programIcon(_paths[a]!);
      if (icon != null && (_icons[a] == null || !listEquals(_icons[a], icon))) {
        _icons[a] = icon;
        freshIcons[a] = icon;
        changed = true;
      }
    }

    final uids = {
      for (final a in apps)
        if (needs(a) && _isUid(a)) a,
    };
    if (uids.isEmpty) {
      if (freshIcons.isNotEmpty) {
        await warmIcons(freshIcons.values);
        unawaited(_persistCache(newIcons: freshIcons));
      }
      return changed;
    }

    _asked.addAll(uids);
    try {
      final uidList = [for (final u in uids) int.parse(u)];
      Map<String, String>? gotLabels;
      Map<String, Uint8List>? gotIcons;
      try {
        final meta = await _channel.invokeMapMethod<Object?, Object?>(
          'appMeta',
          {'uids': uidList},
        );
        if (meta == null) {
          _asked.removeAll(uids);
          if (freshIcons.isNotEmpty) {
            await warmIcons(freshIcons.values);
            unawaited(_persistCache(newIcons: freshIcons));
          }
          return changed;
        }
        final rawLabels = meta['labels'];
        final rawIcons = meta['icons'];
        gotLabels = {
          if (rawLabels is Map)
            for (final e in rawLabels.entries)
              if (e.key is String && e.value is String)
                e.key as String: e.value as String,
        };
        gotIcons = {
          if (rawIcons is Map)
            for (final e in rawIcons.entries)
              if (e.key is String && e.value is Uint8List)
                e.key as String: e.value as Uint8List,
        };
      } on MissingPluginException {
        gotLabels = await _channel.invokeMapMethod<String, String>(
          'appLabels',
          {'uids': uidList},
        );
        if (gotLabels == null) {
          _asked.removeAll(uids);
          if (freshIcons.isNotEmpty) {
            await warmIcons(freshIcons.values);
            unawaited(_persistCache(newIcons: freshIcons));
          }
          return changed;
        }
        if (gotLabels.isNotEmpty) {
          try {
            gotIcons = await _channel.invokeMapMethod<String, Uint8List>(
              'appIcons',
              {'uids': uidList},
            );
          } catch (_) {}
        }
      }

      if (gotLabels.isEmpty && (gotIcons == null || gotIcons.isEmpty)) {
        if (freshIcons.isNotEmpty) {
          await warmIcons(freshIcons.values);
          unawaited(_persistCache(newIcons: freshIcons));
        }
        return changed;
      }

      gotLabels.forEach((k, v) {
        if (_resolved[k] != v) {
          _resolved[k] = v;
          labelsDirty = true;
          changed = true;
        }
      });
      gotIcons?.forEach((k, bytes) {
        // Keep the existing Uint8List instance when unchanged so Flutter's ImageCache key stays stable.
        if (_icons[k] == null || !listEquals(_icons[k], bytes)) {
          _icons[k] = bytes;
          freshIcons[k] = bytes;
          changed = true;
        }
      });

      if (freshIcons.isNotEmpty) {
        await warmIcons(freshIcons.values);
      }
      if (labelsDirty || freshIcons.isNotEmpty) {
        unawaited(
          _persistCache(newIcons: freshIcons, saveLabels: labelsDirty),
        );
      }
      return changed;
    } catch (_) {
      // the system did not answer (the screen was not ready): asked again next time
      _asked.removeAll(uids);
      if (freshIcons.isNotEmpty) {
        await warmIcons(freshIcons.values);
        unawaited(_persistCache(newIcons: freshIcons));
      }
      return changed;
    }
  }
}
