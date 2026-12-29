import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:beecount_adapter/beecount_adapter.dart';

void main() {
  test('母账户金额分组保留符号、币种精度和大整数', () {
    expect(groupBalanceText(BigInt.from(1460000), 'CNY'), '14,600');
    expect(groupBalanceText(BigInt.from(-120050), 'HKD'), '-1,200.5');
    expect(groupBalanceText(BigInt.from(1234001), 'KWD'), '1,234.001');
    expect(groupBalanceText(BigInt.parse('9007199254740993'), 'JPY'),
        '9,007,199,254,740,993');
    expect(groupBalanceText(BigInt.zero, 'USD', trim: false), '0.00');
  });
  late Directory dir;
  late GroupStore store;
  late BankPlan plan;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('bank-test-');
    store = GroupStore(File('${dir.path}/meta'));
    plan = BankPlan(
        'HSBC', {'CNY': '10000', 'HKD': '5000', 'USD': '1000'}, 'HKD', 'CNY');
  });
  tearDown(() async => dir.delete(recursive: true));
  test('校验精度和显式余额，拒绝空缺、超限和单币种', () {
    for (final invalid in [
      {'CNY': '1'},
      {'JPY': '0.1', 'HKD': '1'},
      {'KWD': '0.0001', 'EUR': '1'},
      {'CNY': '', 'HKD': '10'},
      {'CNY': '1234567890123456789', 'HKD': '1'}
    ]) {
      expect(
          () =>
              BankPlan('bank', invalid, invalid.keys.first, invalid.keys.last),
          throwsFormatException);
    }
    final other = BankPlan('bank', {'KWD': '0.001', 'JPY': '0'}, 'JPY', 'KWD');
    expect(other.rows.first.opening, .001);
    expect(other.rows.last.opening, 0);
  });
  test('事务完成后回执丢失，按 UUID 恢复且不重复创建', () async {
    var calls = 0;
    final accounts = <AccountRef>[];
    await expectLater(
        store.createBank([], plan, (rows) async {
          calls++;
          for (final r in rows) {
            accounts
                .add((id: r.id, code: r.code, label: 'rename', balance: null));
          }
          throw StateError('lost acknowledgement');
        }),
        throwsStateError);
    expect(await store.read(), isEmpty);
    expect(await store.pending.exists(), isTrue);
    await expectLater(
        store.reconcile(accounts.skip(1).toList()), throwsStateError);
    await expectLater(
        store.reconcile([...accounts, accounts.first]), throwsStateError);
    final restored = await store.reconcile(accounts.reversed.toList());
    expect(restored.single.links, plan.group.links);
    await expectLater(
        store.createBank(restored, plan, (r) async {
          calls++;
        }),
        throwsStateError);
    expect(calls, 1);
    expect((await store.reconcile(accounts)).length, 1);
  });
  test('回滚后确认不存在对应行才可清理，旧快照不可重放', () async {
    await expectLater(
        store.createBank([], plan, (_) async => throw StateError('rollback')),
        throwsStateError);
    await expectLater(store.reconcile([]), throwsStateError);
    expect(await store.reconcile([], discardAbsent: true), isEmpty);
    expect(await store.pending.exists(), isFalse);
    await store.createBank([], plan, (rows) async {
      expect(rows.length, 3);
    });
    await expectLater(
        store.createBank([], plan, (_) async => fail('duplicate')),
        throwsStateError);
  });
}
