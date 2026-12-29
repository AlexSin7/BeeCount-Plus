part of 'beecount_adapter.dart';

String creditTitle(BuildContext c) =>
    tr(c, '信用卡共享额度', 'Shared credit limits', '信用卡共用額度');
String creditCheck(BuildContext c) =>
    tr(c, '共享额度待核对', 'Check shared limit', '共用額度待核對');
String creditSavedWarning(BuildContext c) => tr(
    c,
    '信用卡已保存，额度关联未完成。请到资产页「⋯」重新关联，勿重复建卡。',
    'Card saved. Link it in Assets → More. Do not create it again.',
    '信用卡已儲存，額度關聯未完成。請到資產頁「⋯」重新關聯，勿重複建卡。');
String creditRemove(BuildContext c) => tr(
    c,
    '移除后该卡欠款将不再占用本组额度。原卡及账单保留。',
    'Removing a card frees its share of this limit. Cards and bills are kept.',
    '移除後該卡欠款不再占用本組額度。原卡及帳單保留。');
String creditMoney(CreditGroup g, BigInt n, bool hide) =>
    hide ? '••••' : '${g.currency} ${creditText(g.currency, n)}';
String creditSummary(BuildContext c, CreditTotals? totals, bool hide) {
  if (totals == null) return creditCheck(c);
  final g = totals.group;
  if (hide) return '••••';
  return '${tr(c, "已用", "Used", "已用")} ${totals.percent} · ${tr(c, "预计可用", "Est. available", "預計可用")} ${creditMoney(g, totals.available, false)}';
}

class CreditController extends ChangeNotifier {
  CreditController() {
    reload();
  }
  List<CreditGroup>? groups;
  CreditStore? store;
  bool failed = false, disposed = false;
  int _ticket = 0;
  @override
  void dispose() {
    disposed = true;
    super.dispose();
  }

  Future<void> reload() async {
    final t = ++_ticket;
    try {
      final file = File(
          '${(await getApplicationSupportDirectory()).path}/plus-credit-v1.json');
      final local = CreditStore(file);
      store = local;
      final values = await local.read();
      if (t != _ticket) return;
      groups = values;
      failed = false;
    } catch (_) {
      if (t != _ticket) return;
      groups = null;
      failed = true;
    }
    if (!disposed) notifyListeners();
  }

  CreditGroup? find(String? id) => groups?.where((g) => g.id == id).firstOrNull;
  CreditGroup? owner(String? id) =>
      groups?.where((g) => g.accountSyncIds.contains(id)).firstOrNull;
  Future<void> save(List<CreditGroup> before, List<CreditGroup> next) async {
    if (!features.value.sharedCredit || groups == null || disposed)
      throw StateError('inactive');
    try {
      await store!.write(before, next);
    } finally {
      await reload();
    }
  }

  Future<void> recover(List<CreditCardRef> cards) async {
    final local = store!;
    final bad = await local.file.readAsString();
    try {
      unpackCredit(bad);
    } catch (_) {
      final previous = unpackCredit(await local.previous.readAsString());
      checkMembers(previous, cards);
      await local.write([], previous, damaged: bad);
      await reload();
      return;
    }
    throw StateError('already recovered');
  }
}

void checkMembers(List<CreditGroup> groups, List<CreditCardRef> cards) {
  for (final g in groups) {
    if (CreditTotals.calculate(g, cards) == null)
      throw StateError('unresolved');
  }
}

class CreditDraft {
  bool changed = false;
  CreditGroup? selected;
  List<CreditGroup>? original;
  CreditGroup? current(CreditController ctl, String? id) =>
      changed ? selected : ctl.owner(id);
  void choose(CreditController ctl, CreditGroup? group) {
    original ??= ctl.groups!;
    changed = true;
    selected = group;
  }

  bool valid(CreditController ctl, String? id, String code, bool credit) {
    if (!credit && !changed && ctl.owner(id) == null) return true;
    if (ctl.groups == null) return false;
    final target = current(ctl, id);
    if (target != null && (!credit || target.currency != code)) return false;
    return !changed || packCredit(original!) == packCredit(ctl.groups!);
  }

