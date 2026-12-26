import 'dart:io';

import 'package:avet/config/rules.dart' show Rules;
import 'package:avet/routing/routing.dart';
import 'package:avet/state/engine.dart';
import 'package:avet/ui/glass.dart';
import 'package:avet/ui/settings/apps.dart';
import 'package:avet/ui/settings/parts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// What goes through the VPN, in one choice of four (AVET keeps it as several switches).
enum Way { blocked, abroad, listed, all }

Way wayOf(RuleSettings r) => r.global || (!r.routingList && !r.blockedOnly)
    ? Way.all
    : r.blockedOnly
    ? Way.blocked
    : r.restDirect
    ? Way.listed
    : Way.abroad;

RuleSettings withWay(RuleSettings r, Way w) => switch (w) {
  Way.blocked => r.copyWith(
    global: false,
    routingList: true,
    blockedOnly: true,
    restDirect: true,
  ),
  Way.abroad => r.copyWith(
    global: false,
    routingList: true,
    blockedOnly: false,
    restDirect: false,
  ),
  Way.listed => r.copyWith(
    global: false,
    routingList: true,
    blockedOnly: false,
    restDirect: true,
  ),
  Way.all => r.copyWith(global: true),
};

const _ways = {
  Way.blocked: (
    'Только заблокированное',
    'Остальное напрямую. В мобильной сети через VPN всё, кроме российского',
  ),
  Way.abroad: ('Всё, кроме российского', 'Российское напрямую, остальное VPN'),
  Way.listed: (
    'Только по спискам',
    'Через VPN лишь то, что в списках, в любой сети',
  ),
  Way.all: ('Всё через VPN', 'Списки не действуют'),
};

/// the lists' names, as AVET says them
const _lists = {
  'blockQuic': ('QUIC (HTTP/3)', 'Не пускать: через VPN так быстрее'),
  'chinaChatDirect': ('WeChat и QQ', 'Напрямую'),
  'socialProxy': ('Соцсети', 'Instagram, Facebook, X и другие: через VPN'),
  'adultProxy': ('Сайты для взрослых', 'Закрытые в России: через VPN'),
  'blockedProxy': ('Заблокированные', 'Сайты из списка блокировок: через VPN'),
  'yandexDirect': ('Яндекс', 'Напрямую'),
  'marketsDirect': ('Маркетплейсы', 'Ozon, Wildberries и другие: напрямую'),
  'banksDirect': ('Банки', 'Российские банки: напрямую'),
  'ruAppsDirect': ('Российские приложения', 'Напрямую'),
  'aiProxy': ('Нейросети', 'ChatGPT, Claude и другие: через VPN'),
  'videoProxy': ('Видео', 'YouTube и другие: через VPN'),
};

class RoutingPage extends ConsumerStatefulWidget {
  const RoutingPage({super.key});

  @override
  ConsumerState<RoutingPage> createState() => _RoutingPageState();
}

class _RoutingPageState extends ConsumerState<RoutingPage> {
  static final _valid = RegExp(
    r'^(?=.{3,253}$)([a-z0-9а-яё]([a-z0-9а-яё-]{0,61}[a-z0-9а-яё])?\.)+[a-z0-9а-яё-]{2,}$',
  );
  final _domain = TextEditingController();
  bool _viaVpn = true;
  String? _error;

  @override
  void dispose() {
    _domain.dispose();
    super.dispose();
  }

  void _addSite() {
    var raw = _domain.text.trim().toLowerCase();
    raw = raw.replaceFirst(RegExp(r'^[a-z]+://'), '');
    final cidr = Rules.cidrOf(raw);
    final String d;
    if (cidr != null) {
      d = raw.contains('/')
          ? cidr
          : (InternetAddress.tryParse(raw)?.address ?? cidr);
    } else {
      var host = raw.split('/').first;
      host = host
          .replaceFirst(RegExp(r'^\*?\.?'), '')
          .replaceFirst(RegExp(r'^www\.'), '');
      if (!_valid.hasMatch(host)) {
        setState(
          () => _error = 'Введите домен, IP или подсеть (например example.com)',
        );
        return;
      }
      d = host;
    }
    final r = ref.read(engineProvider).rules;
    ref
        .read(engineProvider.notifier)
        .setRules(
          r.copyWith(
            userSites: [
              for (final u in r.userSites)
                if (u['d'] != d) u,
              {'d': d, 'vpn': _viaVpn},
            ],
          ),
        );
    _domain.clear();
    FocusScope.of(context).unfocus();
    setState(() => _error = null);
  }

