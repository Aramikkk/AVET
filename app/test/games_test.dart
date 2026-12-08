import 'dart:convert';
import 'dart:io';

import 'package:avet/config/config_builder.dart';
import 'package:avet/platform/windows_config.dart';
import 'package:avet/routing/games.dart';
import 'package:avet/subscription/links.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, Object?> _config() => {
  'route': {
    'rules': [
      {'action': 'sniff'},
      {'protocol': 'dns', 'action': 'hijack-dns'},
      {
        'domain_suffix': ['ads.example'],
        'action': 'reject',
      },
      {
        'domain_suffix': ['blocked.example'],
        'action': 'route',
        'outbound': 'select',
      },
    ],
    'final': 'select',
  },
};

/// where a program would go by the rules that name programs: the first that takes it
String? _way(Map<String, Object?> config, String path) {
  for (final r in (config['route']! as Map)['rules'] as List) {
    final patterns = (r as Map)['process_path_regex'];
    if (patterns is! List) continue;
    for (final p in patterns) {
      var s = '$p';
      final loose = s.startsWith('(?i)');
      if (loose) s = s.substring(4);
      if (RegExp(s, caseSensitive: !loose).hasMatch(path)) {
        return '${r['outbound']}';
      }
    }
  }
  return null;
}

void main() {
  test('game programs and games go direct, wherever they are installed', () {
    final c = _config();
    Games.route(c);
    for (final path in [
      r'C:\Program Files (x86)\Steam\steam.exe',
      r'C:\Program Files (x86)\Steam\bin\cef\cef.win64\steamwebhelper.exe',
      r'E:\SteamLibrary\steamapps\common\dota 2 beta\game\bin\win64\dota2.exe',
      r'D:\Epic Games\Fortnite\FortniteClient-Win64-Shipping.exe',
      r'C:\Riot Games\VALORANT\live\VALORANT.exe',
      r'C:\ProgramData\Battle.net\Agent\Agent.8000\Agent.exe',
      r'D:\Overwatch\_retail_\Overwatch.exe',
      r'C:\XboxGames\Halo\Content\halo.exe',
      r'C:\Games\Tanki\win64\Tanki.exe',
      r'D:\games\Some Game\game.exe',
      r'C:\ProgramData\Lesta\GameCenter\lgc.exe',
    ]) {
      expect(_way(c, path), 'direct', reason: path);
    }
    for (final path in [
      r'C:\Program Files\Google\Chrome\Application\chrome.exe',
      r'C:\Users\a\AppData\Roaming\Telegram Desktop\Telegram.exe',
      r'C:\Users\a\Downloads\steamsetup-fake.exe',
    ]) {
      expect(_way(c, path), isNull, reason: path);
    }
  });

  test('Discord and Roblox stay on the VPN', () {
    final c = _config();
    Games.route(c);
    expect(
      _way(c, r'C:\Users\a\AppData\Local\Discord\app-1.0\Discord.exe'),
      'select',
    );
    expect(
      _way(
        c,
        r'C:\Users\a\AppData\Local\Roblox\Versions\v1\RobloxPlayerBeta.exe',
      ),
      'select',
    );
  });

  test(
    'where nothing is blocked (abroad), there is nothing to keep on the VPN',
    () {
      final c = _config();
      Games.route(c, keepBlocked: false);
      expect(jsonEncode(c), isNot(contains('discord')));
      expect(_way(c, r'C:\Program Files (x86)\Steam\steam.exe'), 'direct');
    },
  );

  test('the rules stand after the refusals and before the other routes', () {
    final c = _config();
    Games.route(c);
    final rules = (c['route']! as Map)['rules'] as List;
    expect((rules[2] as Map)['action'], 'reject');
    expect((rules.last as Map)['domain_suffix'], ['blocked.example']);
  });

  test("the player's own game: its folder, but not a common one", () {
    final c = _config();
    Games.route(
      c,
      own: [r'D:\Soft\My Game (x64)\run.exe', r'C:\Users\a\Downloads\one.exe'],
    );
    expect(_way(c, r'D:\Soft\My Game (x64)\bin\game.exe'), 'direct');
    expect(_way(c, r'C:\Users\a\Downloads\one.exe'), 'direct');
    expect(_way(c, r'C:\Users\a\Downloads\other.exe'), isNull);
  });

  final core = File('../core/bin/avet-core.exe');
  test(
    'the core takes a config with them',
    () async {
      final servers = Links.parseSubscription(
        'trojan://p@a.example.com:443#Germany',
      );
      final built = ConfigBuilder.buildForNetworks(
        wifi: servers,
        mobile: servers,
        controlSecret: 's',
      );
      Games.route(built, own: [r'D:\Soft\My Game (x64)\run.exe']);
      final dir = Directory.systemTemp.createTempSync('avet');
      final file = File('${dir.path}/c.json')
        ..writeAsStringSync(windowsConfig(jsonEncode(built)));
      final r = await Process.run(core.absolute.path, [
        'check',
        '-c',
        file.path,
        '-D',
        dir.path,
      ]);
      expect(r.exitCode, 0, reason: '${r.stdout}${r.stderr}');
    },
    skip: core.existsSync() ? false : 'no core built',
  );
}
