import 'dart:async';

import 'package:just_audio/just_audio.dart';
import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../data/format.dart';
import '../data/models.dart';
import '../ui/deal_card.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import '../ui/words.dart';

class DealDetailScreen extends StatefulWidget {
  const DealDetailScreen({super.key, required this.business, required this.dealId});
  final Business business;
  final String dealId;

  @override
  State<DealDetailScreen> createState() => _DealDetailScreenState();
}

class _DealDetailScreenState extends State<DealDetailScreen> {
  DealDetail? _d;
  Object? _error;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _load();
  }

  Future<void> _load() async {
    if (_error != null) setState(() => _error = null);
    try {
      final d = await AppScope.read(context).api.deal(widget.business.id, widget.dealId);
      if (mounted) setState(() => _d = d);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _undo(String reason) async {
    await AppScope.read(context).api.undo(widget.business.id, widget.dealId, reason);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final d = _d;
    return Sheet(
      title: t.dealToConfirm,
      children: [
        if (_error != null) ...[
          Notice(errorText(t, _error!)),
          TextButton(onPressed: _load, child: Text(t.tryAgain)),
        ] else if (d == null)
          const Center(child: CircularProgressIndicator()),
        if (d != null) DealDetailBody(d, onUndo: _undo),
      ],
    );
  }
}

class DealDetailBody extends StatelessWidget {
  const DealDetailBody(this.d, {super.key, required this.onUndo, this.now});
  final DealDetail d;
  final Future<void> Function(String reason) onUndo;
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    String name(String party) {
      final n = party == 'seller' ? d.deal.sellerName : d.deal.buyerName;
      return n.isEmpty ? (party == 'seller' ? t.seller : t.buyer) : n;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        dealStateTag(context, d.deal.state),
        const Gap(8),
        DealCard(terms: d.deal.terms, now: now),
        if (d.confirmations.isNotEmpty) ...[
          const Gap(24),
          Text(t.confirmations, style: context.text.titleLarge),
          for (final c in d.confirmations) _ClipRow(c, name(c.party)),
        ],
        if (d.entries.isNotEmpty) ...[
          const Gap(24),
          Text(t.yourBook, style: context.text.titleLarge),
          const Gap(4),
          for (final e in d.entries) _EntryRow(e),
        ],
        if (d.canUndo) ...[const Gap(28), UndoBox(onUndo)],
      ],
    );
  }
}

class _EntryRow extends StatelessWidget {
  const _EntryRow(this.e);
  final JournalEntry e;

  @override
  Widget build(BuildContext context) {
    final isDebit = e.debit != 0;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Tint.line))),
      child: Row(
        children: [
          Expanded(child: Text(e.name, style: context.text.bodyLarge)),
          Text(isDebit ? context.t.debit : context.t.credit, style: context.text.labelMedium),
          const SizedBox(width: 12),
          Text(rupees(isDebit ? e.debit : e.credit), style: context.text.titleMedium),
        ],
      ),
    );
  }
}

class _ClipRow extends StatefulWidget {
  const _ClipRow(this.c, this.name);
  final Confirmation c;
  final String name;

  @override
  State<_ClipRow> createState() => _ClipRowState();
}

class _ClipRowState extends State<_ClipRow> {
  // Made on first play, so opening the page loads nothing.
  AudioPlayer? _player;
  StreamSubscription<PlayerState>? _sub;
  bool _playing = false, _failed = false;

  Future<void> _toggle() async {
    if (_playing) {
      await _player?.stop();
      return;
    }
    final p = _player ??= AudioPlayer();
    _sub ??= p.playerStateStream.listen((s) {
      final on = s.playing && s.processingState != ProcessingState.completed;
      if (mounted && on != _playing) setState(() => _playing = on);
    });
    setState(() => _failed = false);
    try {
      await p.stop();
      await p.setUrl(widget.c.clipUrl!);
      await p.play();
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    _player?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final c = widget.c;
    final tapped = c.method.contains('tap');
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Tint.line))),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(widget.name, style: context.text.titleMedium),
                Tag(
                  '${tapped ? t.byTap : t.byVoice} (${languageName(c.language)})',
                  tapped ? Icons.touch_app : Icons.mic,
                  Tint.yes,
                ),
                if (_failed) Tag(t.offline, Icons.error_outline, Tint.no),
              ],
            ),
          ),
          if (c.clipUrl == null)
            Text(t.noClip, style: context.text.labelMedium)
          else
            OutlinedButton.icon(
              onPressed: _toggle,
              icon: Icon(_playing ? Icons.stop : Icons.play_arrow),
              label: Text(_playing ? t.stopClip : t.playClip),
            ),
        ],
      ),
    );
  }
}

/// Undo asks on the page itself, never in a pop-up.
class UndoBox extends StatefulWidget {
  const UndoBox(this.onUndo, {super.key});
  final Future<void> Function(String reason) onUndo;

  @override
  State<UndoBox> createState() => _UndoBoxState();
}

class _UndoBoxState extends State<UndoBox> {
  final _reason = TextEditingController();
  bool _asking = false;
  String? _error;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _go() async {
    try {
      await widget.onUndo(_reason.text.trim());
      if (mounted) setState(() => _asking = false);
    } catch (e) {
      if (mounted) setState(() => _error = errorText(context.t, e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    if (!_asking) {
      return OutlinedButton.icon(
        key: const Key('undo'),
        onPressed: () => setState(() => _asking = true),
        icon: const Icon(Icons.undo),
        label: Text(t.undo),
      );
    }
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        border: Border.all(color: Tint.no, width: 2),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(t.undoAsk, style: context.text.titleMedium),
          const Gap(12),
          TextField(
            controller: _reason,
            style: context.text.bodyLarge,
            decoration: InputDecoration(labelText: t.undoReason),
            onChanged: (_) => setState(() {}),
          ),
          if (_error != null) ...[const Gap(8), Notice(_error!)],
          const Gap(12),
          BusyButton(
            key: const Key('undo-yes'),
            label: t.undoYes,
            icon: Icons.undo,
            onPressed: _reason.text.trim().isEmpty ? null : _go,
          ),
          const Gap(8),
          OutlinedButton(onPressed: () => setState(() => _asking = false), child: Text(t.undoNo)),
        ],
      ),
    );
  }
}