  @override
  Widget build(BuildContext context) {
    final r = ref.watch(engineProvider.select((e) => e.rules));
    final engine = ref.read(engineProvider.notifier);
    final way = wayOf(r);
    return SettingsPage(
      title: 'Маршрутизация',
      children: [
        const Caption('Что идёт через VPN'),
        GlassCard(
          children: [
            for (final e in _ways.entries)
              Pick(
                title: e.value.$1,
                note: e.value.$2,
                chosen: way == e.key,
                onTap: () => engine.setRules(withWay(r, e.key)),
              ),
          ],
        ),
        if (way != Way.all) ...[
          const Caption('Списки'),
          GlassCard(
            children: [
              ExpansionTile(
                title: const Text('Что в списках'),
                subtitle: Text(
                  'Включено ${routeGroups.where((g) => !r.groupsOff.contains(g.key)).length} из ${routeGroups.length}',
                ),
                shape: const Border(),
                collapsedShape: const Border(),
                children: [
                  for (final g in routeGroups)
                    SwitchListTile(
                      title: Text(_lists[g.key]?.$1 ?? g.key),
                      subtitle: Text(_lists[g.key]?.$2 ?? ''),
                      value: !r.groupsOff.contains(g.key),
                      onChanged: (v) => engine.setRules(
                        r.copyWith(
                          groupsOff: v
                              ? [
                                  for (final k in r.groupsOff)
                                    if (k != g.key) k,
                                ]
                              : [...r.groupsOff, g.key],
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ],
        const Caption('Приложения'),
        GlassCard(
          children: [
            for (final (mode, title) in const [
              (0, 'Все одинаково'),
              (1, 'Выбранные мимо VPN'),
              (2, 'Через VPN только выбранные'),
            ])
              Pick(
                title: title,
                chosen: r.appMode == mode,
                onTap: () => engine.setRules(r.copyWith(appMode: mode)),
              ),
            if (r.appMode != 0)
              ListTile(
                title: Text(
                  r.apps.isEmpty
                      ? 'Выбрать приложения'
                      : 'Выбрано: ${r.apps.length}',
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const AppsPage()),
                ),
              ),
          ],
        ),
        const Caption('Свои сайты'),
        GlassCard(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
              child: TextField(
                controller: _domain,
                keyboardType: TextInputType.url,
                autocorrect: false,
                onSubmitted: (_) => _addSite(),
                decoration: InputDecoration(
                  hintText: 'example.com',
                  errorText: _error,
                  border: const OutlineInputBorder(),
                  suffixIcon: IconButton(
                    tooltip: 'Добавить',
                    onPressed: _addSite,
                    icon: const Icon(Icons.add_rounded),
                  ),
                ),
              ),
            ),
            Chips<bool>(
              values: const [true, false],
              label: (v) => v ? 'Через VPN' : 'Напрямую',
              value: _viaVpn,
              onChanged: (v) => setState(() => _viaVpn = v),
            ),
            for (final u in r.userSites)
              ListTile(
                title: Text('${u['d']}'),
                subtitle: Text(u['vpn'] != false ? 'через VPN' : 'напрямую'),
                trailing: IconButton(
                  tooltip: 'Убрать',
                  onPressed: () => engine.setRules(
                    r.copyWith(
                      userSites: [
                        for (final x in r.userSites)
                          if (x['d'] != u['d']) x,
                      ],
                    ),
                  ),
                  icon: const Icon(Icons.close_rounded),
                ),
              ),
          ],
        ),
        const Caption('Защита'),
        GlassCard(
          children: [
            SwitchListTile(
              title: const Text('Блокировать рекламу'),
              value: r.adLevel > 0,
              onChanged: (v) => engine.setRules(r.copyWith(adLevel: v ? 2 : 0)),
            ),
            SwitchListTile(
              title: const Text('Мошеннические и опасные сайты'),
              subtitle: const Text('Не открывать'),
              value: r.phishing,
              onChanged: (v) => engine.setRules(r.copyWith(phishing: v)),
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(6, 14, 6, 0),
          child: Text(
            'Изменения применяются, когда вы выйдете из настроек.',
            style: TextStyle(color: soft(context), fontSize: 13),
          ),
        ),
      ],
    );
  }
}
