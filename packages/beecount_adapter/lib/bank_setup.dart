part of 'beecount_adapter.dart';

typedef BankRow = ({String name, String code, String id, double opening});
typedef BankBatch = Future<void> Function(List<BankRow> rows);

class BankPlan {
  final Group group;
  final List<BankRow> rows;
  BankPlan._(this.group, this.rows);
  factory BankPlan(String name, Map<String, String> balances, String record,
      String display) {
    final label = name.trim();
    if (label.isEmpty || label.length > 40 || balances.length < 2)
      throw const FormatException('bank');
    final rows = <BankRow>[];
    for (final e in balances.entries) {
      final units = minor(e.key, e.value.trim());
      final opening = double.parse(decimal(units, scale(e.key)));
      if (nativeMinor(e.key, opening) != units)
        throw const FormatException('precision');
      rows.add((
        name: '$label · ${e.key}',
        code: e.key,
        id: const Uuid().v4(),
        opening: opening
      ));
    }
    return BankPlan._(
        Group(const Uuid().v4(), label, '🏦', record, display, false,
            {for (final r in rows) r.code: r.id}),
        List.unmodifiable(rows));
  }
}

extension BankSetup on GroupStore {
  File get pending => File('${file.path}.pending');
  Future<void> createBank(
          List<Group> before, BankPlan plan, BankBatch create) =>
      _exclusive(() async {
        final existing = await read();
        if (pack(before) != pack(existing) ||
            await pending.exists() ||
            existing.any((g) =>
                g.name.trim().toLowerCase() == plan.group.name.toLowerCase()))
          throw StateError('duplicate or pending');
        final next = [...existing, plan.group];
        unpack(pack(next));
        final tmp = File('${pending.path}.${plan.group.id}');
        await tmp.writeAsString(pack([plan.group]), flush: true);
        unpack(await tmp.readAsString());
        await tmp.rename(pending.path);
        // The callback returns only after Drift commits all rows. An exception may
        // also mean that the commit succeeded but its acknowledgement was lost.
        await create(plan.rows);
        await _replace(existing, next);
        await pending.delete();
      });
  Future<List<Group>> reconcile(List<AccountRef> accounts,
          {bool discardAbsent = false}) =>
      _exclusive(() async {
        final existing = await read();
        if (!await pending.exists()) return existing;
        final g = unpack(await pending.readAsString()).single;
        if (existing.any((old) => pack([old]) == pack([g]))) {
          await pending.delete();
          return existing;
        }
        final matches =
            accounts.where((a) => g.links.values.contains(a.id)).toList();
        if (matches.isEmpty && discardAbsent) {
          await pending.delete();
          return existing;
        }
        for (final link in g.links.entries) {
          resolve(matches, link.value, link.key);
        }
        final next = [...existing, g];
        await _replace(existing, next);
        await pending.delete();
        return next;
      });
}

// UI factories are supplied by BeeCount so the extension has no host dependency.
typedef BankFormStyle = ({
  Widget Function(String title, Widget content, Widget save) page,
  Widget Function(List<Widget> children) section,
  Widget Function(List<Widget> children) body,
  Widget Function(String title, String subtitle, VoidCallback? tap) menu,
  Widget Function(Key key, String label, TextEditingController controller,
      String? code, VoidCallback? remove, String? error) field,
  Widget Function(VoidCallback? save) save,
  Widget bank,
  String nameLabel,
  String balanceLabel,
  String Function(String code) currency,
  Future<String?> Function(BuildContext context, String title,
      List<String> codes, String current) pick,
  Future<bool> Function(
      BuildContext context, String title, String lines) confirm,
});

class BankWizard extends StatefulWidget {
  final BankFormStyle Function(BuildContext) style;
  final bool Function(BankPlan) duplicate;
  const BankWizard({super.key, required this.style, required this.duplicate});
  @override
  State<BankWizard> createState() => _BankWizardState();
}

class _BankWizardState extends State<BankWizard> {
  final name = TextEditingController();
  final amounts = {
    for (final code in ['CNY', 'HKD']) code: TextEditingController()
  };
  final errors = <String, String>{};
  String record = 'CNY', display = 'CNY';
  bool busy = false;
  String t(String a, String b, String c) => tr(context, a, b, c);
  @override
  void dispose() {
    name.dispose();
    for (final ctrl in amounts.values) {
      ctrl.dispose();
    }
    super.dispose();
  }

