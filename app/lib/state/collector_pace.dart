/// How often the collector (the statistics kept while the app is out of sight) does its rounds. With the screen on as
/// often as its timers come; with it off much more rarely, as nobody is looking: a ping through the tunnel every three
/// seconds kept the phone busy all night (AVET Mini, which has no such rounds, was the quicker one out of sleep).
/// What it costs: a silent server is noticed later, and a connection that opens and closes between two looks is not
/// counted by app and site (the speed graph is whole: the core sends it itself).
class CollectorPace {
  bool _lit = true;
  final _at = <String, DateTime>{};

  /// whether the screen is on
  bool get lit => _lit;

  static const _dim = {
    'probe': Duration(seconds: 30),
    'connections': Duration(seconds: 20),
    'save': Duration(seconds: 60),
  };

  void screen(bool on) {
    _lit = on;
    _at.clear();
  }

  /// Whether [what] ('probe', 'connections', 'save') is to be done now, at one of its timer's calls.
  bool due(String what, DateTime now) {
    if (_lit) return true;
    final last = _at[what];
    if (last != null && now.difference(last) < _dim[what]!) return false;
    _at[what] = now;
    return true;
  }
}
