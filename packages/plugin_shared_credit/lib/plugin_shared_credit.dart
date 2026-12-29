import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';

// Only currencies with explicitly supported minor units may be grouped.
const creditDigits = {
  'CNY': 2,
  'HKD': 2,
  'USD': 2,
  'EUR': 2,
  'GBP': 2,
  'SGD': 2,
  'AUD': 2,
  'CAD': 2,
  'CHF': 2,
  'TWD': 2,
  'JPY': 0,
  'KRW': 0,
  'KWD': 3,
  'BHD': 3,
  'OMR': 3,
  'JOD': 3
};
BigInt factor(String code) => BigInt.from(10)
    .pow(creditDigits[code] ?? (throw const FormatException('currency')));
BigInt parseLimit(String code, String input) {
  final s = input.trim();
  final parts = s.split('.');
  final frac = parts.length == 2 ? parts.last : '';
  if (s.length > 24 ||
      !RegExp(r'^\d+(\.\d+)?$').hasMatch(s) ||
      frac.length > (creditDigits[code] ?? -1))
    throw const FormatException('limit');
  final n = BigInt.parse(parts.first) * factor(code) +
      BigInt.parse(frac.padRight(creditDigits[code]!, '0').isEmpty
          ? '0'
          : frac.padRight(creditDigits[code]!, '0'));
  if (n <= BigInt.zero) throw const FormatException('limit');
  return n;
}

// Convert the native double once, rounding decimal ties away from zero.
BigInt? creditMinor(String code, double? value) {
  if (value == null ||
      !value.isFinite ||
      !creditDigits.containsKey(code) ||
      value.abs() > 4503599627370495 / factor(code).toInt()) return null;
  final chunks = value.abs().toString().split('e');
  final parts = chunks.first.split('.');
  final exp = (chunks.length == 2 ? int.parse(chunks.last) : 0) +
      creditDigits[code]! -
      (parts.length == 2 ? parts.last.length : 0);
  final n = BigInt.parse(parts.join());
  final f = BigInt.from(10).pow(exp.abs());
  final units = exp < 0 ? (n + f ~/ BigInt.two) ~/ f : n * f;
  return value.isNegative ? -units : units;
}

String creditText(String code, BigInt amount, {bool grouped = true}) {
  final f = factor(code);
  final raw = (amount.abs() ~/ f).toString();
  final whole = grouped
      ? raw.replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]},')
      : raw;
  final digits = creditDigits[code]!;
  final fraction = digits == 0
      ? ''
      : '.${(amount.abs() % f).toString().padLeft(digits, '0')}';
  return '${amount.isNegative ? '-' : ''}$whole$fraction';
}

class CreditGroup {
  final String id, name, currency;
  final BigInt limitMinor;
  final List<String> accountSyncIds;
  CreditGroup(this.id, this.name, this.currency, this.limitMinor,
      Iterable<String> members)
      : accountSyncIds = List.unmodifiable(members) {
    if (!RegExp(r'^[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}$')
            .hasMatch(id) ||
        name.trim().isEmpty ||
        name.length > 80 ||
        !creditDigits.containsKey(currency) ||
        limitMinor <= BigInt.zero ||
        limitMinor.toString().length > 24 ||
        accountSyncIds.any((v) => v.trim().isEmpty) ||
        accountSyncIds.toSet().length != accountSyncIds.length)
      throw const FormatException('group');
  }
  CreditGroup members(Iterable<String> ids) =>
      CreditGroup(id, name, currency, limitMinor, ids);
  Map<String, Object> get json => {
        'id': id,
        'name': name,
        'currency': currency,
        'limitMinor': '$limitMinor',
        'accountSyncIds': accountSyncIds
      };
}

typedef CreditCardRef = ({
  String id,
  String name,
  String currency,
  BigInt? balance,
  bool hidden
});

