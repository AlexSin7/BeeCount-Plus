import 'package:beecount_adapter/beecount_adapter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const card = CardCharge('HKD', 'CNY', 'test', 'card', 1);
  test('银行实扣优先，缺价不能按一比一填充', () {
    expect(card.estimate(100, '0.92'), '92.00');
    expect(card.estimate(100, null), '');
    expect(card.estimate(100, '0'), '');
    expect(card.estimate(1, '0.925'), '0.93');
    final result = card.settle(100, '91.76');
    expect(result.amount, 91.76);
    expect(result.memo, contains('HKD 100.00 → CNY 91.76'));
    expect(result.memo, contains('0.917600'));
    for (final invalid in [
      '',
      '0',
      '-2',
      '2.001',
      '1e6',
      'NaN',
      '99999999999999999999'
    ]) {
      expect(() => card.settle(100, invalid), throwsFormatException);
    }
  });
  test('仅本人账本的本位币卡，插件关闭时不添加额外选项', () {
    bool eligible(String type,
            {bool personal = true, String base = 'CNY', String? id = 'id'}) =>
        eligibleCard(
            type: type,
            currency: 'CNY',
            original: 'HKD',
            base: base,
            personal: personal,
            identity: id);
    expect(eligible('bank_card'), isFalse);
    features.value = const Flags(currency: true);
    addTearDown(() => features.value = const Flags());
    expect(eligible('bank_card'), isTrue);
    expect(eligible('credit_card'), isTrue);
    expect(eligible('cash'), isFalse);
    expect(eligible('credit_card', personal: false), isFalse);
    expect(eligible('bank_card', base: 'USD'), isFalse);
    expect(eligible('bank_card', id: null), isFalse);
  });
}
