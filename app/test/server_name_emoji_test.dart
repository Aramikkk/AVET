import 'package:avet/data/server_name.dart';
import 'package:flutter_test/flutter_test.dart';

/// The names shown have no emoji in their words: the flag is shown by itself.
void main() {
  test('the emoji are taken out of a server name', () {
    expect(ServerName.of('🇩🇪 Германия 🚀').title, 'Германия');
    expect(ServerName.of('🇩🇪 Германия 🚀').flag, '🇩🇪');
    expect(
      ServerName.of('🔥 Обход ⚡️ 🇷🇺 Москва').title.contains('🔥'),
      isFalse,
    );
    expect(ServerName.of('🌍 Обход - Европа 🛡️').title, isNot(contains('🛡')));
    expect(ServerName.of('🇳🇱 Нидерланды 2').title, 'Нидерланды 2');
  });
}
