import 'package:avet/update/update.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// The questions Mini asks by itself, and the look for a newer build behind one of them.

Future<bool> _ask(
  BuildContext context,
  String title,
  String words,
  String yes,
) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(words),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Позже'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(yes),
          ),
        ],
      ),
    ) ==
    true;

Future<bool> askAboutBattery(BuildContext context) => _ask(
  context,
  'Чтобы VPN не выключался',
  'Разрешите работу без ограничений батареи, иначе телефон может выключить VPN в фоне.',
  'Разрешить',
);

Future<bool> askAboutUpdate(BuildContext context, UpdateInfo info) => _ask(
  context,
  'Вышла версия ${info.version}',
  info.notes.isEmpty ? 'Обновить AVET Mini?' : info.notes,
  'Обновить',
);

/// The newer build, looked for when two days passed since the last look; null otherwise.
Future<UpdateInfo?> newBuild() async {
  try {
    final dir = await const MethodChannel(
      'avet/vpn',
    ).invokeMethod<String>('dir');
    if (dir == null) return null;
    return await Updates.dailyCheck(dir, every: const Duration(days: 2));
  } catch (_) {
    return null;
  }
}
