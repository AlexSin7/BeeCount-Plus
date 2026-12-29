part of 'beecount_adapter.dart';

final assetRevision = ValueNotifier(0);

class AssetHub extends StatefulWidget {
  final List<AccountRef> accounts;
  final Map<String, String> prices;
  final bool hidden;
  final Widget Function(
      String id,
      String title,
      String total,
      List<String> codes,
      String selected,
      ValueChanged<String> change,
      VoidCallback? back) detail;
  final Map<String, String> types;
  final Widget Function(BuildContext context, AssetBook book) builder;
  const AssetHub(
      {super.key,
      required this.accounts,
      required this.prices,
      required this.hidden,
      required this.detail,
      required this.types,
      required this.builder});
  @override
  State<AssetHub> createState() => _AssetHubState();
}

class _AssetHubState extends State<AssetHub> {
  List<Group> groups = [];
  int ticket = 0;
  final selectedCodes = <String, String>{};
  final live = ValueNotifier<AssetBook?>(null);
  @override
  void initState() {
    super.initState();
    features.addListener(load);
    assetRevision.addListener(load);
    load();
  }

  @override
  void dispose() {
    features.removeListener(load);
    assetRevision.removeListener(load);
    live.dispose();
    super.dispose();
  }

  Future<void> load() async {
    final token = ++ticket;
    List<Group> next = [];
    if (features.value.currency) {
      try {
        next = await (await GroupStore.open()).read();
      } catch (_) {
        next = [];
      }
    }
    if (mounted && token == ticket) setState(() => groups = next);
  }

  @override
  Widget build(BuildContext c) {
    final book = AssetBook(
        features.value.currency ? groups : [], widget, selectedCodes, live);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) live.value = book;
    });
    return _AssetScope(
        book: book,
        child: Builder(builder: (context) => widget.builder(context, book)));
  }
}

class _AssetScope extends InheritedWidget {
  final AssetBook book;
  const _AssetScope({required this.book, required super.child});
  @override
  bool updateShouldNotify(_AssetScope old) => true;
}

// Group the integer part without converting a monetary value to double.
String groupBalanceText(BigInt units, String code, {bool trim = true}) {
  final parts = decimal(units.abs(), scale(code)).split('.');
  final whole = parts.first
      .replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]},');
  var fraction = parts.length == 2 ? parts.last : '';
  if (trim) fraction = fraction.replaceFirst(RegExp(r'0+$'), '');
  return '${units.isNegative ? '-' : ''}$whole${fraction.isEmpty ? '' : '.$fraction'}';
}

class AssetBook {
  final AssetHub host;
  final List<Group> groups = [];
  final Set<String> covered = {};
  final Map<String, String> selectedCodes;
  final ValueNotifier<AssetBook?> live;
  AssetBook(List<Group> source, this.host, this.selectedCodes, this.live) {
    for (final g in source) {
      try {
        for (final link in g.links.entries) {
          resolve(host.accounts, link.value, link.key);
        }
        groups.add(g);
        covered.addAll(g.links.values);
      } on StateError {
        continue;
      }
    }
  }
  static AssetBook of(BuildContext c) =>
      c.dependOnInheritedWidgetOfExactType<_AssetScope>()!.book;
  String total(BuildContext context, Group g, {String? symbol}) {
    if (host.hidden) return '••••';
    final balances = <String, BigInt>{};
    for (final e in g.links.entries) {
      final amount = resolve(host.accounts, e.value, e.key).balance;
      if (amount == null) return '—';
      balances[e.key] = amount;
    }
    final n = value(balances, g.display, host.prices);
    return n == null
        ? tr(context, '缺少汇率', 'Missing rate', '缺少匯率')
        : '${symbol ?? '${g.display} '}${groupBalanceText(n, g.display, trim: symbol != null)}';
  }

  Widget detail(Group g, {bool route = false}) =>
      _BankDetail(key: ValueKey(g.id), groupId: g.id, route: route);
  // Match the default account type. Never fabricate a database row.
  String typeOf(Group g) => host.types[g.links[g.record]]!;

  void open(BuildContext c, Group g) {
    final show = DetailScope.of(c);
    if (show != null) {
      show(g.id, detail(g));
      return;
    }
    Navigator.push(
        c,
        MaterialPageRoute<void>(
            builder: (context) => ValueListenableBuilder<AssetBook?>(
                valueListenable: live,
                builder: (_, latest, __) => Scaffold(
                    body: latest == null
                        ? const SizedBox.shrink()
                        : _AssetScope(
                            book: latest, child: detail(g, route: true))))));
  }
}

class _BankDetail extends StatefulWidget {
  final String groupId;

  final bool route;
  const _BankDetail({super.key, required this.groupId, required this.route});
  @override
  State<_BankDetail> createState() => _BankDetailState();
}

class _BankDetailState extends State<_BankDetail> {
  String? selection;
  @override
  Widget build(BuildContext context) {
    final book = AssetBook.of(context);
    final g = book.groups.where((g) => g.id == widget.groupId).firstOrNull;
    final back = DetailBack.of(context) ??
        (widget.route ? () => Navigator.maybePop(context) : null);
    if (g == null)
      return RouteGuard(
          child: SafeArea(
              child: Column(children: [
        if (back != null)
          Align(
              alignment: AlignmentDirectional.centerStart,
              child: BackButton(onPressed: back)),
        Expanded(
            child: Center(
                child: Text(tr(
                    context,
                    '账户关联已变化，请返回核对',
                    'Account links changed. Go back to review.',
                    '帳戶關聯已變更，請返回核對'))))
      ])));
    final code = selection ?? book.selectedCodes[g.id] ?? g.record;
    final current = g.links.containsKey(code) ? code : g.record;
    return KeyedSubtree(
        key: ValueKey(g.links[current]),
        child: book.host.detail(g.links[current]!, g.name,
            book.total(context, g), g.links.keys.toList(), current, (next) {
          if (next == current || !g.links.containsKey(next)) return;
          setState(() {
            selection = next;
            book.selectedCodes[g.id] = next;
          });
        }, back));
  }
}

class AssetHighlight extends StatelessWidget {
  final Object id;
  final Widget child;
  const AssetHighlight({super.key, required this.id, required this.child});
  @override
  Widget build(BuildContext context) {
    final selected = DetailScope.selection(context) == id;
    return Semantics(
        selected: selected,
        child: ColoredBox(
            color: selected
                ? Theme.of(context).colorScheme.primary.withValues(alpha: .10)
                : Colors.transparent,
            child: child));
  }
}

class AssetChart extends StatelessWidget {
  final Widget child;
  final String title;
  const AssetChart({super.key, required this.title, required this.child});
  @override
  Widget build(BuildContext context) => DetailScope.of(context) == null
      ? child
      : ExpansionTile(
          key: const PageStorageKey('plus-asset-trend'),
          title: Text(title),
          children: [child]);
}
