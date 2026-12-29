import 'package:plugin_shared_credit/plugin_shared_credit.dart';
export 'package:plugin_shared_credit/plugin_shared_credit.dart';
export 'privacy.dart';
import 'package:plugin_adaptive_layout/window_guard.dart';
export 'package:plugin_adaptive_layout/window_guard.dart';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import 'package:plugin_core/plugin_core.dart';
import 'package:plugin_multi_currency/plugin_multi_currency.dart';
import 'package:plugin_adaptive_layout/plugin_adaptive_layout.dart';
export 'package:plugin_adaptive_layout/plugin_adaptive_layout.dart';
export 'package:plugin_core/plugin_core.dart';
part 'groups.dart';
part 'shared_credit.dart';
part 'wallet_picker.dart';
part 'bank_setup.dart';
part 'asset_hub.dart';
part 'exchange.dart';
part 'card_payment.dart';

BigInt nativeMinor(String code, double amount) {
  if (!amount.isFinite ||
      amount.abs() > 9007199254740991 / power(scale(code)).toInt())
    throw const FormatException('range');
  final parts = amount.toString().split('e');
  final d = parts.first.split('.');
  final n = BigInt.parse(d.join());
  final exponent = scale(code) +
      (parts.length > 1 ? int.parse(parts.last) : 0) -
      (d.length > 1 ? d.last.length : 0);
  return exponent >= 0 ? n * power(exponent) : rounded(n, power(-exponent));
}

BigInt? balanceOf(String code, double? balance) {
  if (balance == null) return null;
  try {
    return nativeMinor(code, balance);
  } on FormatException {
    return null;
  }
}

String tr(BuildContext c, String zh, String en, String tw) {
  final l = Localizations.localeOf(c);
  return l.languageCode != 'zh'
      ? en
      : l.scriptCode == 'Hant' || l.countryCode == 'TW'
          ? tw
          : zh;
}

final features = ValueNotifier(const Flags());
Future<void>? _initial;
Future<void> initializePlus() =>
    _initial ??= SharedPreferences.getInstance().then((p) {
      features.value = Flags.decode(p.getInt('plus.flags') ?? 0);
    }).catchError((Object e) {
      _initial = null;
    });

class PlusSettings extends StatefulWidget {
  const PlusSettings({super.key});
  @override
  State<PlusSettings> createState() => _PlusSettingsState();
}

class _PlusSettingsState extends State<PlusSettings> {
  bool busy = false;
  Future<void> update(Flags next) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final p = await SharedPreferences.getInstance();
      if (!await p.setInt('plus.flags', next.bits)) throw StateError('flags');
      features.value = next;
    } catch (_) {
      if (mounted) failure(context);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final f = features.value;
    return RouteGuard(
        child: Scaffold(
            appBar: AppBar(title: const Text('BeeCount Plus')),
            body: ListView(children: [
              SwitchListTile(
                  title: Text(
                      tr(context, '多币种账户', 'Multi-currency accounts', '多幣別帳戶')),
                  value: f.currency,
                  onChanged: busy
                      ? null
                      : (v) => update(Flags(
                          currency: v,
                          layout: f.layout,
                          sharedCredit: f.sharedCredit))),
              SwitchListTile(
                  title: Text(tr(context, '自适应布局', 'Adaptive layout', '自適應佈局')),
                  value: f.layout,
                  onChanged: busy
                      ? null
                      : (v) => update(Flags(
                          currency: f.currency,
                          layout: v,
                          sharedCredit: f.sharedCredit))),
              SwitchListTile(
                  title: Text(tr(
                      context, '信用卡共享额度', 'Shared credit limits', '信用卡共用額度')),
                  value: f.sharedCredit,
                  onChanged: busy
                      ? null
                      : (v) => update(Flags(
                          currency: f.currency,
                          layout: f.layout,
                          sharedCredit: v)))
            ])));
  }
}

void failure(BuildContext c) => ScaffoldMessenger.of(c).showSnackBar(SnackBar(
    content: Text(tr(c, '操作失败，请核对文件、币种及账户关联',
        'Check the file, currency and account links', '操作失敗，請核對檔案、幣別及帳戶關聯'))));

class PlusLayout extends StatelessWidget {
  final Widget child;
  final Widget Function(BuildContext, Widget) wide;
  final bool editor;
  const PlusLayout(
      {super.key,
      required this.child,
      required this.wide,
      this.editor = false});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
      valueListenable: features,
      child: child,
      builder: (c, f, w) => !f.layout
          ? w!
          : LayoutBuilder(
              builder: (context, b) => editor &&
                      b.maxHeight < 400 &&
                      b.maxWidth >= 720 &&
                      MediaQuery.textScalerOf(context).scale(16) <= 18
                  ? wide(context, w!)
                  : const Breakpoints(medium: 720).resolve(context, b) ==
                          WindowClass.compact
                      ? w!
                      : wide(context, w!)));
}

class PlusMaster extends StatelessWidget {
  final Widget child;
  final String hint;
  final Widget? placeholder;
  final bool single;
  final Set<Object>? validSelections;
  final Object? initialSelection;
  const PlusMaster(
      {super.key,
      required this.child,
      required this.hint,
      this.single = false,
      this.validSelections,
      this.initialSelection,
      this.placeholder});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
      valueListenable: features,
      child: child,
      builder: (c, f, w) => !f.layout
          ? w!
          : single
              ? LayoutBuilder(
                  builder: (context, bounds) => Center(
                      child: ConstrainedBox(
                          constraints: BoxConstraints(
                              maxWidth: bounds.maxWidth >= 720
                                  ? 510
                                  : bounds.maxWidth),
                          child: w)))
              : MasterDetail(
                  validSelections: validSelections,
                  initialSelection: initialSelection,
                  enabled: true,
                  empty: placeholder ?? Center(child: Text(hint)),
                  child: w!));
}

