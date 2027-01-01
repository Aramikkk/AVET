import 'package:avet/state/engine.dart';

/// What AVET Mini does not have is held off, whatever the file on disk says (see [Engine.hold]). Superlight is the
/// plain tunnel of AVET: no statistics, no second engine, no speed tests, no services' pings, no look at the exit.
RuleSettings miniRules(RuleSettings r) => r.copyWith(
  superLight: true,
  tintIcon: false,
  siteGroups: false,
  siteGroupsLte: false,
  aiGroup: false,
  sharing: false,
  homeServer: false,
  homePause: false,
  onlyPinned: false,
  automation: false,
);
