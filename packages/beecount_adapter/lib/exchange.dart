part of 'beecount_adapter.dart';

class Exchange extends StatefulWidget {
  final Group group;
  final Map<String, String> prices;
  const Exchange(this.group, this.prices, {super.key});
  @override
  State<Exchange> createState() => _ExchangeState();
}

class _ExchangeState extends State<Exchange> {
  late String from = widget.group.record,
      to = widget.group.links.keys.firstWhere((c) => c != from),
      feeCode = to;
  String sent = '', actual = '', manual = '', fee = '0';
  bool net = false;
  String t(String a, String b, String c) => tr(context, a, b, c);
  String result() {
    try {
      final a = price(widget.prices[from]), b = price(widget.prices[to]);
      final n = manual.isEmpty ? a : price(manual),
          d = manual.isEmpty ? b : power(18);
      final received = actual.isNotEmpty
          ? actual
          : decimal(
              rounded(minor(from, sent) * n! * power(scale(to)),
                  d! * power(scale(from))),
              scale(to));
      final q = Quote(from, to, sent, received, feeCode, fee, net);
      return '1 $from = ${q.rate} $to\n${q.delta.entries.map((e) => '${e.key} ${decimal(e.value, scale(e.key))}').join('  ')}';
    } catch (_) {
      return t(
          '请检查金额、币种和汇率', 'Check amounts, currencies and rates', '請檢查金額、幣別與匯率');
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget select(String code, ValueChanged<String> set) =>
        DropdownButton<String>(
            value: code,
            items: [
              for (final c in widget.group.links.keys)
                DropdownMenuItem(value: c, child: Text(c))
            ],
            onChanged: (v) => setState(() {
                  set(v!);
                  net = false;
                }));
    Widget field(String name, ValueChanged<String> set, {String value = ''}) =>
        TextFormField(
            initialValue: value,
            decoration: InputDecoration(labelText: name),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (v) => setState(() => set(v)));
    final left = Column(mainAxisSize: MainAxisSize.min, children: [
      select(from, (v) => from = v),
      field(t('转出', 'Send', '轉出'), (v) => sent = v),
      field(t('手动汇率，留空自动', 'Rate, blank for market', '手動匯率，留空自動'),
          (v) => manual = v)
    ]);
    final right = Column(mainAxisSize: MainAxisSize.min, children: [
      select(to, (v) => to = v),
      field(t('实际到账优先', 'Actual receipt overrides rate', '實際到帳優先'), (v) {
        actual = v;
        if (v.isEmpty) net = false;
      }),
      select(feeCode, (v) => feeCode = v),
      field(t('手续费', 'Fee', '手續費'), (v) => fee = v, value: fee),
      CheckboxListTile(
          title: Text(t('到账已扣手续费', 'Receipt is net of fee', '到帳已扣手續費')),
          value: net,
          onChanged: actual.isEmpty || feeCode != to
              ? null
              : (v) => setState(() => net = v!))
    ]);
    return RouteGuard(
        child: Scaffold(
            appBar: AppBar(
                title:
                    Text(t('仅试算，不入账', 'Preview only · no posting', '僅試算，不入帳'))),
            body: SafeArea(
                child: ListView(padding: const EdgeInsets.all(16), children: [
              LayoutBuilder(
                  builder: (c, b) => Flex(
                          direction: features.value.layout &&
                                  const Breakpoints().resolve(c, b) !=
                                      WindowClass.compact
                              ? Axis.horizontal
                              : Axis.vertical,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (final pane in [left, right])
                              SizedBox(
                                  width: features.value.layout &&
                                          const Breakpoints().resolve(c, b) !=
                                              WindowClass.compact
                                      ? b.maxWidth / 2
                                      : b.maxWidth,
                                  child: pane)
                          ])),
              SelectableText(result())
            ]))));
  }
}
