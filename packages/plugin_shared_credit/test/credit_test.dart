import 'dart:io';
import 'package:plugin_shared_credit/plugin_shared_credit.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final group = CreditGroup('11111111-2222-4333-8444-555555555555', 'Harbor',
      'CNY', parseLimit('CNY', '50000'), ['a', 'b', 'c']);
  CreditCardRef card(String id, int n) => (
        id: id,
        name: id,
        currency: 'CNY',
        hidden: id == 'c',
        balance: BigInt.from(n * 100)
      );
  CreditTotals calc(int a, int b, int c) => CreditTotals.calculate(
      group, [card('a', a), card('b', b), card('c', c)])!;
  test('逐卡记债，隐藏卡、消费、还款、退款、溢缴和超限', () {
    expect(calc(-8000, -5000, -2000).available, BigInt.from(3500000));
    expect(calc(-9000, -5000, -2000).available, BigInt.from(3400000));
    expect(calc(-9000, -2000, -2000).available, BigInt.from(3700000));
    expect(calc(-9000, -2000, -1500).available, BigInt.from(3750000));
    expect(calc(-10000, 2000, 0).available, BigInt.from(4000000));
    final over = calc(-52000, 0, 0);
    expect(over.progress, 1);
    expect(over.percent, '104%');
    expect(over.excess, BigInt.from(200000));
    expect(over.available, BigInt.zero);
  });
  test('拒绝不完整和冲突身份', () {
    expect(CreditTotals.calculate(group, [card('a', 1)]), isNull);
    expect(
        CreditTotals.calculate(
            group, [card('a', 1), card('a', 2), card('b', 0), card('c', 0)]),
        isNull);
    expect(() => packCredit([group, group]), throwsFormatException);
    expect(() => group.members(['a', 'a']), throwsFormatException);
  });
  test('最小单位及舍入', () {
    expect(creditMinor('CNY', -1.005), BigInt.from(-101));
    expect(creditMinor('CNY', double.nan), isNull);
    expect(parseLimit('KWD', '2.001'), BigInt.from(2001));
    expect(() => parseLimit('JPY', '1.1'), throwsFormatException);
    expect(creditText('CNY', group.limitMinor), '50,000.00');
  });
  test('文件备份、旧快照拒绝、损坏恢复', () async {
    final dir = await Directory.systemTemp.createTemp('credit-');
    addTearDown(() => dir.delete(recursive: true));
    final store = CreditStore(File('${dir.path}/data'));
    await store.write([], [group]);
    await expectLater(store.write([], []), throwsStateError);
    await store.write([group], []);
    expect(
        unpackCredit(await store.previous.readAsString()).single.id, group.id);
    await store.file.writeAsString('bad');
    await expectLater(store.read(), throwsFormatException);
    await store.write([], [group], damaged: 'bad');
    expect((await store.read()).single.accountSyncIds, ['a', 'b', 'c']);
  });
}
