import 'dart:convert';
import 'dart:io';

import 'package:avet/config/config_builder.dart';
import 'package:avet/config/rules.dart';
import 'package:avet/data/countries.dart';
import 'package:avet/routing/abroad.dart';
import 'package:avet/routing/routing.dart';
import 'package:avet/state/engine.dart';
import 'package:avet/subscription/links.dart';
import 'package:avet/ui/abroad.dart';
import 'package:flutter_test/flutter_test.dart';

final _servers = Links.parseSubscription(
  [
    'trojan://p@a.example.com:443#🇩🇪 Germany',
    'trojan://p@b.example.com:443#🇷🇺 Moscow',
    'trojan://p@c.example.com:443#🇷🇺 Kazan',
  ].join('\n'),
);

String? _country(String tag) => tag.contains('🇷🇺') ? 'RU' : 'DE';

Map<String, Object?> _config({Set<String> off = const {}}) {
  final ru = Abroad.russian(_servers, _country);
  final tags = [for (final s in ru) s['tag']! as String];
  final c = Routing.apply(
    Rules.apply(
      ConfigBuilder.buildForNetworks(wifi: ru, mobile: ru),
      const RuleOptions(userSites: [(domain: 'example.org', vpn: true)]),
      wifi: tags,
      mobile: tags,
    ),
    list: false,
  );
  Abroad.route(c, off: off);
  ConfigBuilder.localDnsForDirect(c);
  Abroad.dns(c);
  return c;
}

List<Map<String, Object?>> _rules(Map<String, Object?> c, String part) =>
    ((c[part]! as Map)['rules']! as List).cast<Map<String, Object?>>();

