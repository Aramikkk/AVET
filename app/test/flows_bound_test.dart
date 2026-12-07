import 'package:avet/data/flows.dart';
import 'package:flutter_test/flutter_test.dart';

Conn conn(int i, {int bytes = 100}) => Conn(
  id: '$i',
  app: 'app.${i % 5}',
  host: 'site$i.example',
  server: i.isEven ? 'direct' : 'one',
  direct: i.isEven,
  up: 0,
  down: bytes,
);

void main() {
  test('days of connections stay a bounded list, with nothing lost of what moved', () {
    final t = FlowTracker();
    var now = DateTime(2026);
    for (var i = 0; i < 3000; i++) {
      now = now.add(const Duration(seconds: 2));
      t.update([conn(i, bytes: i == 7 ? 5000000 : 100)], now);
    }
    expect(t.flows.length, lessThanOrEqualTo(FlowTracker.keptLines + 60));
    expect(t.flows.values.fold<int>(0, (a, f) => a + f.bytes), 2999 * 100 + 5000000);
    expect(t.flows.values.fold<int>(0, (a, f) => a + f.connections), 3000);
    // the big one keeps its own line
    expect(t.flows.keys.any((k) => k.host == 'site7.example'), isTrue);
    // closed connections are not kept
    expect((t.toJson()['counted']! as List).length, 1);
  });
}
