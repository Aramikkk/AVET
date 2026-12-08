import 'package:avet/mini_rules.dart';
import 'package:avet/state/engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('what Mini does not have stays off, the user\'s choices pass', () {
    final r = miniRules(
      const RuleSettings().copyWith(
        siteGroups: true,
        siteGroupsLte: true,
        aiGroup: true,
        sharing: true,
        homeServer: true,
        homePause: true,
        pingEvery: 10,
        pingTimeoutLte: 60,
        dns: 2,
        directDns: '1.1.1.1',
        europeOnly: true,
        hidden: ['US'],
        boot: false,
        theme: 2,
      ),
    );
    expect(r.superLight, isTrue);
    expect(r.tintIcon, isFalse);
    expect(r.siteGroups || r.siteGroupsLte || r.aiGroup, isFalse);
    expect(r.sharing || r.homeServer || r.homePause, isFalse);
    expect(r.pingEvery, 10);
    expect(r.pingTimeoutLte, 60);
    expect(r.dns, 2);
    expect(r.directDns, '1.1.1.1');
    expect(r.europeOnly, isTrue);
    expect(r.hidden, ['US']);
    expect(r.boot, isFalse);
    expect(r.theme, 2);
  });
}
