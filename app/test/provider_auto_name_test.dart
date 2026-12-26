import 'package:avet/data/server_name.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the provider\'s Antarctic-flag balancer is shown simply as Antarctica', () {
    final n = ServerName.of('🇦🇶 Автовыбор Белый Список');
    expect(n.flag, '🇦🇶');
    expect(n.title, 'Антарктида');
    expect(n.country, 'Антарктида');
    expect(n.whitelist, isTrue);
    // a real country next to it is named as before
    expect(ServerName.of('🇸🇪 LTE Only - Швеция').country, 'Швеция');
  });
}
