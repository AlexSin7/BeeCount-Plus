part of 'beecount_adapter.dart';

class GroupsPage extends StatefulWidget {
  final List<AccountRef> accounts;
  final Map<String, Rate> rates;
  final Future<void> Function(AccountRef, String) open;
  final VoidCallback refresh;
  final String? initialAction;
  final bool hidden;
  final BankBatch? batch;
  final BankFormStyle Function(BuildContext) style;
  final Future<List<AccountRef>> Function()? snapshot;
  const GroupsPage(
      {super.key,
      this.batch,
      required this.style,
      this.snapshot,
      required this.accounts,
      required this.rates,
      required this.open,
      this.initialAction,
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
    }, initial: true)
        .then((_) {
      if (!mounted || broken || widget.initialAction == null) return;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
        if (widget.initialAction == 'bank' &&
            (widget.batch == null ||
                widget.hidden ||
                widget.snapshot == null)) {
          await confirm(t(
              '请先启用账户、显示金额并切换至个人账本。',
              'Enable accounts, show balances and select a personal ledger.',
              '請先啟用帳戶、顯示金額並切換至個人帳本。'));
        } else {
          await run(widget.initialAction == 'bank' ? newBank : () => edit());
        }
        if (mounted && ModalRoute.of(context)?.isCurrent == true)
          Navigator.pop(context);
      });
    });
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
    final plan = await Navigator.push<BankPlan>(
        context,
        MaterialPageRoute(
            builder: (_) => BankWizard(
                style: widget.style,
                duplicate: (plan) =>
                    groups.any((g) =>
                        g.name.trim().toLowerCase() ==
                        plan.group.name.toLowerCase()) ||
                    widget.accounts.any((a) => plan.rows.any((r) =>
                        r.name.toLowerCase() ==
                        a.label.trim().toLowerCase())))));
    if (plan == null || !mounted || batch == null || widget.hidden) return;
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
  }

  Future<void> save(List<Group> next) async {
    await store!.write(groups, next);
    groups = next;
  }

  Future<bool> confirm(String text) =>
      widget.style(context).warn(context, t('确认', 'Confirm', '確認'), text);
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
    final choices = widget.accounts
        .where((a) =>
            !used.contains(a.id) &&
            digits.containsKey(a.code) &&
            a.id.isNotEmpty &&
            widget.accounts.where((b) => b.id == a.id).length == 1)
        .toList();
    final group = await Navigator.push<Group>(
        context,
        MaterialPageRoute(
            builder: (_) =>
                GroupEditor(style: widget.style, group: g, choices: choices)));
    if (group == null || !mounted) return;
    for (final e in group.links.entries) {
      resolve(widget.accounts, e.value, e.key);
    }
    await save([
      for (final old in groups)
        if (old != g) old,
      group
    ]);
  }

  final expanded = <String>{};
  Widget card(Group g) {
    final ui = widget.style(context);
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
    final amount = widget.hidden
        ? '••••'
        : !complete
            ? t('账户或余额待核对', 'Check balances', '帳戶或餘額待核對')
            : total == null
                ? t('缺少汇率', 'Missing rate', '缺少匯率')
                : '${g.display} ${decimal(total, scale(g.display))}';
    final open = expanded.contains(g.id);
    final editLabel = t('编辑分组', 'Edit group', '編輯群組');
    return ui.section([
      ui.row(
          g.name,
          '${g.links.keys.join(' · ')}\n$amount',
          bankIcon(g.icon),
          () => setState(() {
                if (open) {
                  expanded.remove(g.id);
                } else {
                  expanded.add(g.id);
                }
              }),
          ui.icon(open ? 'ChevronUp' : 'ChevronDown'),
          false),
      if (open) ...[
        for (final a in rows)
          if (!g.hideZero || a.balance != BigInt.zero) ...[
            ui.divider,
            ui.row(
                '${a.code}   ${widget.hidden ? '••••' : a.balance == null ? '—' : decimal(a.balance!, scale(a.code))}',
                widget.hidden
                    ? a.label
                    : '${a.label} · ${prices[a.code] ?? '—'} ${widget.rates[a.code]?.date ?? ''}',
                'Globe',
                () => run(() => widget.open(a, 'detail')),
                ui.action(t('记账', 'Record', '記帳'), 'Ellipsis', () async {
                  final kind = await ui.sheet(context, a.label, [
                    for (final item in [
                      ('income', t('收入', 'Income', '收入'), 'Banknote'),
                      ('expense', t('支出', 'Expense', '支出'), 'Wallet'),
                      ('transfer', t('转账', 'Transfer', '轉帳'), 'ArrowLeftRight')
                    ])
                      (item.$1, item.$2, '', item.$3)
                  ]);
                  if (mounted && kind != null)
                    await run(() => widget.open(a, kind));
                }),
                false)
          ],
        ui.divider,
        ui.row(
            editLabel, null, 'Pencil', () => run(() => edit(g)), null, false),
        if (complete) ...[
          ui.divider,
          ui.row(
              t('记一笔', 'Record expense', '記一筆'),
              g.record,
              'CirclePlus',
              () => run(() => widget.open(
                  rows.singleWhere((a) => a.code == g.record), 'expense')),
              null,
              false),
          if (rows.length > 1 && !widget.hidden) ...[
            ui.divider,
            ui.row(
                t('换汇试算', 'FX preview', '換匯試算'),
                null,
                'ArrowLeftRight',
                () => Navigator.push(context,
                    MaterialPageRoute(builder: (_) => Exchange(g, prices))),
                null,
                false)
          ]
        ],
        ui.divider,
        ui.row(
            t('解散分组', 'Dissolve group', '解散群組'),
            t('保留账户和交易', 'Keeps accounts and transactions', '保留帳戶與交易'),
            'Trash2',
            () => run(() async {
                  if (await ui.warn(
                      context,
                      t('解散分组？', 'Dissolve group?', '解散群組？'),
                      t(
                          '只解除关联，保留原账户和全部交易。',
                          'Only links are removed. All accounts and transactions remain.',
                          '只解除關聯，保留原帳戶和全部交易。')))
                    await save([...groups]..remove(g));
                }),
            null,
            true)
      ]
    ]);
  }

  Future<void> tools() async {
    final ui = widget.style(context);
    final action = await ui.sheet(context, t('更多', 'More', '更多'), [
      ('refresh', t('刷新汇率', 'Refresh rates', '重新整理匯率'), '', 'RefreshCw'),
      (
        'backup',
        t('备份分组', 'Back up groups', '備份群組'),
        t('仅导出分组关系和偏好', 'Links and preferences only', '僅匯出群組關聯與偏好'),
        'Download'
      ),
      ('restore', t('合并恢复', 'Merge backup', '合併還原'), '', 'Upload')
    ]);
    if (!mounted) return;
    if (action == 'refresh') widget.refresh();
    if (action == 'backup') await run(backup);
    if (action == 'restore') await run(restore);
  }

  @override
  Widget build(BuildContext context) {
    final ui = widget.style(context);
    final title = t('多币种账户', 'Multi-currency accounts', '多幣別帳戶');
    final manage = t('更多', 'More', '更多');
    if (widget.initialAction != null && !broken)
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    return ui.manage(
        title,
        AbsorbPointer(
            absorbing: busy,
            child: ui.body([
              if (broken)
                ui.section([
                  ui.row(
                      t('恢复上一版', 'Restore previous copy', '還原上一版'),
                      t('分组数据损坏，已停止写入', 'Damaged metadata. Writes blocked.',
                          '群組資料損壞，已停止寫入'),
                      'RefreshCw',
                      () => run(() async {
                            if (await confirm(t(
                                '恢复上一份本机副本并保留损坏文件？',
                                'Restore previous copy and retain damaged file?',
                                '還原上一份本機副本並保留損壞檔案？'))) {
                              groups = await store!.recover(widget.accounts);
                              assetRevision.value++;
                              broken = false;
                            }
                          }),
                      null,
                      false)
                ])
              else ...[
                if (groups.isEmpty && !busy)
                  ui.section([
                    ui.row(
                        t('暂无多币种账户', 'No groups yet', '尚無多幣別帳戶'),
                        t(
                            '在资产页点「＋」新建银行卡或关联已有账户。',
                            'Use + in Assets to create a bank or link accounts.',
                            '在資產頁點「＋」新增銀行卡或關聯現有帳戶。'),
                        'Wallet',
                        null,
                        null,
                        false)
                  ]),
                for (final g in groups) card(g)
              ]
            ])),
        [if (!broken) ui.action(manage, 'Ellipsis', busy ? null : tools)]);
  }
}

