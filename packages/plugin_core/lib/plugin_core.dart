class Flags {
  final bool currency, layout, sharedCredit;
  const Flags(
      {this.currency = false, this.layout = false, this.sharedCredit = false});
  factory Flags.decode(int bits) => bits < 0 || bits > 7
      ? const Flags()
      : Flags(
          currency: bits.isOdd,
          layout: (bits & 2) != 0,
          sharedCredit: (bits & 4) != 0);
  int get bits =>
      (currency ? 1 : 0) + (layout ? 2 : 0) + (sharedCredit ? 4 : 0);
}

typedef AccountRef = ({String id, String code, String label, BigInt? balance});
typedef Rate = ({String price, String? date});
