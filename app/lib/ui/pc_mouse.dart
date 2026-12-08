import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// "Back" on a computer: the mouse's side button and the Esc key do what the phone's back does (close what is open, go to
/// the home tab). On a phone [child] is left as it is.
class PcBack extends StatelessWidget {
  const PcBack({super.key, required this.navigator, required this.child});

  /// the app's own navigator (the pages and sheets over everything are in it, and the screen under them says what else
  /// "back" means)
  final GlobalKey<NavigatorState> navigator;
  final Widget child;

  void _back() {
    final state = navigator.currentState;
    if (state != null) unawaited(state.maybePop());
  }

  @override
  Widget build(BuildContext context) {
    if (defaultTargetPlatform != TargetPlatform.windows) return child;
    return CallbackShortcuts(
      // (a dialog takes Esc for itself first: this one hears only what nothing else did)
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): _back},
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (e) {
          if (e.buttons & kBackMouseButton != 0) _back();
        },
        child: child,
      ),
    );
  }
}
