import 'dart:typed_data';

import 'package:avet/data/app_names.dart';
import 'package:avet/data/flows.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets("a program's icon is asked of Windows by its path, once", (
    tester,
  ) async {
    final asked = <Object?>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('avet/window'),
      (call) async {
        asked.add(call.arguments);
        return <String, Object?>{
          'width': 1,
          'height': 1,
          'pixels': Uint8List.fromList([0, 0, 255, 255]),
        };
      },
    );
    const path = r'C:\Program Files\Mozilla Firefox\firefox.exe';
    final conn = Conn.parse({
      'connections': [
        {
          'id': '1',
          'chains': ['direct'],
          'metadata': {'processPath': path, 'host': 'example.com'},
        },
      ],
    }).single;
    expect(AppNames.needs(conn.app), isTrue);
    expect(await tester.runAsync(() => AppNames.resolve([conn.app])), isTrue);
    expect(asked, [path]);
    // a picture the screen can draw (PNG)
    expect(AppNames.iconOf(conn.app)!.sublist(1, 4), 'PNG'.codeUnits);
    expect(AppNames.needs(conn.app), isFalse);
  });
}