class GroupStore {
  final File file;
  GroupStore(this.file);
  static Future<GroupStore> open() async => GroupStore(File(
      '${(await getApplicationSupportDirectory()).path}/beecount-plus-v1.json'));
  Future<List<Group>> read() async =>
      await file.exists() ? unpack(await file.readAsString()) : [];
  static final _active = <String>{};
  Future<T> _exclusive<T>(Future<T> Function() action) async {
    final path = file.absolute.path;
    if (!_active.add(path)) throw StateError('busy');
    try {
      final lock = await File('$path.lock').open(mode: FileMode.append);
      try {
        await lock.lock();
        return await action();
      } finally {
        await lock.close();
      }
    } finally {
      _active.remove(path);
    }
  }

  Future<List<Group>> recover(List<AccountRef> accounts) =>
      _exclusive(() async {
        final old = File('${file.path}.previous');
        final raw = await old.readAsString();
        final groups = unpack(raw);
        for (final g in groups) {
          for (final e in g.links.entries) {
            resolve(accounts, e.value, e.key);
          }
        }
        if (await file.exists()) {
          final bytes = await file.readAsBytes();
          var valid = false;
          try {
            unpack(utf8.decode(bytes));
            valid = true;
          } catch (_) {
            valid = false;
          }
          if (valid) throw StateError('already recovered');
          await file.copy('${file.path}.${const Uuid().v4()}.corrupt');
        }
        final temp = File('${file.path}.${const Uuid().v4()}');
        await temp.writeAsString(raw, flush: true);
        unpack(await temp.readAsString());
        await temp.rename(file.path);
        return read();
      });
  Future<void> write(List<Group> old, List<Group> next) => _exclusive(() async {
        if (await pending.exists()) throw StateError('pending operation');
        await _replace(old, next);
      });
  Future<void> _replace(List<Group> old, List<Group> next) async {
    final raw = pack(next);
    unpack(raw);

    if (pack(await read()) != pack(old)) throw StateError('stale');
    final temp = File('${file.path}.${const Uuid().v4()}');
    await temp.writeAsString(raw, flush: true);
    unpack(await temp.readAsString());
    if (await file.exists()) await file.copy('${file.path}.previous');
    await temp.rename(file.path);
    if (pack(await read()) != raw) throw StateError('verify');
    assetRevision.value++;
  }
}

AccountRef resolve(Iterable<AccountRef> accounts, String id, String code) {
  final a = accounts.singleWhere((a) => a.id == id);
  if (id.isEmpty || a.code != code) throw StateError('identity');
  return a;
}

class RecordingPanes extends StatelessWidget {
  final Widget category, amount, details, actions;
  final Widget Function(double height, double gap) keypad;
  final Widget? authors;
  final bool fit, keyboard;
  const RecordingPanes(
      {super.key,
      required this.category,
      required this.fit,
      required this.authors,
      required this.amount,
      required this.details,
      required this.keypad,
      required this.keyboard,
      required this.actions});
  @override
  Widget build(BuildContext context) => SafeArea(
      child: AdaptivePair(
          enabled: true,
          points: const Breakpoints(minHeight: 0, ratio: .49),
          primary: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(children: [
                Expanded(
                    child: fit
                        ? category
                        : SingleChildScrollView(child: category)),
                if (authors != null) authors!
              ])),
          secondary: LayoutBuilder(builder: (context, box) {
            final gap = (box.maxHeight / 55).clamp(6.0, 10.0);
            final compact = MediaQuery.sizeOf(context).height < 720;
            final header = compact ? 90.0 : 214.0;
            final height = ((box.maxHeight - 32 - 44 - header - 7 * gap) / 4)
                .clamp(44.0, 86.0);
            return ListView(
                padding: const EdgeInsets.fromLTRB(4, 16, 16, 16),
                children: [
                  amount,
                  SizedBox(height: gap),
                  details,
                  SizedBox(height: gap * 1.5),
                  if (!keyboard) ...[
                    keypad(height, gap),
                    SizedBox(height: gap * 1.5)
                  ],
                  actions
                ]);
          })));
}

class SettingsPane extends StatelessWidget {
  final Widget page;
  const SettingsPane(this.page, {super.key});
  @override
  Widget build(BuildContext context) {
    final close = DetailBack.of(context);
    return Navigator(
        onGenerateInitialRoutes: (nav, _) => [
              MaterialPageRoute<void>(builder: (_) => const SizedBox.shrink()),
              MaterialPageRoute<void>(builder: (_) => page)
                ..popped.then((_) {
                  if (context.mounted) close?.call();
                })
            ]);
  }
}

/// Keep the period summary, conversion note and report actions together.
/// Each chart uses its natural height, independent of the adjacent column.
class InsightColumns extends StatelessWidget {
  const InsightColumns(
      {super.key,
      required this.warning,
      required this.summary,
      required this.note,
      required this.charts,
      required this.empty,
      required this.reports});
  final Widget? warning, note;
  final Widget summary, reports;
  final List<Widget> charts;
  final bool empty;
  @override
  Widget build(BuildContext context) {
    Widget column(List<Widget> items) =>
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final (i, item) in items.indexed) ...[
            if (i > 0) const SizedBox(height: 12),
            item
          ]
        ]);
    return column([
      if (warning != null) warning!,
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
            child: column([
          summary,
          if (note != null) note!,
          if (!empty && charts.length > 1) charts.first,
          reports
        ])),
        const SizedBox(width: 16),
        Expanded(child: column(charts.length > 1 ? charts.sublist(1) : charts)),
      ])
    ]);
  }
}
