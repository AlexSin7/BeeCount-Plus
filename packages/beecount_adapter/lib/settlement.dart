import 'package:plugin_multi_currency/plugin_multi_currency.dart';
import 'package:uuid/uuid.dart';
import 'beecount_adapter.dart' show nativeMinor;

// The host supplies an exclusive native transaction and resolves UUIDs inside it.
typedef Leg = ({
  String id,
  String account,
  String code,
  String type,
  double amount,
  double nativeAmount,
  bool principal,
  String memo
});

abstract interface class SettlementPort {
  Future<T> transaction<T>(Future<T> Function() action);
  Future<Leg?> lookup(String id);
  Future<void> insert(Leg leg);
}

class Settlement {
  final String operation;
  final List<Leg> legs;
  Settlement._(this.operation, List<Leg> lines)
      : legs = List.unmodifiable(lines);
  factory Settlement(String operation, Group group, Quote q,
      String ledgerCurrency, Map<String, String> prices) {
    validate([group]);
    if (!RegExp(
            r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$')
        .hasMatch(operation)) throw const FormatException('operation');
    double boundary(String c, BigInt n) {
      final d = double.parse(decimal(n, scale(c)));
      if (n <= BigInt.zero || nativeMinor(c, d) != n)
        throw const FormatException('precision');
      return d;
    }

    final gross = value({q.source: q.sent}, ledgerCurrency, prices);
    if (gross == null) throw const FormatException('rate');
    Leg line(String role, String code, BigInt units, BigInt? native) {
      final id = group.links[code];
      if (id == null || native == null) throw const FormatException('mapping');
      return (
        id: const Uuid().v5(operation, role),
        account: id,
        code: code,
        type: role == 'in' ? 'income' : 'expense',
        amount: boundary(code, units),
        nativeAmount:
            boundary(ledgerCurrency, code == ledgerCurrency ? units : native),
        principal: role != 'fee',
        memo: 'FX $operation $role ${q.source}/${q.target} ${q.rate}'
      );
    }

    return Settlement._(operation, [
      line('out', q.source, q.sent, gross),
      line('in', q.target, q.gross, gross),
      if (q.fee > BigInt.zero)
        line('fee', q.feeCode, q.fee,
            value({q.feeCode: q.fee}, ledgerCurrency, prices))
    ]);
  }
  Future<bool> post(SettlementPort port) => port.transaction(() async {
        final existing = [
          for (final role in ['out', 'in', 'fee'])
            await port.lookup(const Uuid().v5(operation, role))
        ];
        if (existing.any((l) => l != null)) {
          if (existing.nonNulls.length != legs.length ||
              !legs.every(existing.contains))
            throw StateError('partial or conflicting settlement');
          return false;
        }
        for (final leg in legs) {
          await port.insert(leg);
        }
        for (final leg in legs) {
          if (await port.lookup(leg.id) != leg)
            throw StateError('unverified settlement');
        }
        return true;
      });
}
