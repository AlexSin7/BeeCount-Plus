part of 'beecount_adapter.dart';

final assetRevision = ValueNotifier(0);

class AssetHub extends StatefulWidget {
  final List<AccountRef> accounts;
  final Map<String, String> prices;
  final bool hidden;
  final Widget Function(String id) detail;
  final Widget Function(BuildContext context, AssetBook book) builder;
  const AssetHub(
      {super.key,
      required this.accounts,
      required this.prices,
      required this.hidden,
      required this.detail,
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
  String total(BuildContext context, Group g) {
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
        : '${g.display} ${decimal(n, scale(g.display))}';
  }

  Widget detail(Group g) => _BankDetail(key: ValueKey(g.id), groupId: g.id);
  Iterable<Widget> tiles(BuildContext c) sync* {
    for (final g in groups) {
      final selected = DetailScope.selection(c) == g.id;
      yield Card(
          key: ValueKey('asset-bank-${g.id}'),
          clipBehavior: Clip.antiAlias,
          child: ListTile(
              selected: selected,
              selectedTileColor:
                  Theme.of(c).colorScheme.primary.withValues(alpha: .11),
              leading: g.icon == '🏦'
                  ? const Icon(Icons.account_balance_outlined)
                  : Text(g.icon, style: const TextStyle(fontSize: 23)),
              title: Text(g.name),
              subtitle: Text('${g.links.keys.join(' · ')}\n${total(c, g)}'),
              isThreeLine: true,
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                final show = DetailScope.of(c);
                if (show != null) {
                  show(g.id, detail(g));
                } else {
                  Navigator.push(
                      c,
                      MaterialPageRoute(
                          builder: (context) =>
                              ValueListenableBuilder<AssetBook?>(
                                  valueListenable: live,
                                  builder: (_, latest, __) => RouteGuard(
                                      child: Scaffold(
                                          appBar: AppBar(title: Text(g.name)),
                                          body: latest == null
                                              ? const SizedBox.shrink()
                                              : _AssetScope(
                                                  book: latest,
                                                  child: detail(g)))))));
                }
              }));
    }
  }
}

class _BankDetail extends StatefulWidget {
  final String groupId;

  const _BankDetail({super.key, required this.groupId});
  @override
  State<_BankDetail> createState() => _BankDetailState();
}

class _BankDetailState extends State<_BankDetail> {
  String? selection;
  @override
  Widget build(BuildContext context) {
    final book = AssetBook.of(context);
    final g = book.groups.where((g) => g.id == widget.groupId).firstOrNull;
    if (g == null)
      return Center(
          child: Text(tr(context, '账户关联已变化，请返回核对',
              'Account links changed. Go back to review.', '帳戶關聯已變更，請返回核對')));
    final code = selection ?? book.selectedCodes[g.id] ?? g.record;
    final current = g.links.containsKey(code) ? code : g.record;
    final close = DetailBack.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(children: [
            if (close != null) BackButton(onPressed: close),
            Expanded(
                child: Text('${g.name}  ·  ${book.total(context, g)}',
                    style: Theme.of(context).textTheme.titleMedium,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis))
          ])),
      SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(children: [
            for (final c in g.links.keys)
              Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                      key: ValueKey('bank-code-$c'),
                      label: Text(c),
                      selected: c == current,
                      onSelected: (_) => setState(() {
                            selection = c;
                            book.selectedCodes[g.id] = c;
                          })))
          ])),
      Expanded(
          child: KeyedSubtree(
              key: ValueKey(g.links[current]),
              child: book.host.detail(g.links[current]!)))
    ]);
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
