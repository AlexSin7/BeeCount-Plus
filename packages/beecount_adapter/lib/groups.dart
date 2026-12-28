part of 'beecount_adapter.dart';

class GroupsPage extends StatefulWidget {
  final List<AccountRef> accounts;
  final Map<String, Rate> rates;
  final Future<void> Function(AccountRef, String) open;
  final VoidCallback create, refresh;
  final bool hidden;
  final BankBatch? batch;
  final Future<List<AccountRef>> Function()? snapshot;
  const GroupsPage(
      {super.key,
      this.batch,
      this.snapshot,
      required this.accounts,
      required this.rates,
      required this.open,
      required this.create,
      required this.refresh,
      required this.hidden});
  @override
  State<GroupsPage> createState() => _GroupsState();
}

class _GroupsState extends State<GroupsPage> {
  GroupStore? store;
  List<Group> groups = [];
  bool busy = true, broken = false;
  String t(String a, String b, String c) => tr(context, a, b, c);
  @override
  void initState() {
    super.initState();
    run(() async {
      store = await GroupStore.open();
      groups = await store!.read();
    }, initial: true);
  }

  Future<void> run(Future<void> Function() op, {bool initial = false}) async {
    if (busy && !initial) return;
    if (initial) {
      busy = true;
    } else {
      setState(() => busy = true);
    }
    try {
      await op();
    } catch (_) {
      if (initial) broken = true;
      if (mounted) failure(context);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> newBank() async {
    final local = store!;
    final snapshot = widget.snapshot!;
    final batch = widget.batch;
    if (await local.pending.exists()) {
      final accounts = await snapshot();
      if (!mounted) return;
      if (!await confirm(t(
          '上次创建未完成。核对已创建的账户并恢复分组？未写入时仅清理待办，不创建或删除账户。',
          'Check the interrupted setup? Recover links or clear an uncommitted request without creating or deleting accounts.',
          '上次建立未完成。核對並還原群組？未寫入時僅清理待辦。'))) return;
      groups = await local.reconcile(accounts, discardAbsent: true);
      assetRevision.value++;
      return;
    }
    if (!mounted) return;
    final plan = await showDialog<BankPlan>(
        context: context, builder: (_) => const BankWizard());
    if (plan == null || !mounted) return;
    if (batch == null || widget.hidden) return;
    final lines = plan.rows
        .map((r) =>
            '${r.name}  ${decimal(nativeMinor(r.code, r.opening), scale(r.code))}')
        .join('\n');
    if (groups.any(
            (g) => g.name.toLowerCase() == plan.group.name.toLowerCase()) ||
        widget.accounts.any((a) => plan.rows
            .any((row) => row.name.toLowerCase() == a.label.toLowerCase()))) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(t(
              '已存在同名账户，请改用关联已有账户。',
              'Duplicate name. Link the existing accounts instead.',
              '已有同名帳戶，請關聯現有帳戶。'))));
      return;
    }
    if (!await confirm(
            '${t("确认创建以下原生账户？", "Create these accounts?", "確認建立以下原生帳戶？")}\n$lines') ||
        !mounted) return;
    try {
      await local.createBank(groups, plan, batch);
    } catch (_) {
      if (!await local.pending.exists() ||
          unpack(await local.pending.readAsString()).single.id != plan.group.id)
        rethrow;
      final result =
          await local.reconcile(await snapshot(), discardAbsent: true);
      if (!result.any((g) => g.id == plan.group.id)) rethrow;
    }
    groups = await local.read();
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> save(List<Group> next) async {
    await store!.write(groups, next);
    groups = next;
  }

  Future<bool> confirm(String text) async =>
      await showDialog<bool>(
          context: context,
          builder: (c) =>
              AlertDialog(scrollable: true, content: Text(text), actions: [
                TextButton(
                    onPressed: () => Navigator.pop(c, false),
                    child: Text(MaterialLocalizations.of(c).cancelButtonLabel)),
                TextButton(
                    onPressed: () => Navigator.pop(c, true),
                    child: Text(MaterialLocalizations.of(c).okButtonLabel))
              ])) ??
      false;
  Future<void> backup() async {
    if (!await confirm(t(
        '文件含账户名称及标识，未加密。请保存到可信位置。',
        'Unencrypted names and IDs. Save privately.',
        '檔案包含未加密的帳戶名稱及識別碼，請妥善保存。'))) return;
    final bytes = utf8.encode(pack(groups));
    final path = await FilePicker.platform
        .saveFile(fileName: 'BeeCount-Plus.json', bytes: bytes);
    if (path != null && !Platform.isIOS && !Platform.isAndroid)
      await File(path).writeAsBytes(bytes, flush: true);
  }

  Future<void> restore() async {
    final pick = await FilePicker.platform.pickFiles();
    if (pick == null) return;
    final file = File(pick.files.single.path!);
    if (await file.length() > 1000000) throw const FormatException();
    final data = unpack(await file.readAsString());
    final next = [...groups];
    for (final g in data) {
      for (final e in g.links.entries) {
        resolve(widget.accounts, e.value, e.key);
      }
      if (!groups.any((old) => pack([old]) == pack([g]))) next.add(g);
    }
    validate(next);
    if (mounted &&
        await confirm(t(
            '新增 ${next.length - groups.length} 个分组？',
            'Add ${next.length - groups.length} groups?',
            '新增 ${next.length - groups.length} 個群組？'))) await save(next);
  }

