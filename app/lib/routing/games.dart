import 'package:avet/config/config_builder.dart';

/// The game mode of the computer: the game programs (the shops that install and start games) and the games go direct,
/// by where their files are, on whatever disk.
abstract final class Games {
  /// folders games and their programs are installed in
  static const _folders = [
    'Steam',
    'SteamLibrary',
    'steamapps',
    'Epic Games',
    'Riot Games',
    'Battle.net',
    'Blizzard Entertainment',
    'Overwatch',
    'World of Warcraft',
    'Diablo III',
    'Diablo IV',
    'Hearthstone',
    'StarCraft II',
    'Call of Duty',
    'Ubisoft',
    'EA Games',
    'Electronic Arts',
    'Origin Games',
    'GOG Galaxy',
    'GOG Games',
    'Rockstar Games',
    'XboxGames',
    'Lesta',
    'Wargaming.net',
    'Games',
    'VK Play',
    'GameCenter',
    'Battlestate Games',
    'BsgLauncher',
    'HoYoPlay',
    'Genshin Impact',
    'Warframe',
  ];

  /// the programs by their file's name, wherever they are
  static const _programs = [
    'steam',
    'steamwebhelper',
    'steamservice',
    'EpicGamesLauncher',
    'EpicWebHelper',
    'Battle.net',
    'RiotClientServices',
    'EADesktop',
    'EABackgroundService',
    'UbisoftConnect',
    'upc',
    'GalaxyClient',
    'lgc',
    'wgc',
  ];

  /// in Russia these do not work without the VPN
  static const _blockedPrograms = [
    'Discord',
    'DiscordPTB',
    'DiscordCanary',
    'RobloxPlayerBeta',
    'RobloxPlayerLauncher',
    'RobloxStudioBeta',
  ];
  static const _blockedSites = [
    'discord.com',
    'discord.gg',
    'discordapp.com',
    'discordapp.net',
    'discord.media',
    'roblox.com',
    'rbxcdn.com',
  ];

  /// folders anything may lie in: a game picked there is named by its own file only
  static const _common = [
    'downloads',
    'desktop',
    'documents',
    'program files',
    'program files (x86)',
    'windows',
    'system32',
    'users',
  ];

  static String _named(List<String> programs) =>
      '(?i)\\\\(${programs.map(RegExp.escape).join('|')})\\.exe\$';

  static String _inside(String folder) =>
      '(?i)\\\\${RegExp.escape(folder)}\\\\';

  /// the pattern for a game the player added by its file
  static String _ownPattern(String file) {
    final path = file.replaceAll('/', '\\');
    final cut = path.lastIndexOf('\\');
    final folder = cut < 0 ? '' : path.substring(0, cut);
    final name = folder.substring(folder.lastIndexOf('\\') + 1).toLowerCase();
    // (a disk's root, or a folder of everything)
    if (!folder.contains('\\') || _common.contains(name)) {
      return '(?i)^${RegExp.escape(path)}\$';
    }
    return '(?i)^${RegExp.escape(folder)}\\\\';
  }

  /// [config] with the game mode's rules: after what is refused, before everything else that chooses a way.
  /// [own] are the games the player added. With [keepBlocked] what does not work without the VPN in Russia keeps it.
  static void route(
    Map<String, Object?> config, {
    List<String> own = const [],
    bool keepBlocked = true,
  }) {
    final route = config['route']! as Map<String, Object?>;
    final rules = List<Object?>.of(route['rules']! as List);
    final at = rules.indexWhere((r) => (r as Map)['action'] == 'route');
    rules.insertAll(at < 0 ? rules.length : at, [
      if (keepBlocked) ...[
        {
          'process_path_regex': [_named(_blockedPrograms)],
          'action': 'route',
          'outbound': ConfigBuilder.selectTag,
        },
        {
          'domain_suffix': _blockedSites,
          'action': 'route',
          'outbound': ConfigBuilder.selectTag,
        },
      ],
      {
        'process_path_regex': [
          _named(_programs),
          for (final f in _folders) _inside(f),
          for (final f in own) _ownPattern(f),
        ],
        'action': 'route',
        'outbound': ConfigBuilder.directTag,
      },
    ]);
    route['rules'] = rules;
  }
}
