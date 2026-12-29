import 'package:beecount_adapter/beecount_adapter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plugin_multi_currency/plugin_multi_currency.dart';

void main() {
  final group = Group(
      'g', 'Harbor Bank', '🏦', 'CNY', 'CNY', false, {'CNY': 'c', 'HKD': 'h'});
  const c = (id: 5, identity: 'c', currency: 'CNY');
  const h = (id: 7, identity: 'h', currency: 'HKD');
  test('按稳定身份和币种排序，跨设备只返回新本地 ID', () {
    expect(walletChoices([group], [h, c]).single.children, [5, 7]);
    expect(
        walletChoices([group], [h, (id: 16, identity: 'c', currency: 'CNY')])
            .single
            .children,
        [16, 7]);
  });
  test('身份重复、缺失、币种错配及共享镜像不能误绑定', () {
    for (final rows in [
      [c],
      [c, c, h],
      [c, (id: 7, identity: 'h', currency: 'USD')],
      [c, (id: -1, identity: 'h', currency: 'HKD')]
    ]) {
      expect(walletChoices([group], rows), isEmpty);
    }
  });
  test('二级余额按币种精度显示', () {
    expect(walletBalance('JPY', 100, '¥'), '¥100');
    expect(walletBalance('KWD', 1.125, 'KD'), 'KD1.125');
    expect(walletBalance('CNY', double.nan, '¥'), '—');
  });
}
