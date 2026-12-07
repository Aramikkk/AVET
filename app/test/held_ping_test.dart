import 'package:avet/state/engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the figure holds until it moves by 20 ms', () {
    expect(EngineState.steady(null, 80), 80);
    expect(EngineState.steady(80, 99), 80);
    expect(EngineState.steady(80, 61), 80);
    expect(EngineState.steady(80, 100), 100);
    expect(EngineState.steady(80, 60), 60);
    expect(EngineState.steady(80, null), isNull);
  });

  test('the home figure: the held one near the last answer, else the answer', () {
    expect(const EngineState(pings: [80, 92], heldPing: 80).ping, 80);
    expect(const EngineState(pings: [80, 140], heldPing: 80).ping, 140);
    expect(const EngineState(pings: [80, null], heldPing: 80).ping, isNull);
    expect(const EngineState(heldPing: 80).ping, isNull);
  });
}
