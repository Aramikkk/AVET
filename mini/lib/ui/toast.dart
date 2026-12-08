import 'package:flutter/material.dart';

/// The only file of AVET's screens its logic asks for: a few words shown for a moment.
final messengerKey = GlobalKey<ScaffoldMessengerState>();

void toast(String text, {int seconds = 3, String? big, String? bigLabel}) {
  messengerKey.currentState
    ?..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(big == null ? text : '$text: $big'),
        duration: Duration(seconds: seconds),
      ),
    );
}
