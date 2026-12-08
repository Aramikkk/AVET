import 'package:avet/data/app_names.dart';
import 'package:avet/data/flows.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, Object?> _conn(String path) => {
  'id': path,
  'chains': ['direct'],
  'metadata': {'processPath': path, 'host': 'example.com'},
};

void main() {
  test(
    "a program of Windows is told by its file, and AVET's own are left out",
    () {
      // (a raw string keeps the backslashes as the core gives them)
      final got = Conn.parse({
        'connections': [
          _conn(r'C:\Program Files\Google\Chrome\Application\chrome.exe'),
          _conn(r'D:\Soft\My.Game v1.2\game.EXE'),
          _conn(r'C:\dev\avet\Release\avet.exe'),
          _conn(r'C:\dev\avet\Release\avet-core.exe'),
        ],
      });
      expect([for (final c in got) c.app], ['chrome.exe', 'game.EXE']);
      expect([for (final c in got) AppNames.label(c.app)], ['Chrome', 'Game']);
      expect(AppNames.label('msedge.exe'), 'Edge');
      expect(AppNames.label('svchost.exe'), 'Windows');
    },
  );

  test("a phone's package is told as before", () {
    expect(AppNames.label('com.android.chrome'), 'Chrome');
    expect(AppNames.label('com.example.reader'), 'Reader');
  });
}
