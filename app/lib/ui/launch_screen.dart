import 'dart:ui' as ui;

import 'package:avet/ui/wordmark.dart';
import 'package:flutter/material.dart';

/// What the app shows from its first frame until it is ready (the system's own launch screen is only an empty page of the
/// same colour): a flat page in the colour of the app's icon (cold white by day, cold graphite by night), the name in the
/// middle and the tagline small under it.
class LaunchScreen extends StatelessWidget {
  const LaunchScreen({super.key});

  /// the colours of the icon's background and of this page and the system's launch page before it
  static const paperDay = Color(0xFFF2F5FA);
  static const paperNight = Color(0xFF181C22);

  @override
  Widget build(BuildContext context) {
    final dark =
        ui.PlatformDispatcher.instance.platformBrightness == Brightness.dark;
    final paper = dark ? paperNight : paperDay;
    final ink = dark ? const Color(0xFFF2F4FA) : const Color(0xFF0B1226);
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Theme(
        data: ThemeData(brightness: dark ? Brightness.dark : Brightness.light),
        child: ColoredBox(
          color: paper,
          child: LayoutBuilder(
            builder: (context, box) {
              // the name takes a little over half of the width, a little above the middle
              final width = box.maxWidth * .56;
              return Align(
                alignment: const Alignment(0, -.08),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AppWordmark(height: width * 28 / 103.23),
                    SizedBox(height: width * .13),
                    DefaultTextStyle(
                      style: TextStyle(
                        fontFamily: 'Golos Text',
                        fontWeight: FontWeight.w600,
                        fontSize: 11,
                        letterSpacing: 4,
                        color: ink.withValues(alpha: .6),
                        decoration: TextDecoration.none,
                      ),
                      child: const Text('FROM YOU NET'),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
