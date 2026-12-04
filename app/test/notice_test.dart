import 'package:avet/ui/toast.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(() {
    hideNotice();
    noticeInDock = true;
  });

  test('a notice goes into the dock when there is one', () {
    toast('есть панель', seconds: 1);
    expect(homeNotice.value?.text, 'есть панель');
  });

  test(
    'without a dock (Superlight of Atlas) it is not written into a place nobody draws',
    () {
      noticeInDock = false;
      toast('нет панели', seconds: 1);
      expect(homeNotice.value, isNull);
    },
  );
}
