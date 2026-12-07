import 'package:flutter_test/flutter_test.dart';
import 'package:phubb_free_app/screens/dev/ble_field_test_screen.dart';

void main() {
  test('alone_home always resets the people count to 0', () {
    expect(companionsForSituation('alone_home', 1), 0);
    expect(companionsForSituation('alone_home', 3), 0);
  });

  test('with_* sets at least one companion and keeps a higher count', () {
    expect(companionsForSituation('with_iphone', 0), 1);
    expect(companionsForSituation('with_android', 0), 1);
    expect(companionsForSituation('with_android', 2), 2);
  });

  test('other situations keep the current count', () {
    expect(companionsForSituation('cafe', 0), 0);
    expect(companionsForSituation('cafe', 1), 1);
    expect(companionsForSituation('commute', 2), 2);
  });

  test('warns when situation and count disagree', () {
    expect(labelMismatch('alone_home', 1), isNotNull);
    expect(labelMismatch('with_iphone', 0), isNotNull);
    expect(labelMismatch('alone_home', 0), isNull);
    expect(labelMismatch('with_iphone', 1), isNull);
    expect(labelMismatch('cafe', 0), isNull);
  });
}
