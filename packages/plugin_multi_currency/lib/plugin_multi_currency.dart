import 'dart:convert';
import 'package:crypto/crypto.dart';

const digits = {
  'USD': 2,
  'CNY': 2,
  'HKD': 2,
  'EUR': 2,
  'JPY': 0,
  'KWD': 3,
  'GBP': 2,
  'AUD': 2,
  'SGD': 2,
  'CAD': 2,
  'CHF': 2,
  'TWD': 2,
  'KRW': 0
};
int scale(String c) => digits[c] ?? (throw const FormatException('currency'));
BigInt power(int n) => BigInt.from(10).pow(n);
BigInt fixed(String text, int precision) {
  if (text.length > 64 || !RegExp(r'^-?[0-9]+(\.[0-9]+)?$').hasMatch(text))
    throw const FormatException('decimal');
  final parts = text.split('.');
  final tail = parts.length == 2 ? parts.last : '';
  if (tail.length > precision) throw const FormatException('precision');
  return BigInt.parse(parts.first + tail.padRight(precision, '0'));
}

BigInt minor(String code, String amount) => fixed(amount, scale(code));
String decimal(BigInt n, int places) {
  final s = n.abs().toString().padLeft(places + 1, '0');
  final pivot = s.length - places;
  return '${n.isNegative ? '-' : ''}${s.substring(0, pivot)}${places == 0 ? '' : '.${s.substring(pivot)}'}';
}

BigInt rounded(BigInt n, BigInt d) {
  if (d <= BigInt.zero) throw const FormatException('denominator');
  return ((n.abs() + d ~/ BigInt.two) ~/ d) * BigInt.from(n.sign);
}

BigInt? price(String? raw) {
  if (raw == null) return null;
  try {
    final n = fixed(raw, 18);
    return n > BigInt.zero ? n : null;
  } on FormatException {
    return null;
  }
}

// Rates are quoted in the host base. Round only after summation.
BigInt? value(
    Map<String, BigInt> balances, String target, Map<String, String> rates) {
  final denom = price(rates[target]);
  if (denom == null && !balances.keys.every((c) => c == target)) return null;
  var total = BigInt.zero;
  for (final e in balances.entries) {
    final p = price(rates[e.key]);
    if (p == null) {
      if (balances.length == 1 && e.key == target) return e.value;
      return null;
    }
    total += e.value * p * power(3 - scale(e.key));
  }
  return rounded(
      total * power(scale(target)), (denom ?? BigInt.one) * power(3));
}

class Quote {
  final String source, target, feeCode;
  final BigInt sent, received, fee;
  final bool net;
  Quote(this.source, this.target, String amount, String actual, this.feeCode,
      String charge, this.net)
      : sent = minor(source, amount),
        received = minor(target, actual),
        fee = minor(feeCode, charge) {
    if (source == target ||
        sent <= BigInt.zero ||
        received <= BigInt.zero ||
        fee < BigInt.zero ||
        net && feeCode != target) throw const FormatException('exchange');
  }
  BigInt get gross => received + (net ? fee : BigInt.zero);
  String get rate => decimal(
      rounded(gross * power(12 + scale(source)), sent * power(scale(target))),
      12);
  Map<String, BigInt> get delta {
    final result = {source: -sent, target: gross};
    result[feeCode] = (result[feeCode] ?? BigInt.zero) - fee;
    return Map.unmodifiable(result);
  }
}

class Group {
  final String id, name, icon, record, display;
  final bool hideZero;
  final Map<String, String> links;
  Group(this.id, this.name, this.icon, this.record, this.display, this.hideZero,
      Map<String, String> items)
      : links = Map.unmodifiable(items) {
    if (id.trim().isEmpty ||
        name.trim().isEmpty ||
        name.length > 100 ||
        icon.length > 16 ||
        !links.containsKey(record) ||
        !links.containsKey(display)) throw const FormatException('group');
    for (final e in links.entries) {
      scale(e.key);
      if (e.value.trim().isEmpty) throw const FormatException('id');
    }
  }
  Map<String, dynamic> get json => {
        'id': id,
        'name': name,
        'icon': icon,
        'record': record,
        'display': display,
        'hide': hideZero,
        'links': links.entries.map((e) => [e.key, e.value]).toList()
      };
}

List<Group> validate(List<Group> groups) {
  final ids = <String>{}, accounts = <String>{};
  for (final g in groups) {
    if (!ids.add(g.id) || !g.links.values.every(accounts.add))
      throw const FormatException('duplicate');
  }
  return List.unmodifiable(groups);
}

String pack(List<Group> groups) {
  final body = jsonEncode(
      {'version': 1, 'groups': validate(groups).map((g) => g.json).toList()});
  return jsonEncode(
      {'body': body, 'sha256': sha256.convert(utf8.encode(body)).toString()});
}

List<Group> unpack(String raw) {
  if (raw.length > 1000000) throw const FormatException('size');
  final envelope = jsonDecode(raw);
  final String body = envelope['body'];
  if (sha256.convert(utf8.encode(body)).toString() != envelope['sha256'])
    throw const FormatException('checksum');
  final data = jsonDecode(body);
  final v = data['version'];
  if (v != 1 && v != 0) throw const FormatException('version');
  return validate([for (final row in data['groups']) _read(row, v)]);
}

Group _read(dynamic row, int version) {
  final items = <String, String>{};
  for (final pair in row['links']) {
    if (pair.length != 2 || items.containsKey(pair[0]))
      throw const FormatException('duplicate currency');
    items[pair[0]] = pair[1];
  }
  return Group(row['id'], row['name'], row['icon'], row['record'],
      row['display'], version == 0 ? false : row['hide'], items);
}