  Future<void> edit([Group? g]) async {
    final used = groups
        .where((v) => v.id != g?.id)
        .expand((v) => v.links.values)
        .toSet();
    final counts = <String, int>{};
    for (final a in widget.accounts) {
      counts.update(a.id, (n) => n + 1, ifAbsent: () => 1);
    }
    final choices = widget.accounts
        .where((a) =>
            !used.contains(a.id) &&
            digits.containsKey(a.code) &&
            a.id.isNotEmpty &&
            counts[a.id] == 1)
        .toList();
    final links = <String, String>{...?g?.links};
    var name = g?.name ?? '',
        icon = g?.icon ?? '🏦',
        hide = g?.hideZero ?? false,
        record = g?.record ?? '',
        display = g?.display ?? '';
    final ok = await showDialog<bool>(
        context: context,
        builder: (c) => StatefulBuilder(builder: (c, change) {
              Widget select(
                      String label, String current, ValueChanged<String> fn) =>
                  DropdownButtonFormField<String>(
                      decoration: InputDecoration(labelText: label),
                      value: links.containsKey(current) ? current : null,
                      items: [
                        for (final key in links.keys)
                          DropdownMenuItem(value: key, child: Text(key))
                      ],
                      onChanged: (v) => change(() => fn(v!)));
              return AlertDialog(
                  scrollable: true,
                  title: Text(t('多币种账户', 'Multi-currency account', '多幣別帳戶')),
                  content: SizedBox(
                      width: 420,
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        TextFormField(
                            initialValue: name,
                            maxLength: 100,
                            decoration: InputDecoration(
                                labelText: t('名称', 'Name', '名稱')),
                            onChanged: (v) => change(() => name = v.trim())),
                        DropdownButton<String>(
                            value: icon,
                            items: [
                              for (final i in {'🏦', '💳', '💰', '🌐', icon})
                                DropdownMenuItem(value: i, child: Text(i))
                            ],
                            onChanged: (v) => change(() => icon = v!)),
                        for (final key in links.keys)
                          ListTile(
                              title: Text(key),
                              subtitle: Text(choices
                                      .where((a) =>
                                          a.id == links[key] && a.code == key)
                                      .firstOrNull
                                      ?.label ??
                                  '⚠'),
                              leading: IconButton(
                                  icon: const Icon(Icons.arrow_upward),
                                  onPressed: () => change(() {
                                        final copy = {
                                          key: links[key]!,
                                          ...links
                                        };
                                        links
                                          ..clear()
                                          ..addAll(copy);
                                      })),
                              trailing: IconButton(
                                  icon: const Icon(Icons.link_off),
                                  onPressed: () => change(() {
                                        links.remove(key);
                                        if (record == key)
                                          record = links.keys.firstOrNull ?? '';
                                        if (display == key)
                                          display =
                                              links.keys.firstOrNull ?? '';
                                      }))),
                        for (final a in choices.where((a) =>
                            !links.containsKey(a.code) &&
                            !links.containsValue(a.id)))
                          ListTile(
                              leading: const Icon(Icons.add_link),
                              title: Text('${a.label} · ${a.code}'),
                              onTap: () => change(() {
                                    links[a.code] = a.id;
                                    if (links.length == 1)
                                      record = display = a.code;
                                  })),
                        if (links.isNotEmpty) ...[
                          select(t('默认记账', 'Default entry', '預設記帳'), record,
                              (v) => record = v),
                          select(t('展示币种', 'Display currency', '顯示幣別'), display,
                              (v) => display = v)
                        ],
                        SwitchListTile(
                            value: hide,
                            title:
                                Text(t('隐藏零余额', 'Hide zero balances', '隱藏零餘額')),
                            onChanged: (v) => change(() => hide = v))
                      ])),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(c),
                        child: Text(
                            MaterialLocalizations.of(c).cancelButtonLabel)),
                    TextButton(
                        onPressed: links.isEmpty || name.isEmpty
                            ? null
                            : () => Navigator.pop(c, true),
                        child: Text(MaterialLocalizations.of(c).okButtonLabel))
                  ]);
            }));
    if (ok != true) return;
    for (final e in links.entries) {
      resolve(widget.accounts, e.value, e.key);
    }
    final updated = Group(
        g?.id ?? const Uuid().v4(), name, icon, record, display, hide, links);
    await save([
      for (final old in groups)
        if (old != g) old,
      updated
    ]);
  }

  Widget card(Group g) {
    final rows = <AccountRef>[];
    for (final e in g.links.entries) {
      try {
        rows.add(resolve(widget.accounts, e.value, e.key));
      } on StateError {
        continue;
      }
    }
    final prices = widget.rates.map((k, v) => MapEntry(k, v.price));
    final complete =
        rows.length == g.links.length && rows.every((a) => a.balance != null);
    final total = complete
        ? value({for (final a in rows) a.code: a.balance!}, g.display, prices)
        : null;
    return Card(
        child: ExpansionTile(
            key: PageStorageKey(g.id),
            title: Text('${g.icon} ${g.name}'),
            subtitle: Text(!complete
                ? t('账户或余额待核对', 'Check linked accounts and balances',
                    '帳戶或餘額待核對')
                : total == null
                    ? t('缺少有效汇率', 'Missing rates', '缺少有效匯率')
                    : widget.hidden
                        ? '••••'
                        : '${g.display} ${decimal(total, scale(g.display))}'),
            children: [
          for (final a in rows)
            if (!g.hideZero || a.balance != BigInt.zero)
              ListTile(
                  title: Text(
                      '${a.code}  ${widget.hidden ? '••••' : a.balance == null ? '—' : decimal(a.balance!, scale(a.code))}'),
                  subtitle: Text(widget.hidden
                      ? a.label
                      : '${a.label} · ${prices[a.code] ?? '—'} ${widget.rates[a.code]?.date ?? ''}'),
                  onTap: () => run(() => widget.open(a, 'detail')),
                  trailing: PopupMenuButton<String>(
                      onSelected: (v) => run(() => widget.open(a, v)),
                      itemBuilder: (c) => [
                            PopupMenuItem(
                                value: 'income',
                                child: Text(t('收入', 'Income', '收入'))),
                            PopupMenuItem(
                                value: 'expense',
                                child: Text(t('支出', 'Expense', '支出'))),
                            PopupMenuItem(
                                value: 'transfer',
                                child: Text(t('转账', 'Transfer', '轉帳')))
                          ])),
          Wrap(children: [
            IconButton(
                tooltip: t('编辑', 'Edit', '編輯'),
                icon: const Icon(Icons.edit),
                onPressed: () => run(() => edit(g))),
            if (complete) ...[
              IconButton(
                  tooltip: g.record,
                  icon: const Icon(Icons.add),
                  onPressed: () => run(() => widget.open(
                      rows.singleWhere((a) => a.code == g.record), 'expense'))),
              if (rows.length > 1 && !widget.hidden)
                IconButton(
                    tooltip: t('换汇试算', 'FX preview', '換匯試算'),
                    icon: const Icon(Icons.currency_exchange),
                    onPressed: () => Navigator.push(context,
                        MaterialPageRoute(builder: (_) => Exchange(g, prices))))
            ],
            IconButton(
                tooltip: t('解散', 'Dissolve', '解散'),
                icon: const Icon(Icons.link_off),
                onPressed: () => run(() async {
                      if (await confirm(t(
                          '解散分组？保留原账户及交易。',
                          'Dissolve group? Accounts and entries remain.',
                          '解散群組？保留原帳戶及交易。')))
                        await save([...groups]..remove(g));
                    }))
          ])
        ]));
  }

  @override
  Widget build(BuildContext context) => RouteGuard(
      child: Scaffold(
          appBar: AppBar(title: Text(t('多币种账户', 'Multi-currency', '多幣別帳戶'))),
          body: SafeArea(
              child: broken
                  ? Center(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Text(t('数据损坏，停止写入', 'Damaged metadata. Writes blocked.',
                          '資料損壞，停止寫入')),
                      TextButton(
                          onPressed: () => run(() async {
                                if (await confirm(t(
                                    '恢复上一份本机副本并保留损坏文件？',
                                    'Restore the previous local copy and retain the damaged file?',
                                    '還原上一份本機副本並保留損壞檔案？'))) {
                                  groups =
                                      await store!.recover(widget.accounts);
                                  broken = false;
                                }
                              }),
                          child: Text(
                              t('恢复上一版', 'Restore previous copy', '還原上一版')))
                    ]))
                  : AbsorbPointer(
                      absorbing: busy,
                      child: ListView(children: [
                        Wrap(children: [
                          if (widget.batch != null &&
                              widget.snapshot != null &&
                              !widget.hidden)
                            FilledButton(
                                key: const Key('create-bank'),
                                onPressed: () => run(newBank),
                                child: Text(t('新建多币种银行卡',
                                    'New multi-currency bank', '新增多幣別銀行卡'))),
                          TextButton(
                              onPressed: widget.create,
                              child: Text(
                                  t('新建原生账户', 'New native account', '新增原生帳戶'))),
                          TextButton(
                              onPressed: () => run(() => edit()),
                              child: Text(t('新建分组', 'New group', '新增群組'))),
                          TextButton(
                              onPressed: widget.refresh,
                              child:
                                  Text(t('刷新汇率', 'Refresh rates', '重新整理匯率'))),
                          TextButton(
                              onPressed: () => run(backup),
                              child: Text(t('备份', 'Backup', '備份'))),
                          TextButton(
                              onPressed: () => run(restore),
                              child: Text(t('合并恢复', 'Merge backup', '合併還原')))
                        ]),
                        for (final g in groups) card(g)
                      ])))));
}
