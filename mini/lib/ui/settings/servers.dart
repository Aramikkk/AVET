import 'package:avet/data/country_names.dart';
import 'package:avet/state/engine.dart';
import 'package:avet/ui/glass.dart';
import 'package:avet/ui/settings/parts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Which countries take part, for Wi-Fi and for mobile data apart.
class ServersPage extends ConsumerStatefulWidget {
  const ServersPage({super.key});

  @override
  ConsumerState<ServersPage> createState() => _ServersPageState();
}

class _ServersPageState extends ConsumerState<ServersPage> {
  bool _mobile = false;

  static String _flag(String code) => String.fromCharCodes([
    for (final c in code.codeUnits) 0x1F1E6 + c - 0x41,
  ]);

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(engineProvider);
    final engine = ref.read(engineProvider.notifier);
    final r = s.rules;
    final codes =
        <String>{for (final x in s.servers) countryOfTag('${x['tag']}')}
            .where(
              (c) => countryNamesRu[c] != null && Engine.regionLeaves(c, r),
            )
            .toList()
          ..sort((a, b) => countryNamesRu[a]!.compareTo(countryNamesRu[b]!));
    bool isOn(String code) => s.subs.any(
      (x) => !(_mobile ? x.offLteOr(r) : x.offOr(r)).contains(code),
    );
    void set(String code, bool on) {
      for (final x in s.subs) {
        engine.setSubscriptionCountry(x.url, code, on, mobile: _mobile);
        // (mobile data has two kinds, whitelist and ordinary: one switch here for both)
        if (_mobile) {
          engine.setSubscriptionCountry(
            x.url,
            code,
            on,
            mobile: true,
            spare: true,
          );
        }
      }
    }

    return SettingsPage(
      title: 'Серверы',
      children: [
        const Caption('Какие серверы брать'),
        GlassCard(
          children: [
            Chips<int>(
              values: const [0, 1, 2],
              label: (v) =>
                  const ['Весь мир', 'Только Европа', 'Все, кроме СНГ'][v],
              value: r.europeOnly
                  ? 1
                  : r.cisOnly
                  ? 2
                  : 0,
              onChanged: (v) {
                if (v == 1) {
                  engine.setRules(r.copyWith(europeOnly: true, cisOnly: false));
                  return;
                }
                if (r.europeOnly) {
                  engine.setRules(r.copyWith(europeOnly: false));
                }
                engine.setWithoutCis(v == 2);
              },
            ),
          ],
        ),
        if (!r.europeOnly && !r.cisOnly)
          const Caption(
            'Авто может выбрать сервер в России: тогда заблокированные сайты через него не откроются.',
          ),
        const Caption('Страны'),
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(value: false, label: Text('Wi-Fi')),
            ButtonSegment(value: true, label: Text('LTE')),
          ],
          selected: {_mobile},
          onSelectionChanged: (v) => setState(() => _mobile = v.first),
        ),
        const SizedBox(height: 10),
        if (codes.isEmpty)
          Text(
            'Страны появятся после добавления подписки.',
            style: TextStyle(color: soft(context)),
          )
        else
          GlassCard(
            children: [
              for (final c in codes)
                SwitchListTile(
                  secondary: Text(
                    _flag(c),
                    style: const TextStyle(fontSize: 18),
                  ),
                  title: Text(countryNamesRu[c]!),
                  value: isOn(c),
                  onChanged: (v) => set(c, v),
                ),
            ],
          ),
      ],
    );
  }
}
