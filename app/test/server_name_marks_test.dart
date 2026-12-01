import 'package:avet/data/server_name.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'the variants of a bypass are told apart in words, not by marks the font cannot draw',
    () {
      final a = ServerName.of('🇷🇺 Обход ❄️ 1 · БС').title;
      final b = ServerName.of('🇷🇺 Обход 🔥 1 · БС').title;
      final c = ServerName.of('🇷🇺 Обход 🎄 1 · БС').title;
      expect({a, b, c}.length, 3);
      expect(a, contains('Снег'));
      expect(b, contains('Огонь'));
      expect(c, contains('Ёлка'));
    },
  );
}
