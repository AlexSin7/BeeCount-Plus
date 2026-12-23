import 'package:beecount/data/repositories/local/local_repository.dart';
import 'package:beecount_adapter/settlement.dart';

class LocalPort implements SettlementPort {
  final LocalRepository repo;
  final int ledger;
  LocalPort(this.repo, this.ledger);
  @override
  Future<T> transaction<T>(Future<T> Function() action) =>
      repo.db.transaction(() async {
        final row = await repo.getLedgerById(ledger);
        if (row == null || row.isShared || row.memberCount > 1)
          throw StateError('ledger');
        return action();
      });
  @override
  Future<Leg?> lookup(String id) async {
    final t = await repo.getTransactionBySyncId(id);
    if (t == null) return null;
    if (t.ledgerId != ledger || t.excludeFromBudget != t.excludeFromStats)
      throw StateError('conflict');
    final a = await repo.getAccount(t.accountId!);
    return (
      id: id,
      account: a!.syncId!,
      code: t.currencyCode!,
      type: t.type,
      amount: t.amount,
      nativeAmount: t.nativeAmount!,
      principal: t.excludeFromStats,
      memo: t.note!
    );
  }

  @override
  Future<void> insert(Leg l) async {
    final a =
        (await repo.getAllAccounts()).singleWhere((a) => a.syncId == l.account);
    if (a.hidden || a.currency != l.code) throw StateError('currency');
    await repo.addTransaction(
        ledgerId: ledger,
        type: l.type,
        amount: l.amount,
        accountId: a.id,
        currencyCode: l.code,
        nativeAmount: l.nativeAmount,
        excludeFromStats: l.principal,
        excludeFromBudget: l.principal,
        happenedAt: DateTime.now(),
        syncId: l.id,
        note: l.memo);
  }
}