void main() {
  test(
    'only the servers in Russia, without those found to leave elsewhere',
    () {
      final all = Abroad.russian(_servers, _country);
      expect(all.map((s) => s['tag']), ['🇷🇺 Moscow', '🇷🇺 Kazan']);
      final one = Abroad.russian(_servers, _country, notRu: {'🇷🇺 Moscow'});
      expect(one.map((s) => s['tag']), ['🇷🇺 Kazan']);
      // every one put aside: none, the Russian things go direct
      expect(
        Abroad.russian(
          _servers,
          _country,
          notRu: {'🇷🇺 Moscow', '🇷🇺 Kazan'},
        ),
        isEmpty,
      );
      // the whitelist ones are of no use abroad
      final lists = [
        {'tag': '🇷🇺 LTE Only - Россия'},
        {'tag': '🇷🇺 Белый список - Россия'},
        {'tag': '🇷🇺 Россия'},
      ];
      expect(Abroad.russian(lists, _country).map((s) => s['tag']), [
        '🇷🇺 Россия',
      ]);
      expect(Abroad.ordinary(lists), hasLength(1));
      // nothing working: the list stays the Russian one
      expect(Abroad.idle(_servers, _country), hasLength(2));
    },
  );

  test('everything direct, the Russian groups through the server', () {
    final c = _config();
    expect((c['route']! as Map)['final'], ConfigBuilder.directTag);
    final through = [
      for (final r in _rules(c, 'route'))
        if (r['outbound'] == ConfigBuilder.selectTag) r,
    ];
    final suffixes = [
      for (final r in through) ...?(r['domain_suffix'] as List?),
    ];
    expect(suffixes, containsAll(['ru', 'su', 'xn--p1ai', 'example.org']));
    expect([
      for (final r in through) ...?(r['package_name'] as List?),
    ], contains('ru.yandex.music'));
    // nothing of what is blocked in Russia is sent through it
    expect(suffixes, isNot(contains('instagram.com')));
  });

  test('a part switched off goes direct', () {
    final c = _config(off: {'domains'});
    final suffixes = [
      for (final r in _rules(c, 'route'))
        if (r['outbound'] == ConfigBuilder.selectTag)
          ...?(r['domain_suffix'] as List?),
    ];
    expect(suffixes, isNot(contains('ru')));
  });

  test('names: the phone DNS, the Russian ones through the server', () {
    final c = _config();
    final dns = c['dns']! as Map;
    expect(dns['final'], 'local');
    final rules = _rules(c, 'dns');
    int first(String server) => rules.indexWhere(
      (r) =>
          r['server'] == server &&
          ((r['domain_suffix'] as List?)?.contains('ru') ?? false),
    );
    expect(first('remote'), isNonNegative);
    expect(first('local'), -1);
  });

  test('the home screen offers the change only when the network says so', () {
    Offer? at(String net, String land, {bool on = true, String asked = ''}) =>
        offerFor(net: net, land: land, on: on, asked: asked);
    expect(at('', ''), isNull);
    expect(at('RU', ''), isNull);
    expect(at('DE', ''), Offer.away);
    expect(at('DE', '', asked: 'DE'), isNull);
    expect(at('DE', 'DE'), isNull);
    expect(at('FR', 'DE'), isNull);
    expect(at('IR', 'DE'), Offer.away);
    expect(at('RU', 'DE'), Offer.back);
    // switched off: left alone
    expect(at('RU', 'DE', on: false), isNull);
    expect(at('IR', 'DE', on: false), isNull);
  });

  Map<String, Object?> closed({Set<String> off = const {}}) {
    final tags = [for (final s in _servers) s['tag']! as String];
    final c = Routing.apply(
      Rules.apply(
        ConfigBuilder.buildForNetworks(wifi: _servers, mobile: _servers),
        const RuleOptions(),
        wifi: tags,
        mobile: tags,
      ),
      list: false,
    );
    final ru = {'🇷🇺 Moscow', '🇷🇺 Kazan'};
    final to = Abroad.shut(
      c,
      zones: closedCountries['IR']!,
      said: ru,
      russia: ru,
      off: off,
    );
    ConfigBuilder.localDnsForDirect(c);
    if (to != null) Abroad.shutDns(c, to);
    return c;
  }

  test('closed internet: all through the VPN, Russia through its own', () {
    final c = closed();
    expect((c['route']! as Map)['final'], ConfigBuilder.selectTag);
    final out = (c['outbounds']! as List).cast<Map<String, Object?>>();
    Object? of(String tag) =>
        out.firstWhere((o) => o['tag'] == tag)['outbounds'];
    expect(of(ConfigBuilder.autoFor('wifi')), ['🇩🇪 Germany']);
    expect(of(Abroad.group), ['🇷🇺 Moscow', '🇷🇺 Kazan']);
    expect([
      for (final r in _rules(c, 'route'))
        if (r['outbound'] == ConfigBuilder.directTag)
          ...?(r['domain_suffix'] as List?),
    ], contains('ir'));
    expect(_rules(c, 'dns').map((r) => r['server']), contains('remote-ru'));
    expect((c['dns']! as Map)['final'], 'remote');
  });

  test('closed internet with the Russian parts off: no group of theirs', () {
    final c = closed(off: Abroad.parts.keys.toSet());
    expect(
      (c['outbounds']! as List).map((o) => (o as Map)['tag']),
      isNot(contains(Abroad.group)),
    );
  });

  test('Russia stays on in the subscriptions while the routes need it', () {
    const home = RuleSettings(hidden: ['BY', 'RU']);
    final abroad = home.copyWith(land: 'DE');
    final closedOne = home.copyWith(land: 'IR');
    const SubInfo? none = null;
    expect(none.offOr(home), ['BY', 'RU']);
    expect(none.offOr(abroad), ['BY']);
    expect(none.offOr(closedOne), ['BY']);
    // switched off, or back in Russia: as the user left it
    expect(none.offOr(abroad.copyWith(landOn: false)), ['BY', 'RU']);
    expect(none.offOr(abroad.copyWith(land: '')), ['BY', 'RU']);
  });

  test('countries', () {
    expect(countryOf('de').inName, 'в Германии');
    expect(countryOf('RU').flag, '🇷🇺');
    expect(findCountries('арм').single.code, 'AM');
    expect(countries.map((c) => c.code).toSet(), hasLength(countries.length));
  });

  test('closed internet with nothing in Russia: its things direct', () {
    final tags = [for (final s in _servers) s['tag']! as String];
    final c = Routing.apply(
      Rules.apply(
        ConfigBuilder.buildForNetworks(wifi: _servers, mobile: _servers),
        const RuleOptions(),
        wifi: tags,
        mobile: tags,
      ),
      list: false,
    );
    expect(Abroad.shut(c, zones: closedCountries['CN']!), isNull);
    expect([
      for (final r in _rules(c, 'route'))
        if (r['outbound'] == ConfigBuilder.directTag)
          ...?(r['domain_suffix'] as List?),
    ], containsAll(['cn', 'ru']));
  });

  final singbox = Platform.environment['SINGBOX'];
  test('sing-box takes the configs', () async {
    for (final c in [_config(), closed()]) {
      final f = File('${Directory.systemTemp.path}/avet-abroad.json')
        ..writeAsStringSync(jsonEncode(c));
      final r = await Process.run(singbox!, ['check', '-c', f.path]);
      expect(r.exitCode, 0, reason: '${r.stdout}${r.stderr}');
    }
  }, skip: singbox == null ? 'SINGBOX not set' : false);
}
