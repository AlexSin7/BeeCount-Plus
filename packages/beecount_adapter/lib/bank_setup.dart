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

class BankWizard extends StatefulWidget {
  const BankWizard({super.key});
  @override
  State<BankWizard> createState() => _BankWizardState();
}

class _BankWizardState extends State<BankWizard> {
  String name = '', record = 'CNY', display = 'CNY';
  final amounts = {'CNY': '', 'HKD': ''};
  String? error;
  String t(String a, String b, String c) => tr(context, a, b, c);
  @override
  Widget build(BuildContext context) {
    Widget choice(String label, String selected, ValueChanged<String> change) =>
        DropdownButtonFormField<String>(
            value: selected,
            decoration: InputDecoration(labelText: label),
            items: [
              for (final code in amounts.keys)
                DropdownMenuItem(value: code, child: Text(code))
            ],
            onChanged: (code) => setState(() => change(code!)));
    return AlertDialog(
        scrollable: true,
        title: Text(t('新建多币种银行卡', 'New multi-currency bank', '新增多幣別銀行卡')),
        content: SizedBox(
            width: 420,
            child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(t(
                      '每个币种会创建一个独立银行账户。已有账户请改用「新建分组」。',
                      'Creates one bank account per currency. Use New group for existing accounts.',
                      '每個幣別會新增一個銀行帳戶。已有帳戶請使用「新增群組」。')),
                  TextFormField(
                      key: const Key('bank-name'),
                      decoration: InputDecoration(
                          labelText: t('银行名称', 'Bank name', '銀行名稱')),
                      maxLength: 40,
                      onChanged: (v) => name = v),
                  for (final code in amounts.keys)
                    TextFormField(
                        key: ValueKey('opening-$code'),
                        initialValue: amounts[code],
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true, signed: true),
                        decoration: InputDecoration(
                            labelText:
                                '$code · ${t("初始余额", "Opening balance", "初始餘額")}',
                            suffixIcon: IconButton(
                                icon: const Icon(Icons.remove_circle_outline),
                                onPressed: amounts.length <= 1
                                    ? null
                                    : () => setState(() {
                                          amounts.remove(code);
                                          if (record == code)
                                            record = amounts.keys.first;
                                          if (display == code)
                                            display = amounts.keys.first;
                                        }))),
                        onChanged: (v) => amounts[code] = v),
                  if (amounts.length < digits.length)
                    DropdownButton<String>(
                        hint: Text(t('＋ 添加币种', '＋ Add currency', '＋ 新增幣別')),
                        items: [
                          for (final c in digits.keys
                              .where((k) => !amounts.containsKey(k)))
                            DropdownMenuItem(value: c, child: Text(c))
                        ],
                        onChanged: (v) => setState(() => amounts[v!] = '')),
                  choice(t('默认记账币种', 'Default entry', '預設記帳幣別'), record,
                      (v) => record = v),
                  choice(t('展示币种', 'Display currency', '顯示幣別'), display,
                      (v) => display = v),
                  if (error != null)
                    Text(error!,
                        style: TextStyle(
                            color: Theme.of(context).colorScheme.error))
                ])),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(MaterialLocalizations.of(context).cancelButtonLabel)),
          FilledButton(
              key: const Key('bank-commit'),
              onPressed: () {
                try {
                  final plan = BankPlan(name, amounts, record, display);
                  Navigator.pop(context, plan);
                } on FormatException {
                  setState(() => error = t(
                      '填写名称及至少两种余额，无余额填 0，核对小数位。',
                      'Enter a name and at least two balances. Enter 0 explicitly and check decimal places.',
                      '填寫名稱及至少兩種餘額，無餘額填 0，核對小數位。'));
                }
              },
              child: Text(t('创建账户', 'Create accounts', '建立帳戶')))
        ]);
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