class CreditTotals {
  final CreditGroup group;
  final Map<String, BigInt> debts;
  CreditTotals._(this.group, this.debts);
  static CreditTotals? calculate(
      CreditGroup group, Iterable<CreditCardRef> cards) {
    final debts = <String, BigInt>{};
    for (final id in group.accountSyncIds) {
      final matches = cards.where((a) => a.id == id);
      if (matches.length != 1) return null;
      final card = matches.single;
      final n = card.balance;
      if (n == null || card.currency != group.currency) return null;
      debts[id] = n.isNegative ? -n : BigInt.zero;
    }
    return CreditTotals._(group, Map.unmodifiable(debts));
  }

  BigInt get used => debts.values.fold(BigInt.zero, (a, b) => a + b);
  BigInt get available =>
      used >= group.limitMinor ? BigInt.zero : group.limitMinor - used;
  BigInt get excess =>
      used > group.limitMinor ? used - group.limitMinor : BigInt.zero;
  double get progress => used >= group.limitMinor
      ? 1
      : (used * BigInt.from(10000) ~/ group.limitMinor).toInt() / 10000;
  String get percent {
    final n = (used * BigInt.from(10000) + group.limitMinor ~/ BigInt.two) ~/
        group.limitMinor;
    return '${(n ~/ BigInt.from(100))}${n % BigInt.from(100) == BigInt.zero ? '' : '.${(n % BigInt.from(100)).toString().padLeft(2, '0')}'}%';
  }
}

String packCredit(List<CreditGroup> groups) {
  final ids = <String>{}, cards = <String>{};
  for (final g in groups) {
    if (!ids.add(g.id) || !g.accountSyncIds.every(cards.add))
      throw const FormatException('duplicate');
  }
  final body = jsonEncode(
      {'schemaVersion': 1, 'groups': groups.map((g) => g.json).toList()});
  return jsonEncode(
      {'body': body, 'sha256': sha256.convert(utf8.encode(body)).toString()});
}

List<CreditGroup> unpackCredit(String raw) {
  if (utf8.encode(raw).length > 1000000) throw const FormatException('size');
  final data = jsonDecode(raw);
  final String body = data['body'];
  if (data['sha256'] != sha256.convert(utf8.encode(body)).toString())
    throw const FormatException('checksum');
  final doc = jsonDecode(body);
  if (doc['schemaVersion'] != 1) throw const FormatException('version');
  final result = [
    for (final g in doc['groups'])
      CreditGroup(g['id'], g['name'], g['currency'],
          BigInt.parse(g['limitMinor']), List<String>.from(g['accountSyncIds']))
  ];
  packCredit(result);
  return List.unmodifiable(result);
}

class CreditStore {
  final File file;
  CreditStore(this.file);
  static final _writing = <String>{};
  File get previous => File('${file.path}.previous');
  Future<List<CreditGroup>> read() async =>
      await file.exists() ? unpackCredit(await file.readAsString()) : const [];
  Future<void> write(List<CreditGroup> expected, List<CreditGroup> next,
      {String? damaged}) async {
    final raw = packCredit(next);
    unpackCredit(raw);
    final path = file.absolute.path;
    if (!_writing.add(path)) throw StateError('busy');
    try {
      final lock = await File('$path.lock').open(mode: FileMode.append);
      try {
        await lock.lock(FileLock.exclusive);
        if (damaged == null) {
          if (packCredit(await read()) != packCredit(expected))
            throw StateError('stale');
        } else {
          if (await file.readAsString() != damaged) throw StateError('changed');
          await file
              .copy('$path.${DateTime.now().microsecondsSinceEpoch}.corrupt');
        }
        final tmp = File('$path.tmp');
        await tmp.writeAsString(raw, flush: true);
        if (await tmp.readAsString() != raw) throw StateError('write');
        if (damaged == null && await file.exists()) {
          final backup = await file.copy('$path.previous.tmp');
          await backup.rename(previous.path);
        }
        await tmp.rename(path);
      } finally {
        await lock.close();
      }
    } finally {
      _writing.remove(path);
    }
  }
}
