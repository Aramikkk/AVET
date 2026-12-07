import 'package:avet/state/engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a new install: the multi servers stand on the home screen, switched off', () {
    const r = RuleSettings();
    expect(r.siteGroups, isFalse);
    expect(r.siteGroupsLte, isFalse);
    expect(r.aiGroup, isFalse);
    expect(r.homeSites, isNotEmpty);
  });
}
