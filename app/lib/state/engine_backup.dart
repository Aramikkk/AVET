part of 'engine.dart';

/// Parsed backup bundle (v2 with optional subscriptions, or legacy v1 plain rules JSON).
typedef ParsedBackup = ({
  RuleSettings rules,
  List<Map<String, Object?>> subs,
  int version,
});

/// Full backup export/import helpers (clipboard JSON and `.avet` files) extracted from [Engine].
extension EngineBackup on Engine {
  /// Encodes a backup bundle (`avet_backup: 2`), optionally including subscriptions.
  /// Passwords (`sharePass`), automation keys (`automationKey`), and WireGuard keys are never included; cached server bodies are omitted for URL subs.
  String exportBackupJson({bool includeSubs = false}) {
    final rulesJson = Map<String, Object?>.of(_state.rules.toJson())
      ..remove('sharePass')
      ..remove('automationKey');
    final bundle = <String, Object?>{
      'avet_backup': 2,
      'rules': rulesJson,
      if (includeSubs) 'subs': [for (final s in _state.subs) _subBackupEntry(s)],
    };
    return jsonEncode(bundle);
  }

  static Map<String, Object?> _subBackupEntry(SubInfo s) => {
    'url': s.url,
    if (s.title != null) 'title': s.title,
    if (s.custom != null) 'custom': s.custom,
    'enabled': s.enabled,
    'hours': s.hours,
    'agent': s.agent,
    'bs': s.bs,
    if (s.spares != null) 'spares': s.spares,
    if (s.off != null) 'off': s.off,
    if (s.offLte != null) 'offLte': s.offLte,
    if (s.offSpare != null) 'offSpare': s.offSpare,
    // Keep body only for local pasted server lists (`text:`); URL subscriptions re-fetch fresh servers.
    if (s.url.startsWith('text:') && s.body.isNotEmpty) 'body': s.body,
  };

  /// Parses either a v2 bundle (`avet_backup: 2`) or a legacy v1 plain `RuleSettings` map.
  /// Returns null on invalid JSON or unrecognized structure.
  static ParsedBackup? parseBackupJson(String raw) {
    try {
      final decoded = jsonDecode(raw.trim());
      if (decoded is! Map) return null;
      final ver = decoded['avet_backup'];
      if (ver == 2 && decoded['rules'] is Map) {
        final rulesMap = decoded['rules'] as Map;
        final subs = <Map<String, Object?>>[];
        final rawSubs = decoded['subs'];
        if (rawSubs is List) {
          for (final item in rawSubs) {
            if (item is Map && '${item['url'] ?? ''}'.trim().isNotEmpty) {
              subs.add({
                for (final e in item.entries) '${e.key}': e.value,
              });
            }
          }
        }
        return (
          rules: RuleSettings.fromJson(rulesMap),
          subs: subs,
          version: 2,
        );
      }
      if (decoded.containsKey('strategy')) {
        return (
          rules: RuleSettings.fromJson(decoded),
          subs: const [],
          version: 1,
        );
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Restores rules (and optionally missing subscriptions) from [raw].
  /// Returns the number of newly added subscriptions.
  Future<int> importBackup(String raw, {bool importSubs = true}) async {
    final parsed = parseBackupJson(raw);
    if (parsed == null) return 0;
    var nextRules = parsed.rules;
    // Never silently expose an unauthenticated LAN proxy after restoring a password-stripped backup:
    // keep the device's existing sharePass if set, otherwise turn sharing off until the user enables it.
    if (_state.rules.sharePass.isNotEmpty) {
      nextRules = nextRules.copyWith(sharePass: _state.rules.sharePass);
    } else if (nextRules.sharing && nextRules.sharePass.isEmpty) {
      nextRules = nextRules.copyWith(sharing: false);
    }
    if (_state.rules.automationKey.isNotEmpty) {
      nextRules = nextRules.copyWith(
        automationKey: _state.rules.automationKey,
      );
    } else if (nextRules.automation && nextRules.automationKey.isEmpty) {
      nextRules = nextRules.copyWith(automation: false);
    }
    if (_state.homeServers == 0 && nextRules.homeServer) {
      nextRules = nextRules.copyWith(homeServer: false);
    }
    final wasActive = _state.on || _state.phase == Phase.connecting;
    setRules(nextRules);
    if (!importSubs || parsed.subs.isEmpty) {
      if (wasActive || _state.on || _state.phase == Phase.connecting) {
        unawaited(restart());
      }
      return 0;
    }

    final subs = [..._state.subs];
    final existing = {for (final s in subs) s.url};
    final toRefresh = <String>[];
    var added = 0;
    for (final entry in parsed.subs) {
      final url = '${entry['url'] ?? ''}'.trim();
      if (url.isEmpty || existing.contains(url)) continue;
      try {
        final info = SubInfo.fromJson(entry);
        existing.add(url);
        subs.add(info);
        added++;
        if (!url.startsWith('text:')) toRefresh.add(url);
      } catch (_) {}
    }
    if (added > 0) {
      _apply(subs);
      _saveSubs();
      unawaited(() async {
        for (final url in toRefresh) {
          await updateSubscription(url, notify: false);
        }
        if (wasActive || _state.on || _state.phase == Phase.connecting) {
          await restart();
        }
      }());
    } else if (wasActive || _state.on || _state.phase == Phase.connecting) {
      unawaited(restart());
    }
    return added;
  }

  /// Writes a `.avet` backup file into the user's Downloads folder.
  Future<String> exportBackupToFile({bool includeSubs = false}) async {
    final now = DateTime.now();
    String p2(int n) => n.toString().padLeft(2, '0');
    final stamp =
        '${now.year}${p2(now.month)}${p2(now.day)}-${p2(now.hour)}${p2(now.minute)}';
    final file = File('$_dir/AVET-backup-$stamp.avet');
    try {
      await file.writeAsString(exportBackupJson(includeSubs: includeSubs));
      final out =
          await _vpn.invokeMethod<String>('saveToDownloads', {
            'path': file.path,
          }) ??
          'error';
      return out;
    } catch (e) {
      return 'error:$e';
    } finally {
      try {
        if (file.existsSync()) file.deleteSync();
      } catch (_) {}
    }
  }

  /// Opens the platform file picker for `.avet` / `.json` and returns UTF-8 contents (or null when cancelled).
  Future<String?> pickBackupContent() async {
    try {
      if (onComputer) {
        final path = await pickBackupFilePath();
        if (path == null || path.isEmpty) return null;
        return await File(path).readAsString();
      }
      return await _vpn.invokeMethod<String>('pickBackupFile');
    } catch (_) {
      return null;
    }
  }
}
