import 'package:avet/platform/window_chrome.dart';
import 'package:flutter/services.dart';

/// The names the apps go by in the pictures: a package's well-known name, or the label the system gives the app whose uid
/// the core names a connection by.
abstract final class AppNames {
  static const _channel = MethodChannel('avet/vpn');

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

  static void seen(String app, String path) => _paths[app] = path;

  /// Loads Android package labels for displaying the user's selected apps.
  static Future<void> loadInstalledLabels() async {
    try {
      final apps = await _channel.invokeListMethod<Map<Object?, Object?>>(
        'installedApps',
      );
      for (final app in apps ?? const <Map<Object?, Object?>>[]) {
        final pkg = app['pkg'];
        final label = app['label'];
        if (pkg is String && label is String && label.isNotEmpty) {
          _resolved[pkg] = label;
        }
      }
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

  /// Asks the system for the labels of the uids among [apps], and for the icons of the programs (once each); true when
  /// something new came.
  static Future<bool> resolve(Iterable<String> apps) async {
    final programs = {
      for (final a in apps)
        if (needs(a) && !_isUid(a)) a,
    };
    _asked.addAll(programs);
    var drawn = false;
    for (final a in programs) {
      final icon = await programIcon(_paths[a]!);
      if (icon != null) {
        _icons[a] = icon;
        drawn = true;
      }
    }
    final uids = {
      for (final a in apps)
        if (needs(a) && _isUid(a)) a,
    };
    if (uids.isEmpty) return drawn;
    _asked.addAll(uids);
    try {
      final got = await _channel.invokeMapMethod<String, String>('appLabels', {
        'uids': [for (final u in uids) int.parse(u)],
      });
      if (got == null) {
        _asked.removeAll(uids);
        return false;
      }
      if (got.isEmpty) return false;
      _resolved.addAll(got);
      try {
        final icons = await _channel.invokeMapMethod<String, Uint8List>(
          'appIcons',
          {
            'uids': [for (final u in uids) int.parse(u)],
          },
        );
        if (icons != null) _icons.addAll(icons);
      } catch (_) {}
      return true;
    } catch (_) {
      // the system did not answer (the screen was not ready): asked again next time
      _asked.removeAll(uids);
      return false;
    }
  }
}
