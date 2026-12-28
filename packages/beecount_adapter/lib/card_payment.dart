part of 'beecount_adapter.dart';

bool eligibleCard(
        {required String type,
        required String currency,
        required String original,
        required String base,
        required bool personal,
        required String? identity}) =>
    features.value.currency &&
    personal &&
    original != base &&
    digits.containsKey(original) &&
    digits.containsKey(base) &&
    currency == base &&
    (type == 'credit_card' || type == 'bank_card') &&
    (identity?.trim().isNotEmpty ?? false);

class CardCharge {
  final String original, base, identity, name;
  final int id;
  const CardCharge(this.original, this.base, this.identity, this.name, this.id);
  String label(BuildContext c) =>
      '$name · $base ${tr(c, "结算", "settlement", "結算")}';
  String preview(
      BuildContext c, double total, String? rate, bool hidden, bool income) {
    if (hidden) return '$base ••••';
    String amount;
    try {
      amount = estimate(total, rate);
    } on FormatException {
      amount = '';
    }
    if (amount.isEmpty) return '$base · ${tr(c, "待确认", "Confirm", "待確認")}';
    final label = income
        ? tr(c, '预计入账', 'Credit', '預計入帳')
        : tr(c, '预计扣款', 'Charge', '預計扣款');
    return '$label ≈ $base $amount';
  }

  String estimate(double total, String? rate) {
    final n = nativeMinor(original, total);
    final p = price(rate);
    if (p == null || n <= BigInt.zero) return '';
    final billed =
        rounded(n * p * power(scale(base)), power(18 + scale(original)));
    return billed > BigInt.zero ? decimal(billed, scale(base)) : '';
  }

  ({double amount, String memo}) settle(double total, String actual) {
    final n = nativeMinor(original, total), b = minor(base, actual.trim());
    if (n <= BigInt.zero ||
        b <= BigInt.zero ||
        double.parse(decimal(n, scale(original))) != total)
      throw const FormatException('precision');
    final amount = double.parse(decimal(b, scale(base)));
    if (nativeMinor(base, amount) != b) throw const FormatException('range');
    final ratio = decimal(
        rounded(b * power(12 + scale(original)), n * power(scale(base))), 12);
    return (
      amount: amount,
      memo:
          '[$original ${decimal(n, scale(original))} → $base ${decimal(b, scale(base))} · 1 $original = $ratio $base]'
    );
  }

  Future<({double amount, String memo})?> confirm(
      BuildContext context, double total, String? rate, bool income) async {
    final suggested = estimate(total, rate);
    var value = suggested;
    var submitted = false;
    String? error;
    final originalText =
        '$original ${decimal(nativeMinor(original, total), scale(original))}';
    return showDialog<({double amount, String memo})>(
        context: context,
        builder: (c) => StatefulBuilder(builder: (c, change) {
              String text(String zh, String en, String tw) => tr(c, zh, en, tw);
              return AlertDialog(
                  scrollable: true,
                  title: Text(
                      text('确认银行卡结算', 'Confirm card settlement', '確認銀行卡結算')),
                  content: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(name),
                        const SizedBox(height: 8),
                        Text(originalText,
                            style: Theme.of(c).textTheme.titleLarge),
                        const SizedBox(height: 8),
                        Text(suggested.isEmpty
                            ? text(
                                '没有有效报价，请填写银行实际金额。',
                                'No quote. Enter the bank amount.',
                                '沒有有效報價，請填寫銀行實際金額。')
                            : text(
                                '估算 $base $suggested，请按银行账单核对或修改。',
                                'Estimate $base $suggested. Check against your bank.',
                                '估算 $base $suggested，請按銀行帳單核對或修改。')),
                        const SizedBox(height: 12),
                        TextFormField(
                            key: const Key('card-actual'),
                            initialValue: suggested,
                            keyboardType: const TextInputType.numberWithOptions(
                                decimal: true),
                            decoration: InputDecoration(
                                labelText:
                                    '$base ${income ? text("实际入账", "credited", "實際入帳") : text("实际扣款", "charged", "實際扣款")}',
                                errorText: error),
                            onChanged: (v) => value = v),
                        const SizedBox(height: 12),
                        Text(text(
                            '只记一笔 $base，原币金额和成交汇率将写入备注。',
                            'One $base entry. The original amount and rate go in the note.',
                            '只記一筆 $base，原幣金額和成交匯率將寫入備註。'))
                      ]),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(c),
                        child: Text(
                            MaterialLocalizations.of(c).cancelButtonLabel)),
                    FilledButton(
                        key: const Key('card-confirm'),
                        onPressed: () {
                          if (submitted) return;
                          try {
                            final result = settle(total, value);
                            submitted = true;
                            Navigator.pop(c, result);
                          } on FormatException {
                            change(() => error = text('请核对金额和小数位数',
                                'Check amount and precision', '請核對金額和小數位數'));
                          }
                        },
                        child: Text(text('确认入账', 'Confirm', '確認入帳')))
                  ]);
            }));
  }
}
