import 'dart:async';

import 'package:avet/ui/glass.dart';
import 'package:avet/ui/settings/parts.dart';
import 'package:avet/update/update.dart';
import 'package:flutter/material.dart';

/// The installed build, a look for a newer one, and its download and install.
class UpdatesPage extends StatefulWidget {
  const UpdatesPage({super.key, this.look = Updates.latest});

  final Future<UpdateInfo?> Function() look;

  @override
  State<UpdatesPage> createState() => _UpdatesPageState();
}

class _UpdatesPageState extends State<UpdatesPage> {
  InstalledVersion? _have;
  UpdateInfo? _newer;
  String _words = 'Проверяю…';
  bool _busy = true;
  double? _done;

  @override
  void initState() {
    super.initState();
    unawaited(_check());
  }

  void _say(String words, {bool busy = false}) {
    if (mounted) {
      setState(() {
        _words = words;
        _busy = busy;
        _done = null;
      });
    }
  }

  Future<void> _check() async {
    _say('Проверяю…', busy: true);
    try {
      _have = await Updates.installed();
      final info = await widget.look();
      _newer = info != null && info.isNewerThan(_have!.code) ? info : null;
      _say(
        info == null
            ? 'Обновления для Mini ещё не выходили'
            : _newer == null
            ? 'У вас последняя версия'
            : 'Вышла версия ${info.version}',
      );
    } catch (_) {
      _say('Не получилось проверить: нет связи');
    }
  }

  Future<void> _get() async {
    final info = _newer!;
    _say('Скачиваю…', busy: true);
    try {
      final file = await Updates.download(
        info,
        onProgress: (v) {
          if (mounted) setState(() => _done = v);
        },
      );
      final said = await Updates.install(file);
      _say(switch (said) {
        'ok' => 'Подтвердите установку',
        'permission' => 'Разрешите установку и нажмите ещё раз',
        _ => 'Не получилось установить',
      });
    } catch (_) {
      _say('Не получилось скачать');
    }
  }

  @override
  Widget build(BuildContext context) => SettingsPage(
    title: 'Обновления',
    children: [
      GlassCard(
        children: [
          ListTile(
            title: Text(_words),
            subtitle: Text(
              _have == null || _have!.name.isEmpty
                  ? 'AVET Mini'
                  : 'Установлена ${_have!.name} (${_have!.code})',
            ),
          ),
          if (_busy)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
              child: LinearProgressIndicator(value: _done),
            ),
          if (_newer != null && _newer!.notes.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Text(
                _newer!.notes,
                style: TextStyle(color: soft(context)),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
            child: FilledButton(
              onPressed: _busy
                  ? null
                  : () => unawaited(_newer == null ? _check() : _get()),
              child: Text(
                _newer == null ? 'Проверить' : 'Скачать и установить',
              ),
            ),
          ),
        ],
      ),
    ],
  );
}