  Future<void> choose(
      String title, String? selected, void Function(String) update) async {
    if (busy) return;
    final options = selected == null
        ? digits.keys.where((c) => !amounts.containsKey(c)).toList()
        : amounts.keys.toList();
    FocusScope.of(context).unfocus();
    setState(() => busy = true);
    try {
      final code = await widget
          .style(context)
          .pick(context, title, options, selected ?? '');
      if (mounted && code != null && options.contains(code)) {
        setState(() {
          update(code);
          errors.clear();
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> save() async {
    if (busy) return;
    FocusScope.of(context).unfocus();
    errors.clear();
    if (name.text.trim().isEmpty || name.text.trim().length > 40)
      errors['name'] =
          t('请输入 1 至 40 个字符', 'Enter 1–40 characters', '請輸入 1 至 40 個字元');
    for (final e in amounts.entries) {
      try {
        final n = minor(e.key, e.value.text.trim());
        if (nativeMinor(e.key, double.parse(decimal(n, scale(e.key)))) != n)
          throw const FormatException();
      } on FormatException {
        final d = scale(e.key);
        errors[e.key] = t(
            '请填写余额，最多 $d 位小数，无余额填 0。',
            'Enter a balance with up to $d decimals, or 0.',
            '請填寫餘額，最多 $d 位小數，無餘額填 0。');
      }
    }
    if (errors.isNotEmpty) {
      setState(() {});
      return;
    }
    final plan = BankPlan(
        name.text, amounts.map((k, v) => MapEntry(k, v.text)), record, display);
    if (widget.duplicate(plan)) {
      setState(() => errors['name'] = t('名称重复，请关联已有账户。',
          'Name in use. Link existing accounts.', '名稱重複，請關聯已有帳戶。'));
      return;
    }
    setState(() => busy = true);
    try {
      final lines = plan.rows
          .map((r) =>
              '${r.name}   ${decimal(nativeMinor(r.code, r.opening), scale(r.code))}')
          .join('\n');
      final ok = await widget.style(context).confirm(context,
          t('确认创建以下账户？', 'Create these accounts?', '確認建立以下帳戶？'), lines);
      if (mounted && ok) Navigator.pop(context, plan);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ui = widget.style(context);
    final add = t('添加币种', 'Add currency', '新增幣別');
    final entry = t('默认记账币种', 'Default entry currency', '預設記帳幣別');
    final show = t('展示币种', 'Display currency', '顯示幣別');
    final basics = ui.section([
      ui.field(const Key('bank-name'), ui.nameLabel, name, null, null,
          errors['name']),
      const SizedBox(height: 10),
      ui.menu(entry, ui.currency(record),
          () => choose(entry, record, (c) => record = c)),
      const Divider(height: 1),
      ui.menu(show, ui.currency(display),
          () => choose(show, display, (c) => display = c))
    ]);
    final balances = ui.section([
      for (final e in amounts.entries) ...[
        ui.field(
            ValueKey('opening-${e.key}'),
            '${ui.currency(e.key)} · ${ui.balanceLabel}',
            e.value,
            e.key,
            amounts.length <= 2
                ? null
                : () => setState(() {
                      amounts.remove(e.key);
                      errors.remove(e.key);
                      if (record == e.key) record = amounts.keys.first;
                      if (display == e.key) display = amounts.keys.first;
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        e.value.dispose();
                      });
                    }),
            errors[e.key]),
        const SizedBox(height: 10)
      ],
      if (amounts.length < digits.length)
        KeyedSubtree(
            key: const Key('bank-add-code'),
            child: ui.menu(
                add,
                t('每个币种独立记录余额', 'Separate balance per currency', '每個幣別獨立記錄餘額'),
                () => choose(
                    add, null, (c) => amounts[c] = TextEditingController())))
    ]);
    final intro = ui.section([
      ui.bank,
      const SizedBox(height: 8),
      Text(
          t(
              '每个币种将创建一个银行卡账户。已有账户请使用「新建分组」。',
              'One bank account per currency. Use New group to link existing accounts.',
              '每個幣別將建立一個銀行卡帳戶。已有帳戶請使用「新增群組」。'),
          style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor))
    ]);
    final body = LayoutBuilder(builder: (c, b) {
      final wide = features.value.layout &&
          b.maxWidth >= 720 &&
          b.maxHeight >= 320 &&
          MediaQuery.textScalerOf(c).scale(16) <= 20;
      return wide
          ? Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(child: ui.body([intro, basics])),
              Expanded(child: ui.body([balances]))
            ])
          : ui.body([intro, basics, balances]);
    });
    return ui.page(t('新建多币种银行卡', 'New multi-currency bank', '新增多幣別銀行卡'), body,
        ui.save(busy ? null : save));
  }
}

Future<void> chooseAccountMode(
    BuildContext context, VoidCallback native, VoidCallback groups) async {
  if (!features.value.currency) {
    native();
    return;
  }
  final choice = await showModalBottomSheet<bool>(
      context: context,
      useSafeArea: true,
      builder: (c) => SafeArea(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
            ListTile(
                leading: const Icon(Icons.account_balance_wallet_outlined),
                title: Text(tr(c, '单币种账户', 'Single-currency account', '單幣別帳戶')),
                onTap: () => Navigator.pop(c, false)),
            ListTile(
                key: const Key('multi-mode'),
                leading: const Icon(Icons.account_balance_outlined),
                title: Text(tr(c, '多币种账户', 'Multi-currency account', '多幣別帳戶')),
                subtitle: Text(tr(c, '新建银行卡或关联已有账户',
                    'Create a bank or link existing accounts', '新增銀行卡或關聯已有帳戶')),
                onTap: () => Navigator.pop(c, true))
          ])));
  if (context.mounted && choice != null) {
    if (choice) {
      groups();
    } else {
      native();
    }
  }
}
