import 'dart:math' as math;
import 'package:flutter/material.dart';

enum WindowClass { compact, medium, expanded }

class Breakpoints {
  final double medium, expanded, ratio, minHeight;
  const Breakpoints(
      {this.minHeight = 360,
      this.medium = 600,
      this.expanded = 840,
      this.ratio = .45})
      : assert(
            medium > 0 && expanded >= medium && ratio >= .35 && ratio <= .65);
  WindowClass resolve(BuildContext context, BoxConstraints bounds) {
    final media = MediaQuery.of(context);
    final width =
        math.min(bounds.maxWidth, media.size.width - media.padding.horizontal);
    final height = math.min(bounds.maxHeight,
        media.size.height - media.viewInsets.bottom - media.padding.vertical);
    final scale = math.max(1.0, media.textScaler.scale(16) / 16);
    if (!bounds.hasBoundedWidth ||
        height < minHeight ||
        width < medium * scale ||
        width * math.min(ratio, 1 - ratio) < 270 * scale)
      return WindowClass.compact;
    return width >= expanded * scale
        ? WindowClass.expanded
        : WindowClass.medium;
  }
}

class AdaptivePair extends StatelessWidget {
  const AdaptivePair(
      {super.key,
      required this.enabled,
      required this.primary,
      required this.secondary,
      this.points = const Breakpoints()});
  final bool enabled;
  final Widget primary, secondary;
  final Breakpoints points;
  @override
  Widget build(BuildContext context) =>
      LayoutBuilder(builder: (context, bounds) {
        final wide =
            enabled && points.resolve(context, bounds) != WindowClass.compact;
        final flex = (100 * points.ratio).round();
        return Flex(
            direction: wide ? Axis.horizontal : Axis.vertical,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(flex: flex, child: primary),
              Expanded(flex: 100 - flex, child: secondary)
            ]);
      });
}

class DetailScope extends InheritedWidget {
  const DetailScope(
      {super.key, required super.child, required this.show, this.selected});
  final Object? selected;
  static Object? selection(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<DetailScope>()?.selected;
  final void Function(Object, Widget)? show;
  static void Function(Object, Widget)? of(BuildContext c) =>
      c.dependOnInheritedWidgetOfExactType<DetailScope>()?.show;
  @override
  bool updateShouldNotify(DetailScope oldWidget) =>
      oldWidget.show != show || selected != oldWidget.selected;
}

class MasterDetail extends StatefulWidget {
  final Widget child, empty;
  final bool enabled;
  final Set<Object>? validSelections;
  final Object? initialSelection;
  const MasterDetail(
      {super.key,
      required this.child,
      required this.enabled,
      this.validSelections,
      this.initialSelection,
      required this.empty});
  @override
  State<MasterDetail> createState() => _MasterDetailState();
}

class _MasterDetailState extends State<MasterDetail> {
  Widget? detail;
  Object? selected;
  @override
  void didUpdateWidget(MasterDetail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (selected != null &&
        widget.validSelections?.contains(selected) == false) {
      detail = null;
      selected = null;
    }
  }

  void show(Object id, Widget page) => setState(() {
        selected = id;
        detail = KeyedSubtree(key: ValueKey(id), child: page);
      });
  void close() => setState(() {
        selected = null;
        detail = null;
      });
  @override
  Widget build(BuildContext context) =>
      LayoutBuilder(builder: (context, bounds) {
        final wide = widget.enabled &&
            const Breakpoints(medium: 720).resolve(context, bounds) !=
                WindowClass.compact;
        final split =
            widget.validSelections != null && bounds.maxWidth >= 830 ? 39 : 45;
        final onlyDetail = !wide && detail != null;
        return PopScope(
            canPop: detail == null,
            onPopInvokedWithResult: (didPop, result) {
              if (!didPop && detail != null) close();
            },
            child: Row(children: [
              Expanded(
                  flex: onlyDetail ? 0 : split,
                  child: Offstage(
                      offstage: onlyDetail,
                      child: SizedBox(
                          width: onlyDetail ? bounds.maxWidth : null,
                          child: DetailScope(
                              selected: wide
                                  ? (selected ?? widget.initialSelection)
                                  : null,
                              show: wide ? show : null,
                              child: widget.child)))),
              Expanded(
                  flex: wide
                      ? 100 - split
                      : onlyDetail
                          ? 1
                          : 0,
                  child: Offstage(
                      offstage: !wide && !onlyDetail,
                      child: detail == null
                          ? (wide ? widget.empty : const SizedBox.shrink())
                          : DetailBack(onClose: close, child: detail!)))
            ]));
      });
}

class DetailBack extends InheritedWidget {
  final VoidCallback onClose;
  const DetailBack({super.key, required this.onClose, required super.child});
  static VoidCallback? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<DetailBack>()?.onClose;
  @override
  bool updateShouldNotify(DetailBack oldWidget) => onClose != oldWidget.onClose;
}
