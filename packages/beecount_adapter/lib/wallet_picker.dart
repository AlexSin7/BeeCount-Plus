part of 'beecount_adapter.dart';

typedef WalletAccount = ({int id, String? identity, String currency});
typedef WalletChoice = ({String id, String name, List<int> children});

List<WalletChoice> walletChoices(
    List<Group> groups, Iterable<WalletAccount> accounts) {
  final byIdentity = <String, List<WalletAccount>>{};
  for (final a in accounts) {
    if (a.id > 0 && a.identity != null && a.identity!.trim().isNotEmpty) {
      (byIdentity[a.identity!] ??= []).add(a);
    }
  }
  final result = <WalletChoice>[];
  for (final g in groups) {
    final ids = <int>[];
    for (final link in g.links.entries) {
      final matches = byIdentity[link.value];
      if (matches == null ||
          matches.length != 1 ||
          matches.single.currency != link.key) break;
      ids.add(matches.single.id);
    }
    // An incomplete or ambiguous group falls back to native selection.
    if (ids.length == g.links.length && ids.isNotEmpty) {
      result.add((id: g.id, name: g.name, children: ids));
    }
  }
  return result;
}

Future<List<WalletChoice>> loadWalletChoices(
    Iterable<WalletAccount> accounts) async {
  try {
    return walletChoices(await (await GroupStore.open()).read(), accounts);
  } on Exception {
    return [];
  } on TypeError {
    return [];
  }
}

String walletBalance(String code, double balance, String symbol) {
  final units = balanceOf(code, balance);
  return units == null ? '—' : '$symbol${decimal(units, scale(code))}';
}
