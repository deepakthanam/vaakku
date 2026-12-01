import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import 'theme.dart';
import 'words.dart';

/// Scrolls when short, stays narrow when wide.
class Sheet extends StatelessWidget {
  const Sheet({super.key, required this.children, this.bottom, this.title, this.actions});
  final List<Widget> children;
  final Widget? bottom;
  final String? title;
  final List<Widget>? actions;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: title == null && actions == null ? null : AppBar(title: Text(title ?? ''), actions: actions),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Column(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
                ),
              ),
              if (bottom != null)
                Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 12), child: bottom),
            ],
          ),
        ),
      ),
    ),
  );
}

class Gap extends StatelessWidget {
  const Gap(this.h, {super.key});
  final double h;
  @override
  Widget build(BuildContext context) => SizedBox(height: h);
}

/// A state said three ways: colour, icon and words.
class Tag extends StatelessWidget {
  const Tag(this.text, this.icon, this.color, {super.key});
  final String text;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, color: color, size: 22),
      const SizedBox(width: 6),
      Flexible(
        child: Text(text, style: context.text.labelMedium!.copyWith(color: color, fontWeight: FontWeight.w700)),
      ),
    ],
  );
}

class Notice extends StatelessWidget {
  const Notice(this.text, {super.key, this.icon = Icons.error_outline, this.color = Tint.no, this.action});
  final String text;
  final IconData icon;
  final Color color;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        border: Border.all(color: color, width: 2),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 28),
          const SizedBox(width: 12),
          Expanded(child: Text(text, style: context.text.bodyMedium)),
          ?action,
        ],
      ),
    ),
  );
}

class LanguagePicker extends StatelessWidget {
  const LanguagePicker({super.key, required this.value, required this.onPick});
  final String value;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final w = (c.maxWidth - 8) / 2;
      return Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final e in languageNames.entries)
            SizedBox(
              width: w,
              child: Semantics(
                selected: e.key == value,
                child: OutlinedButton(
                  onPressed: () => onPick(e.key),
                  style: OutlinedButton.styleFrom(
                    backgroundColor: e.key == value ? Tint.board : Tint.paper,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (e.key == value) ...[const Icon(Icons.check, size: 22), const SizedBox(width: 6)],
                      Flexible(
                        child: FittedBox(fit: BoxFit.scaleDown, child: Text(e.value)),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );
}

/// A button that shows it is working and cannot be pressed twice.
class BusyButton extends StatefulWidget {
  const BusyButton({super.key, required this.label, required this.onPressed, this.icon, this.outlined = false});
  final String label;
  final Future<void> Function()? onPressed;
  final IconData? icon;
  final bool outlined;

  @override
  State<BusyButton> createState() => _BusyButtonState();
}

class _BusyButtonState extends State<BusyButton> {
  bool _busy = false;

  Future<void> _go() async {
    setState(() => _busy = true);
    try {
      await widget.onPressed!();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final child = Row(
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (_busy)
          const SizedBox.square(dimension: 22, child: CircularProgressIndicator(strokeWidth: 3))
        else if (widget.icon != null)
          Icon(widget.icon, size: 26),
        if (_busy || widget.icon != null) const SizedBox(width: 10),
        Flexible(child: Text(widget.label, textAlign: TextAlign.center)),
      ],
    );
    final cb = _busy || widget.onPressed == null ? null : _go;
    return widget.outlined
        ? OutlinedButton(onPressed: cb, child: child)
        : FilledButton(onPressed: cb, child: child);
  }
}

Tag dealStateTag(BuildContext context, DealState s) {
  final (IconData icon, Color color) = switch (s) {
    DealState.committed => (Icons.check_circle, Tint.yes),
    DealState.approved => (Icons.check, Tint.yes),
    DealState.reversed => (Icons.undo, Tint.no),
    DealState.rejected => (Icons.cancel, Tint.no),
    DealState.abandoned => (Icons.stop_circle_outlined, Tint.quiet),
    DealState.needsApproval => (Icons.hourglass_top, Tint.wait),
    _ => (Icons.schedule, Tint.wait),
  };
  return Tag(stateText(context.t, s), icon, color);
}
