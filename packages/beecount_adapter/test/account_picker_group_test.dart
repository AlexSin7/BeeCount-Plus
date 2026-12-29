import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:beecount_adapter/beecount_adapter.dart';
import 'package:plugin_multi_currency/plugin_multi_currency.dart';

void main() {
  test('多币种记账候选使用母账户和完整币种子账户', () async {
    final dir = await Directory.systemTemp.createTemp('picker-group-');
    try {
      final store = GroupStore(File('${dir.path}/beecount-plus-v1.json'));
      await store.write(const [], [
        Group('hsbc', '汇丰银行7913', '🏦', 'CNY', 'CNY', false,
            {'CNY': 'bank-cny', 'HKD': 'bank-hkd'})
      ]);
      final groups = await store.read();
      expect(groups.single.name, '汇丰银行7913');
      expect(groups.single.links.keys, containsAll(<String>['CNY', 'HKD']));
      expect(groups.single.links['CNY'], 'bank-cny');
      expect(groups.single.links['HKD'], 'bank-hkd');
    } finally {
      await dir.delete(recursive: true);
    }
  });
}
