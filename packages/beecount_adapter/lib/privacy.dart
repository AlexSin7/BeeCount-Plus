import 'package:flutter/material.dart';

// Only format for display. Never put the masked value into an editor or database.
final _settlement = RegExp(
    r'\[[A-Z]{3}\s+[0-9.]+\s*→\s*[A-Z]{3}\s+[0-9.]+\s*·\s*1\s+[A-Z]{3}\s*=\s*[0-9.]+\s+[A-Z]{3}\]');
String displayNote(String value, bool hidden) =>
    hidden ? value.replaceAll(_settlement, '[••••]') : value;

// Reusing a history suggestion must not attach the old card charge to a new bill.
String reusableNote(String value) => value.contains(_settlement)
    ? value.replaceAll(_settlement, '').trimRight()
    : value;

/// Serialize the official background-time write with the resume decision.
/// Discard replies from previous lifecycles, never unlock on failure.
class ResumeGate {
  int _generation = 0;
  Future<bool>? _saved;
  void obscure() => _generation++;
  void pause(Future<void> Function() record) {
    obscure();
    _saved =
        Future.sync(record).then((_) => true, onError: (Object _) => false);
  }

  Future<void> resume(
      Future<bool> Function() check, void Function(bool) finish) async {
    final token = ++_generation;
    final saved = _saved;
    bool lock = true;
    try {
      if (saved == null || await saved) lock = await check();
    } catch (_) {
      lock = true;
    }
    if (token == _generation) {
      _saved = null;
      finish(lock);
    }
  }
}

/// Keep the underlying navigator, including unsubmitted dialogs, mounted.
class PrivacyLayer extends StatelessWidget {
  final Widget child, lockScreen;
  final bool locked, obscured;
  const PrivacyLayer(
      {super.key,
      required this.child,
      required this.lockScreen,
      required this.locked,
      required this.obscured});
  @override
  Widget build(BuildContext context) {
    final blocked = locked || obscured;
    return Stack(fit: StackFit.expand, children: [
      ExcludeFocus(
          excluding: blocked,
          child: Offstage(
              offstage: blocked,
              child: TickerMode(enabled: !blocked, child: child))),
      if (locked)
        ColoredBox(
            color: Theme.of(context).scaffoldBackgroundColor,
            child: HeroControllerScope.none(
                child: Navigator(
                    onGenerateRoute: (_) => MaterialPageRoute<void>(
                        builder: (_) =>
                            PopScope(canPop: false, child: lockScreen))))),
      if (obscured)
        const Positioned.fill(
            child: AbsorbPointer(
                child: ColoredBox(
                    color: Color(0xff16191c),
                    child: Center(
                        child: Icon(Icons.lock_outline_rounded,
                            color: Colors.white, size: 56)))))
    ]);
  }
}
