import 'dart:convert';
import 'dart:io';

/// Tells the core a server carries no traffic though it answers its tests (a 100 KB download through it failed): the
/// core reads broken.json beside its memory (a tag and until when, unix seconds) and keeps the server behind every other
/// that works until then. Without it Auto went back to the same silent bypass as soon as the app gave it the choice back.
void markBroken(
  String? dir,
  String tag, {
  Duration time = const Duration(minutes: 30),
}) {
  if (dir == null) return;
  try {
    final f = File('$dir/broken.json');
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    var m = <String, int>{};
    if (f.existsSync()) {
      final read = jsonDecode(f.readAsStringSync());
      if (read is Map) {
        m = {
          for (final e in read.entries)
            if (e.value is int && (e.value as int) > now)
              '${e.key}': e.value as int,
        };
      }
    }
    m[tag] = now + time.inSeconds;
    f.writeAsStringSync(jsonEncode(m));
  } catch (_) {}
}
