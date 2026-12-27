import 'package:flutter_test/flutter_test.dart';
import 'package:marketplace_app/referral_rules.dart';

void main() {
  test('accepts Zambian mobile numbers', () {
    for (final n in ['0971234567', '+260 96 1234567', '0751234567']) {
      expect(isZambianMobile(n), isTrue, reason: n);
    }
    for (final n in ['', '12345', '0211234567', '097123456']) {
      expect(isZambianMobile(n), isFalse, reason: n);
    }
  });

  test('withdrawal needs K20 and approved details', () {
    expect(canWithdraw(19, approved: true), isFalse);
    expect(canWithdraw(20, approved: true), isTrue);
    expect(canWithdraw(50, approved: false), isFalse);
  });

  test('masks payout details', () {
    expect(maskAccount('0971234567'), '••••••567');
    expect(maskAccount('12'), '•••');
  });
}
