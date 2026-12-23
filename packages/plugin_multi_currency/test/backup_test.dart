import 'package:flutter_test/flutter_test.dart';
import 'package:plugin_multi_currency/plugin_multi_currency.dart';

void main() {
  test('备份恢复保序，拒绝重复身份及损坏内容', () {
    final g = Group(
        'group', 'HSBC', '🏦', 'USD', 'CNY', true, {'USD': 'a', 'CNY': 'b'});
    final raw = pack([g]);
    expect(pack(unpack(raw)), raw);
    expect(
        () => unpack(raw.replaceFirst('HSBC', 'XXX')), throwsFormatException);
    expect(() => pack([g, g]), throwsFormatException);
    expect(
        () => pack([
              g,
              Group('other', 'B', '', 'USD', 'USD', false, {'USD': 'a'})
            ]),
        throwsFormatException);
  });
}