  Future<void> commit(CreditController ctl, String id, String code) async {
    if (!changed) return;
    if (id.isEmpty || !valid(ctl, id, code, true)) throw StateError('identity');
    final before = original!;
    final target = selected;
    final next = [
      for (final g in before)
        g.members([
          for (final a in g.accountSyncIds)
            if (a != id) a,
          if (g.id == target?.id) id
        ])
    ];
    if (target != null && !before.any((g) => g.id == target.id))
      next.add(target.members([id]));
    await ctl.save(before, next);
  }
}

typedef CreditView = ({List<CreditCardRef> cards, bool hidden});
typedef CreditStyle = BankFormStyle Function(BuildContext);

class CreditEditor extends StatefulWidget {
  final CreditStyle style;
  final List<CreditCardRef> cards;
  final List<CreditGroup> groups;
  final CreditGroup? group;
  final String? fixed;
  final bool hidden;
  const CreditEditor(
      {super.key,
      required this.style,
      required this.cards,
      required this.groups,
      this.group,
      this.fixed,
      required this.hidden});
  @override
  State<CreditEditor> createState() => _CreditEditorState();
}

class _CreditEditorState extends State<CreditEditor> {
  late final name = TextEditingController(text: widget.group?.name);
  late String code = widget.fixed ?? widget.group?.currency ?? 'CNY';
  late final amount = TextEditingController(
      text: widget.group == null
          ? ''
          : creditText(code, widget.group!.limitMinor, grouped: false));
  late final members = <String>{...?widget.group?.accountSyncIds};
  final left = GlobalKey(), right = GlobalKey();
  final scroll = ScrollController(keepScrollOffset: true);
  final secondScroll = ScrollController(keepScrollOffset: true);
  late bool mask = widget.hidden && widget.group != null;

  bool saving = false;
  @override
  void dispose() {
    scroll.dispose();
    secondScroll.dispose();
    name.dispose();
    amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ui = widget.style(context);
    String t(String a, String b, String c) => tr(context, a, b, c);
    final title = widget.group == null
        ? t('新建共享额度组', 'New credit group', '新增共用額度組')
        : t('编辑共享额度组', 'Edit credit group', '編輯共用額度組');
    final blocked = widget.groups
        .where((g) => g.id != widget.group?.id)
        .expand((g) => g.accountSyncIds)
        .toSet();
    final choices = {
      for (final a in widget.cards)
        if (a.currency == code &&
            !blocked.contains(a.id) &&
            widget.cards.where((b) => b.id == a.id).length == 1)
          a.id: a
    };
    final fields = KeyedSubtree(
        key: left,
        child: ui.section([
          ui.field(const Key('credit-name'), t('额度组名称', 'Group name', '額度組名稱'),
              name, null, null, null),
          ui.menu(
              t('授信币种', 'Currency', '授信幣別'),
              code,
              widget.fixed != null || widget.group != null
                  ? null
                  : () async {
                      final next = await ui.pick(
                          context, title, creditDigits.keys.toList(), code);
                      if (mounted && next != null && next != code) {
                        if (members.isNotEmpty &&
                            !await ui.warn(
                                context,
                                title,
                                t(
                                    '更换币种会清空已选卡和额度输入。',
                                    'Changing currency clears the selection and limit.',
                                    '更換幣別會清空已選卡和額度輸入。'))) return;
                        if (mounted)
                          setState(() {
                            members.clear();
                            amount.clear();
                            code = next;
                          });
                      }
                    }),
          if (mask)
            ui.row(t('授信总额度', 'Shared limit', '授信總額度'), '••••', 'EyeOff',
                () => setState(() => mask = false), null, false)
          else
            ui.field(const Key('credit-limit'),
                t('授信总额度', 'Shared limit', '授信總額度'), amount, code, null, null),
        ]));
    final rows = KeyedSubtree(
        key: right,
        child: ui.section([
          Text(t('成员信用卡', 'Member cards', '成員信用卡'),
              style: Theme.of(context).textTheme.titleMedium),
          for (final id in {...members, ...choices.keys})
            ui.toggle(
                choices[id]?.name ?? creditCheck(context),
                members.contains(id),
                (v) => setState(() {
                      if (v) {
                        members.add(id);
                      } else {
                        members.remove(id);
                      }
                    })),
          if (choices.isEmpty && members.isEmpty)
            Text(t(
                '还没有可关联的同币种信用卡，可以先保存额度组。',
                'No eligible cards. You can save the group first.',
                '尚無可關聯的同幣別信用卡，可先儲存額度組。'))
        ]));
    Widget pane(ScrollController controller, List<Widget> children) =>
        SingleChildScrollView(
            controller: controller,
            padding: EdgeInsets.fromLTRB(
                17, 8, 17, 24 + MediaQuery.paddingOf(context).bottom),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: children));
    return ui.page(title, LayoutBuilder(builder: (c, b) {
      if (widget.fixed != null) return ui.body([fields]);
      if (features.value.layout &&
          b.maxWidth >= 720 &&
          b.maxHeight >= 320 &&
          MediaQuery.textScalerOf(c).scale(16) <= 21)
        return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(child: pane(scroll, [fields])),
          Expanded(child: pane(secondScroll, [rows]))
        ]);
      return pane(scroll, [fields, const SizedBox(height: 12), rows]);
    }),
        ui.save(saving
            ? null
            : () async {
                setState(() => saving = true);
                try {
                  final g = CreditGroup(
                      widget.group?.id ?? const Uuid().v4(),
                      name.text.trim(),
                      code,
                      parseLimit(code, amount.text),
                      members);
                  if (widget.groups.any((v) =>
                      v.id != g.id && v.name == g.name && v.currency == code))
                    throw const FormatException();
                  if (!choices.keys.toSet().containsAll(members))
                    throw StateError('invalid');
                  if (widget.group?.accountSyncIds
                              .any((id) => !members.contains(id)) ==
                          true &&
                      !await ui.warn(context, title, creditRemove(context)))
                    return;
                  if (mounted) Navigator.pop(context, g);
                } catch (_) {
                  if (mounted)
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                        content: Text(t(
                            '请核对名称、额度精度和成员关联',
                            'Check name, limit precision and members',
                            '請核對名稱、額度精度和成員關聯'))));
                } finally {
                  if (mounted) setState(() => saving = false);
                }
              }));
  }
}