String bankIcon(String icon) =>
    const {
      '🏦': 'Landmark',
      '💳': 'CreditCard',
      '💰': 'Coins',
      '🌐': 'Globe'
    }[icon] ??
    'Wallet';

class GroupEditor extends StatefulWidget {
  final BankFormStyle Function(BuildContext) style;
  final Group? group;
  final List<AccountRef> choices;
  const GroupEditor(
      {super.key,
      required this.style,
      required this.group,
      required this.choices});
  @override
  State<GroupEditor> createState() => _GroupEditorState();
}

class _GroupEditorState extends State<GroupEditor> {
  late final name = TextEditingController(text: widget.group?.name ?? '');
  late final links = <String, String>{...?widget.group?.links};
  late String record = widget.group?.record ?? '',
      display = widget.group?.display ?? '',
      icon = widget.group?.icon ?? '🏦';
  late bool hide = widget.group?.hideZero ?? false;
  String t(String a, String b, String c) => tr(context, a, b, c);
  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ui = widget.style(context);
    final title = widget.group == null
        ? t('新建分组', 'New group', '新增群組')
        : t('编辑分组', 'Edit group', '編輯群組');
    final valid = links.isNotEmpty &&
        links.entries.every((e) =>
            widget.choices.any((a) => a.id == e.value && a.code == e.key));
    final options = widget.choices
        .where((a) => !links.containsKey(a.code) && !links.containsValue(a.id))
        .toList();
    final icons = {
      '🏦': t('银行', 'Bank', '銀行'),
      '💳': t('银行卡', 'Card', '銀行卡'),
      '💰': t('资金', 'Funds', '資金'),
      '🌐': t('全球', 'Global', '全球')
    };
    final iconLabel = t('分组图标', 'Group icon', '群組圖示');
    Widget picker(String label, String code, ValueChanged<String> change) =>
        ui.menu(label, ui.currency(code), () async {
          final result =
              await ui.pick(context, label, links.keys.toList(), code);
          if (mounted && result != null && links.containsKey(result))
            setState(() => change(result));
        });
    final basic = ui.section([
      ValueListenableBuilder<TextEditingValue>(
          valueListenable: name,
          builder: (_, v, child) => ui.field(
              const Key('group-name'),
              t('分组名称', 'Group name', '群組名稱'),
              name,
              null,
              null,
              v.text.trim().length > 100
                  ? t('最多 100 个字符', '100 characters maximum', '最多 100 個字元')
                  : null)),
      const SizedBox(height: 10),
      ui.row(iconLabel, icons[icon], bankIcon(icon), () async {
        final result = await ui.sheet(context, iconLabel, [
          for (final e in icons.entries) (e.key, e.value, '', bankIcon(e.key))
        ]);
        if (mounted && result != null) setState(() => icon = result);
      }, null, false),
      ui.divider,
      ui.toggle(t('隐藏零余额', 'Hide zero balances', '隱藏零餘額'), hide,
          (v) => setState(() => hide = v))
    ]);
    final linkTitle = t('关联已有账户', 'Link existing accounts', '關聯現有帳戶');
    final linked = ui.section([
      Text(linkTitle,
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
      const SizedBox(height: 6),
      Text(
          t(
              '每个币种可选一个账户，不改变余额和流水。',
              'One account per currency. Balances and transactions stay unchanged.',
              '每種幣別可選一個帳戶，不變更餘額和交易。'),
          style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor)),
      const SizedBox(height: 8),
      for (final e in links.entries) ...[
        ui.row(
            e.key,
            widget.choices
                    .where((a) => a.id == e.value && a.code == e.key)
                    .firstOrNull
                    ?.label ??
                t('关联失效，请解除', 'Unavailable. Unlink this account.', '關聯失效，請解除'),
            'Check', () async {
          final result = await ui.sheet(context, e.key, [
            if (e.key != links.keys.first)
              ('top', t('置顶', 'Move to top', '置頂'), '', 'ArrowUpRight'),
            ('unlink', t('解除关联', 'Unlink', '解除關聯'), '', 'X')
          ]);
          if (!mounted || result == null) return;
          setState(() {
            if (result == 'top') {
              final sorted = {e.key: e.value, ...links};
              links
                ..clear()
                ..addAll(sorted);
            } else {
              links.remove(e.key);
              if (record == e.key) record = links.keys.firstOrNull ?? '';
              if (display == e.key) display = links.keys.firstOrNull ?? '';
            }
          });
        }, ui.icon('Ellipsis'), false),
        ui.divider
      ],
      for (final a in options)
        KeyedSubtree(
            key: ValueKey('link-${a.id}'),
            child: ui.row(
                a.label,
                ui.currency(a.code),
                'Wallet',
                () => setState(() {
                      links[a.code] = a.id;
                      if (links.length == 1) record = display = a.code;
                    }),
                ui.icon('CirclePlus'),
                false)),
      if (options.isEmpty && links.isEmpty)
        Text(t(
            '没有可关联的账户。请先在资产页添加账户。',
            'No eligible accounts. Add an account in Assets first.',
            '沒有可關聯的帳戶，請先在資產頁新增帳戶。'))
    ]);
    final fields = [
      basic,
      if (links.isNotEmpty)
        ui.section([
          picker(t('默认记账币种', 'Default entry currency', '預設記帳幣別'), record,
              (v) => record = v),
          ui.divider,
          picker(t('展示币种', 'Display currency', '顯示幣別'), display,
              (v) => display = v)
        ])
    ];
    return ui.page(
        title,
        LayoutBuilder(
            builder: (c, b) => features.value.layout &&
                    b.maxWidth >= 720 &&
                    b.maxHeight >= 320 &&
                    MediaQuery.textScalerOf(c).scale(16) <= 20
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                        Expanded(child: ui.body(fields)),
                        Expanded(child: ui.body([linked]))
                      ])
                : ui.body([...fields, linked])),
        ValueListenableBuilder<TextEditingValue>(
            valueListenable: name,
            builder: (c, v, _) => ui.save(
                !valid || v.text.trim().isEmpty || v.text.trim().length > 100
                    ? null
                    : () => Navigator.pop(
                        context,
                        Group(
                            widget.group?.id ?? const Uuid().v4(),
                            v.text.trim(),
                            icon,
                            record,
                            display,
                            hide,
                            links)))));
  }
}
