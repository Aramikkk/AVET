import 'dart:async';

import 'package:avet/state/engine.dart';
import 'package:avet/ui/glass.dart';
import 'package:avet/ui/settings/parts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class GeneralPage extends ConsumerStatefulWidget {
  const GeneralPage({super.key});

  @override
  ConsumerState<GeneralPage> createState() => _GeneralPageState();
}

class _GeneralPageState extends ConsumerState<GeneralPage>
    with WidgetsBindingObserver {
  /// whether the system lets the app work with no battery limits (asked again on the way back from its window)
  bool? _free;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_look());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_look());
  }

  Future<void> _look() async {
    final free = await ref.read(engineProvider.notifier).batteryFree();
    if (mounted) setState(() => _free = free);
  }

  @override
  Widget build(BuildContext context) {
    final r = ref.watch(engineProvider.select((e) => e.rules));
    final engine = ref.read(engineProvider.notifier);
    return SettingsPage(
      title: 'Общие',
      children: [
        GlassCard(
          children: [
            SwitchListTile(
              title: const Text('Включать после перезагрузки'),
              value: r.boot,
              onChanged: (v) => engine.setRules(r.copyWith(boot: v)),
            ),
            ListTile(
              title: const Text('Без ограничений батареи'),
              subtitle: Text(
                _free == true
                    ? 'Разрешено: телефон не будет выключать VPN'
                    : 'Чтобы телефон не выключал VPN в фоне',
              ),
              trailing: _free == true
                  ? Icon(Icons.check_rounded, color: accentInk(context))
                  : const Icon(Icons.chevron_right_rounded),
              onTap: _free == true
                  ? null
                  : () => unawaited(engine.askBattery()),
            ),
          ],
        ),
        const Caption('Оформление'),
        GlassCard(
          children: [
            Chips<int>(
              values: [for (var i = 0; i < MiniLook.all.length; i++) i],
              label: (v) => MiniLook.all[v].name,
              avatar: (v) {
                final look = MiniLook.all[v];
                final dark = Theme.of(context).brightness == Brightness.dark;
                return Container(
                  width: 11,
                  height: 11,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: look.kind == 'm3'
                        ? (dark
                              ? const Color(0xFFE2E2E2)
                              : const Color(0xFF2B2B2B))
                        : look.accent,
                    border: Border.all(
                      color: (dark ? Colors.white : Colors.black).withValues(
                        alpha: .20,
                      ),
                      width: 0.7,
                    ),
                  ),
                );
              },
              value: r.miniLook,
              onChanged: (v) => engine.setRules(r.copyWith(miniLook: v)),
            ),
          ],
        ),
        const SizedBox(height: 12),
        const Caption('Тема'),
        GlassCard(
          children: [
            Chips<int>(
              values: const [0, 1, 2],
              label: (v) => const ['Системная', 'Светлая', 'Тёмная'][v],
              value: r.theme,
              onChanged: (v) => engine.setRules(r.copyWith(theme: v)),
            ),
          ],
        ),
      ],
    );
  }
}