Widget _creditLine(BuildContext context, String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        spacing: 12,
        runSpacing: 4,
        children: [
          Text(label, style: TextStyle(color: Theme.of(context).hintColor)),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w600))
        ]));

class CreditPanel extends StatelessWidget {
  final CreditGroup group;
  final CreditView view;
  final CreditStyle style;
  final String? card;
  final VoidCallback? open;
  const CreditPanel(
      {super.key,
      required this.group,
      required this.view,
      required this.style,
      this.card,
      this.open});
  @override
  Widget build(BuildContext context) {
    final ui = style(context);
    final g = group;
    final totals = CreditTotals.calculate(g, view.cards);
    final hidden = view.hidden;
    String t(String a, String b, String c) => tr(context, a, b, c);
    String money(BigInt n) => creditMoney(g, n, hidden);
    final own = totals?.debts[card];
    return ui.section([
      ui.row(
          '${t("共享额度", "Shared limit", "共用額度")} · ${g.name}',
          creditSummary(context, totals, hidden),
          'CreditCard',
          open,
          null,
          false),
      if (totals != null && !hidden)
        LinearProgressIndicator(
            value: totals.progress,
            color: totals.excess > BigInt.zero
                ? Theme.of(context).colorScheme.error
                : null),
      const SizedBox(height: 8),
      _creditLine(context, t('授信总额', 'Limit', '授信總額'), money(g.limitMinor)),
      if (totals != null) ...[
        _creditLine(context, t('共享已用', 'Used', '共用已用'), money(totals.used)),
        if (own != null) ...[
          Text('${t("本卡已用", "This card", "本卡已用")}   ${money(own)}'),
          Text(
              '${t("其他卡已用", "Other cards", "其他卡已用")}   ${money(totals.used - own)}')
        ],
        if (!hidden && totals.excess > BigInt.zero)
          Text('${t("超额", "Over limit", "超額")}   ${money(totals.excess)}',
              style: TextStyle(color: Theme.of(context).colorScheme.error))
      ],
      if (card == null)
        for (final id in g.accountSyncIds) ...[
          ui.divider,
          ui.row(
              view.cards.where((a) => a.id == id).firstOrNull?.name ??
                  creditCheck(context),
              totals == null ? '—' : money(totals.debts[id]!),
              'CreditCard',
              null,
              null,
              false)
        ]
    ]);
  }
}

