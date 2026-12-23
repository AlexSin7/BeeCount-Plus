import 'package:flutter_test/flutter_test.dart';
import 'package:plugin_multi_currency/plugin_multi_currency.dart';

void main() {
  test('A-D 估值、独立手续费与成交快照', () {
    final rates = {'CNY': '1', 'USD': '7.20', 'HKD': '0.92'};
    final b = {
      'CNY': BigInt.from(1000000),
      'USD': BigInt.from(100000),
      'HKD': BigInt.from(500000)
    };
    expect(value(b, 'CNY', rates), BigInt.from(2180000));
    b['USD'] = b['USD']! - BigInt.from(10000);
    expect(value(b, 'CNY', rates), BigInt.from(2108000));
    final fx = Quote('USD', 'HKD', '100', '778', 'HKD', '5', false);
    for (final e in fx.delta.entries) {
      b[e.key] = b[e.key]! + e.value;
    }
    expect(b['USD'], BigInt.from(80000));
    expect(b['HKD'], BigInt.from(577300));
    expect(b['CNY'], BigInt.from(1000000));
    expect(Quote('USD', 'HKD', '100', '773', 'HKD', '5', true).delta, fx.delta);
    final old = value(b, 'CNY', rates);
    rates['USD'] = '7.5';
    expect(value(b, 'CNY', rates), isNot(old));
    expect(fx.rate, '7.780000000000');
    expect(value(b, 'CNY', {}), isNull);
  });
  test('精度、防错与负数', () {
    expect(minor('KWD', '0.001'), BigInt.one);
    expect(minor('JPY', '-18'), BigInt.from(-18));
    expect(() => minor('JPY', '0.5'), throwsFormatException);
    expect(() => minor('XXX', '1'), throwsFormatException);
    expect(() => Quote('USD', 'HKD', '0', '1', 'USD', '0', false),
        throwsFormatException);
  });
}
