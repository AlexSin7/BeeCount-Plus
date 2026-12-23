class Flags {
  final bool currency, layout;
  const Flags({this.currency = false, this.layout = false});
  factory Flags.decode(int bits) => bits < 0 || bits > 3
      ? const Flags()
      : Flags(currency: bits.isOdd, layout: bits >= 2);
  int get bits => (currency ? 1 : 0) + (layout ? 2 : 0);
}

typedef AccountRef = ({String id, String code, String label, BigInt? balance});
typedef Rate = ({String price, String? date});