class CreditManager extends StatefulWidget {
  final CreditController controller;
  final CreditView view;
  final CreditStyle style;
  final String? initial;
  const CreditManager(
      {super.key,
      required this.controller,
      required this.view,
      required this.style,
      this.initial});
  @override
  State<CreditManager> createState() => _CreditManagerState();
}

class _CreditManagerState extends State<CreditManager> {
  late String? selected = widget.initial;
  bool busy = false;
  final list = GlobalKey(), details = GlobalKey();
  String t(String a, String b, String c) => tr(context, a, b, c);
  CreditController get ctl => widget.controller;
  Future<void> run(Future<void> Function() op) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await op();
    } catch (_) {
      if (mounted) failure(context);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> edit([CreditGroup? group]) async {
    final before = ctl.groups!;
    final result = await Navigator.push<CreditGroup>(
        context,
        MaterialPageRoute(
            builder: (_) => CreditEditor(
                style: widget.style,
                cards: widget.view.cards,
                groups: before,
                group: group,
                hidden: widget.view.hidden)));
    if (!mounted || result == null) return;
    checkMembers([result], widget.view.cards);
    await ctl.save(before, [
      for (final g in before) g.id == result.id ? result : g,
      if (group == null) result
    ]);
    selected = result.id;
  }

  Future<void> tools() async {
    final ui = widget.style(context);
    final before = ctl.groups;
    final title = creditTitle(context);
    final action = await ui.sheet(context, title, [
      if (before != null)
        ('backup', t('备份额度组', 'Back up groups', '備份額度組'), '', 'Download'),
      ('restore', t('导入备份', 'Import backup', '匯入備份'), '', 'Upload'),
      if (ctl.failed)
        (
          'recover',
          t('恢复上一版', 'Recover previous copy', '還原上一版'),
          '',
          'RefreshCw'
        )
    ]);
    if (!mounted || action == null) return;
    if (action == 'backup') {
      if (!await ui.warn(
          context,
          title,
          t(
              '文件含名称、额度及标识，未加密，请妥善保管。',
              'Unencrypted names, limits and IDs. Store privately.',
              '檔案包含未加密的名稱、額度及識別碼，請妥善保管。'))) return;
      final bytes = utf8.encode(packCredit(before!));
      final path = await FilePicker.platform
          .saveFile(fileName: 'SharedCredit.json', bytes: bytes);
      if (path != null && !Platform.isIOS && !Platform.isAndroid)
        await File(path).writeAsBytes(bytes, flush: true);
      return;
    }
    if (action == 'recover') {
      if (await ui.warn(
          context,
          title,
          t('恢复上次副本并保留损坏文件？', 'Recover and retain damaged file?',
              '還原並保留損壞檔案？'))) await ctl.recover(widget.view.cards);
      return;
    }
    final pick = await FilePicker.platform.pickFiles();
    if (pick == null || !mounted) return;
    final file = File(pick.files.single.path!);
    if (await file.length() > 1000000) throw const FormatException();
    final imported = unpackCredit(await file.readAsString());
    if (!mounted) return;
    final next = [...?before];
    for (final g in imported) {
      if (!next.any((v) => packCredit([v]) == packCredit([g]))) next.add(g);
    }
    packCredit(next);
    if (before != null && next.length == before.length) {
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(t('无需重复导入', 'Already imported', '無需重複匯入'))));
      return;
    }
    checkMembers(next, widget.view.cards);
    if (!await ui.warn(context, title,
        t('合并已核验的共享额度组？', 'Merge verified groups?', '合併已核驗的共用額度組？'))) return;
    if (!mounted) return;
    checkMembers(next, widget.view.cards);
    if (before != null) {
      await ctl.save(before, next);
    } else {
      final store = ctl.store!;
      final bad = await store.file.readAsString();
      try {
        unpackCredit(bad);
      } catch (_) {
        await store.write([], next, damaged: bad);
        await ctl.reload();
        return;
      }
      throw StateError('stale');
    }
  }

  @override
  Widget build(BuildContext context) {
    final ui = widget.style(context);
    final groups = ctl.groups;
    final title = creditTitle(context);
    return ui.manage(
        title,
        AbsorbPointer(
            absorbing: busy,
            child: LayoutBuilder(builder: (c, b) {
              if (groups == null)
                return Center(
                    child: ctl.failed
                        ? Text(creditCheck(context))
                        : const CircularProgressIndicator());
              final wide = features.value.layout &&
                  b.maxWidth >= 720 &&
                  b.maxHeight >= 320 &&
                  MediaQuery.textScalerOf(c).scale(16) <= 21;
              final g =
                  ctl.find(selected) ?? (wide ? groups.firstOrNull : null);
              final menu = KeyedSubtree(
                  key: list,
                  child: ui.body([
                    if (groups.isEmpty)
                      ui.section([
                        ui.row(t('新建共享额度组', 'New credit group', '新增共用額度組'),
                            null, 'Plus', () => run(() => edit()), null, false)
                      ]),
                    for (final item in groups)
                      ui.section([
                        ui.row(
                            '${item.name} · ${item.accountSyncIds.length} ${t("张卡", "cards", "張卡")}',
                            creditMoney(
                                item, item.limitMinor, widget.view.hidden),
                            'CreditCard',
                            () => setState(() => selected = item.id),
                            null,
                            false),
                        Builder(builder: (c) {
                          final totals =
                              CreditTotals.calculate(item, widget.view.cards);
                          return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(creditSummary(
                                    c, totals, widget.view.hidden)),
                                if (totals != null && !widget.view.hidden) ...[
                                  Text(
                                      '${t("已用", "Used", "已用")} ${creditMoney(item, totals.used, false)}'),
                                  const SizedBox(height: 6),
                                  LinearProgressIndicator(
                                      value: totals.progress,
                                      color: totals.excess > BigInt.zero
                                          ? Theme.of(c).colorScheme.error
                                          : null)
                                ]
                              ]);
                        })
                      ])
                  ]));
              if (g == null) return menu;
              final detail = KeyedSubtree(
                  key: details,
                  child: ui.body([
                    if (!wide)
                      ui.row(
                          t('返回额度组', 'All groups', '返回額度組'),
                          null,
                          'ChevronLeft',
                          () => setState(() => selected = null),
                          null,
                          false),
                    CreditPanel(
                        group: g, view: widget.view, style: widget.style),
                    ui.section([
                      ui.row(
                          t('编辑额度和成员', 'Edit limit and cards', '編輯額度和成員'),
                          null,
                          'Pencil',
                          () => run(() => edit(g)),
                          null,
                          false),
                      ui.divider,
                      ui.row(
                          t('解散额度组', 'Dissolve group', '解散額度組'),
                          null,
                          'Trash2',
                          () => run(() async {
                                if (await ui.warn(
                                    context, title, creditRemove(context))) {
                                  await ctl.save(
                                      groups,
                                      groups
                                          .where((v) => v.id != g.id)
                                          .toList());
                                  selected = null;
                                }
                              }),
                          null,
                          true)
                    ])
                  ]));
              return Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                        flex: wide ? 4 : 0,
                        child: Offstage(
                            offstage: !wide,
                            child: SizedBox(
                                width: wide ? null : b.maxWidth, child: menu))),
                    Expanded(flex: 6, child: detail)
                  ]);
            })),
        [
          if (groups != null)
            ui.action(t('新建共享额度组', 'New credit group', '新增共用額度組'), 'Plus',
                busy ? null : () => run(() => edit())),
          ui.action(
              t('更多', 'More', '更多'), 'Ellipsis', busy ? null : () => run(tools))
        ]);
  }
}
