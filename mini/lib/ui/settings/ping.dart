import 'package:avet/state/engine.dart';
import 'package:avet/ui/glass.dart';
import 'package:avet/ui/settings/parts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class PingPage extends ConsumerWidget {
  const PingPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = ref.watch(engineProvider.select((e) => e.rules));
    final engine = ref.read(engineProvider.notifier);
    return SettingsPage(
      title: 'Пинг',
      children: [
        GlassCard(
          children: [
            SwitchListTile(
              title: const Text('Проверять при открытии'),
              value: r.pingOnOpen,
              onChanged: (v) => engine.setRules(r.copyWith(pingOnOpen: v)),
            ),
          ],
        ),
        const Caption('Проверять серверы каждые'),
        GlassCard(
          children: [
            Chips<int>(
              values: const [1, 3, 5, 10],
              label: (v) => '$v мин',
              value: r.pingEvery,
              onChanged: (v) => engine.setRules(r.copyWith(pingEvery: v)),
            ),
          ],
        ),
        const Caption('Сколько ждать ответа на Wi-Fi'),
        GlassCard(
          children: [
            Chips<int>(
              values: const [5, 10, 30, 60],
              label: (v) => '$v с',
              value: r.pingTimeout,
              onChanged: (v) => engine.setRules(r.copyWith(pingTimeout: v)),
            ),
          ],
        ),
        const Caption('Сколько ждать ответа на LTE'),
        GlassCard(
          children: [
            Chips<int>(
              values: const [10, 30, 60, 90],
              label: (v) => '$v с',
              value: r.pingTimeoutLte,
              onChanged: (v) => engine.setRules(r.copyWith(pingTimeoutLte: v)),
            ),
          ],
        ),
      ],
    );
  }
}
