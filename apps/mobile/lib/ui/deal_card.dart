import 'package:material_ui/material_ui.dart';

import '../data/format.dart';
import '../data/models.dart';
import 'theme.dart';
import 'words.dart';

/// The price board: terms on white, the total on yellow, and below it one half
/// per side that turns green when that side has said yes.
class DealCard extends StatelessWidget {
  const DealCard({super.key, required this.terms, this.confirmed, this.seller, this.buyer, this.now});

  final Terms? terms;

  /// Null hides the confirmation halves.
  final Map<String, bool>? confirmed;
  final String? seller, buyer;
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final d = terms ?? const Terms();
    final unit = unitName(t, d.unit);
    final qty = d.quantity == null || d.isMissing('quantity') ? null : quantityText(d.quantity!);
    final unitGone = d.isMissing('unit') || d.unit == null;
    final rate = d.ratePaise == null || d.isMissing('rate') ? null : rupees(d.ratePaise!);
    final total = d.totalPaise == null ? null : rupees(d.totalPaise!);
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        border: Border.all(color: Tint.black, width: 3),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Field(
                  'item',
                  t.item,
                  d.isMissing('item') ? null : d.item,
                  low: d.isLow('item'),
                  style: context.text.headlineMedium!,
                ),
                const SizedBox(height: 8),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: _Field(
                        'quantity',
                        t.quantity,
                        qty,
                        suffix: unitGone ? null : unit,
                        low: d.isLow('quantity') || d.isLow('unit'),
                        unitMissing: qty != null && unitGone,
                        style: context.text.displayMedium!,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _Field(
                        'rate',
                        t.rate,
                        rate,
                        suffix: unitGone ? null : t.perUnit(unit),
                        low: d.isLow('rate'),
                        style: context.text.displayMedium!,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Container(
            key: const Key('total'),
            color: Tint.board,
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
            child: _Field(
              'total',
              t.total,
              total,
              low: d.isLow('total'),
              style: context.text.displayLarge!,
              onBoard: true,
            ),
          ),
          Padding(padding: const EdgeInsets.fromLTRB(16, 10, 16, 12), child: _due(context, d)),
          if (confirmed != null)
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: YesHalf('seller', seller ?? t.seller, confirmed!['seller'] ?? false)),
                  Container(width: 3, color: Tint.black),
                  Expanded(child: YesHalf('buyer', buyer ?? t.buyer, confirmed!['buyer'] ?? false)),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _due(BuildContext context, Terms d) {
    final t = context.t;
    final day = d.isMissing('due') ? null : parseDay(d.dueDate);
    String? main, sub;
    if (day != null) {
      final today = now ?? DateTime.now();
      final n = daysUntil(day, today);
      final date = shortDate(day, context.lang, today);
      final wd = weekday(day, context.lang);
      main = switch (n) {
        0 => t.today,
        1 => t.tomorrow,
        _ => wd,
      };
      sub = switch (n) {
        0 || 1 => '$wd, $date',
        > 1 => '$date, ${t.inDays(n)}',
        _ => date,
      };
    }
    return _Field('due', t.due, main, suffix: sub, low: d.isLow('due'), style: context.text.headlineMedium!);
  }
}

class _Field extends StatelessWidget {
  const _Field(
    this.id,
    this.label,
    this.value, {
    required this.style,
    this.suffix,
    this.low = false,
    this.unitMissing = false,
    this.onBoard = false,
  });

  final String id, label;
  final String? value, suffix;
  final bool low, unitMissing, onBoard;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final blank = value == null;
    final unsure = low && !blank;
    return Semantics(
      container: true,
      label: '$label: ${blank ? t.notYet : '$value ${suffix ?? ''}${unsure ? ', ${t.notSure}' : ''}'}',
      child: ExcludeSemantics(
        child: Column(
          key: Key('field-$id'),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(label, style: context.text.labelMedium!.copyWith(color: onBoard ? Tint.black : Tint.quiet)),
                if (unsure)
                  Row(
                    key: Key('low-$id'),
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.help, size: 20, color: Tint.no),
                      const SizedBox(width: 4),
                      Text(t.notSure, style: context.text.labelMedium!.copyWith(color: Tint.no)),
                    ],
                  ),
              ],
            ),
            if (blank)
              _Blank(id, style.fontSize!)
            else
              Container(
                decoration: unsure
                    ? const BoxDecoration(border: Border(bottom: BorderSide(color: Tint.no, width: 3)))
                    : null,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(value!, style: style, maxLines: 1),
                ),
              ),
            if (!blank && suffix != null && suffix!.isNotEmpty) Text(suffix!, style: context.text.bodyLarge),
            if (unitMissing) const _Blank('unit', 20),
          ],
        ),
      ),
    );
  }
}

/// A dashed empty slot: not said yet.
class _Blank extends StatelessWidget {
  const _Blank(this.id, this.size);
  final String id;
  final double size;

  @override
  Widget build(BuildContext context) => Padding(
    key: Key('blank-$id'),
    padding: EdgeInsets.only(top: size * .6, bottom: size * .3),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < 4; i++) Container(width: 16, height: 4, margin: const EdgeInsets.only(right: 6), color: Tint.quiet),
      ],
    ),
  );
}

class YesHalf extends StatelessWidget {
  const YesHalf(this.party, this.name, this.yes, {super.key});
  final String party, name;
  final bool yes;

  @override
  Widget build(BuildContext context) {
    final fg = yes ? Colors.white : Tint.black;
    final t = context.t;
    return AnimatedContainer(
      key: Key('chip-$party'),
      duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 180),
      color: yes ? Tint.yes : Tint.soft,
      padding: const EdgeInsets.all(12),
      child: Column(
        children: [
          Icon(yes ? Icons.check_circle : Icons.radio_button_unchecked, color: fg, size: 34),
          const SizedBox(height: 4),
          Text(
            name.isEmpty ? (party == 'seller' ? t.seller : t.buyer) : name,
            textAlign: TextAlign.center,
            style: context.text.titleMedium!.copyWith(color: fg),
          ),
          Text(
            yes ? t.saidYes : t.waitingYes,
            textAlign: TextAlign.center,
            style: context.text.labelMedium!.copyWith(color: fg),
          ),
        ],
      ),
    );
  }
}
