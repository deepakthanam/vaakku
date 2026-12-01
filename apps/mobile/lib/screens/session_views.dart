import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../data/session_controller.dart';
import '../data/session_socket.dart';
import '../ui/deal_card.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import '../ui/words.dart';

/// Everything a deal screen can do; null callbacks hide the control.
class DealActions {
  const DealActions({this.onTap, this.onChange, this.onEnd, this.onDone, this.onRetryMic, this.onSpeaker});
  final void Function(String party, bool yes)? onTap;
  final VoidCallback? onChange, onEnd, onDone, onRetryMic;
  final void Function(bool on)? onSpeaker;
}

/// The plain state a deal screen draws; built from a controller or by a test.
class DealViewState {
  const DealViewState({
    required this.doc,
    this.link = LinkStatus.ready,
    this.mic = MicState.on,
    this.agentSpeaking = false,
    this.tapOffers = const {},
    this.captions = const [],
    this.side = 'seller',
    this.speakerOn = true,
    this.now,
  });

  factory DealViewState.of(SessionController c) => DealViewState(
    doc: c.doc,
    link: c.socket.status.value,
    mic: c.mic,
    agentSpeaking: c.socket.agentSpeaking.value,
    tapOffers: {
      for (final p in ['seller', 'buyer'])
        if (c.tapOffered(p)) p,
    },
    captions: c.captions,
    side: c.side,
    speakerOn: c.speakerOn,
  );

  final SessionDoc? doc;
  final LinkStatus link;
  final MicState mic;
  final bool agentSpeaking;
  final Set<String> tapOffers;
  final List<Caption> captions;
  final String side;
  final bool speakerOn;
  final DateTime? now;
}

/// One phone between two people.
class CounterView extends StatelessWidget {
  const CounterView({super.key, required this.s, required this.a});
  final DealViewState s;
  final DealActions a;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final d = s.doc;
    if (d == null) return _Opening(s, a);
    return Sheet(
      bottom: _Bottom(d, a),
      children: [
        ..._trouble(context, s, a),
        _StateLine(d.state, s.agentSpeaking),
        const Gap(4),
        Text(
          t.bothLanguages(languageName(d.seller.language), languageName(d.buyer.language)),
          style: context.text.bodyLarge,
        ),
        if (_quiet(d.state) && !s.agentSpeaking)
          Text(t.silentUntil, style: context.text.bodyLarge!.copyWith(color: Tint.quiet)),
        // Above the card, so the buttons are never below the fold.
        for (final p in ['seller', 'buyer'])
          if (s.tapOffers.contains(p)) ...[const Gap(12), _TapConfirm(p, d.side(p).name, a.onTap)],
        const Gap(12),
        if (d.state != DealState.optIn)
          DealCard(
            terms: d.deal,
            confirmed: d.confirmed,
            seller: d.seller.name,
            buyer: d.buyer.name,
            now: s.now,
          )
        else
          _OptIn(d),
        if (d.state == DealState.confirming)
          for (final p in ['seller', 'buyer'])
            if (!d.didConfirm(p) && !s.tapOffers.contains(p)) ...[
              const Gap(8),
              Text(
                '${d.side(p).name}: ${t.sayYes(yesWords[d.side(p).language]!)}',
                style: context.text.titleLarge,
              ),
            ],
        ..._receipts(context, d, const ['seller', 'buyer']),
      ],
    );
  }
}

/// One side of a call, on its own phone (also the guest's screen).
class CallView extends StatelessWidget {
  const CallView({super.key, required this.s, required this.a, this.joinPanel});
  final DealViewState s;
  final DealActions a;

  /// Join code and link, shown to the caller until the other side is in.
  final Widget? joinPanel;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final d = s.doc;
    if (d == null) return _Opening(s, a);
    final me = s.side, other = me == 'seller' ? 'buyer' : 'seller';
    final showDeal = d.deal != null && d.state != DealState.optIn;
    final canAnswer = d.state == DealState.confirming && !d.didConfirm(me);
    return Sheet(
      bottom: _Bottom(
        d,
        a,
        // Nothing to change until there are terms.
        change: showDeal && !d.state.isOver && !d.didConfirm(me) ? a.onChange : null,
      ),
      children: [
        ..._trouble(context, s, a),
        _StateLine(d.state, s.agentSpeaking),
        if (d.state == DealState.optIn) ...[const Gap(12), ?joinPanel, _OptIn(d)],
        const Gap(8),
        for (final p in [me, other])
          Padding(
            padding: const EdgeInsets.only(bottom: 2),
            child: Text(
              p == me
                  ? t.youHear(languageName(d.side(p).language))
                  : t.hears(d.side(p).name, languageName(d.side(p).language)),
              style: context.text.bodyLarge!.copyWith(
                color: p == me ? Tint.black : Tint.quiet,
                fontWeight: p == me ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
        if (!d.state.isOver) ...[const Gap(8), _CaptionBox(s.captions)],
        if (canAnswer && !s.tapOffers.contains(me)) ...[
          const Gap(12),
          Container(
            key: const Key('say-yes'),
            color: Tint.board,
            padding: const EdgeInsets.all(16),
            child: Text(t.sayYes(yesWords[d.side(me).language]!), style: context.text.headlineMedium),
          ),
        ],
        if (s.tapOffers.contains(me)) ...[const Gap(12), _TapConfirm(me, t.you, a.onTap)],
        if (d.state == DealState.confirming) ...[
          const Gap(8),
          Tag(
            key: const Key('other-status'),
            '${d.side(other).name}: ${d.didConfirm(other) ? t.saidYes : t.waitingYes}',
            d.didConfirm(other) ? Icons.check_circle : Icons.radio_button_unchecked,
            d.didConfirm(other) ? Tint.yes : Tint.black,
          ),
        ],
        if (showDeal) ...[
          const Gap(12),
          DealCard(
            terms: d.deal,
            confirmed: d.confirmed,
            seller: me == 'seller' ? t.you : d.seller.name,
            buyer: me == 'buyer' ? t.you : d.buyer.name,
            now: s.now,
          ),
        ],
        ..._receipts(context, d, [me]),
        if (a.onSpeaker != null && !d.state.isOver) ...[
          const Gap(8),
          SwitchListTile(
            value: s.speakerOn,
            onChanged: a.onSpeaker,
            activeThumbColor: Tint.black,
            activeTrackColor: Tint.board,
            contentPadding: EdgeInsets.zero,
            secondary: const Icon(Icons.volume_up, size: 28),
            title: Text(t.speaker, style: context.text.bodyLarge),
          ),
        ],
      ],
    );
  }
}

bool _quiet(DealState s) => s == DealState.listening || s == DealState.proposed;

List<Widget> _trouble(BuildContext context, DealViewState s, DealActions a) {
  final t = context.t;
  final over = s.doc?.state.isOver ?? false;
  final link = over
      ? null
      : switch (s.link) {
          LinkStatus.retrying => Notice(t.reconnecting, icon: Icons.wifi_off, color: Tint.wait),
          LinkStatus.connecting => Notice(t.connecting, icon: Icons.wifi_find, color: Tint.wait),
          LinkStatus.refused => Notice(t.refused),
          LinkStatus.ready || LinkStatus.closed => null,
        };
  final micText = switch (s.mic) {
    MicState.denied => t.micDenied,
    MicState.failed => t.micFailed,
    _ => null,
  };
  return [
    if (link != null) ...[link, const Gap(8)],
    if (micText != null && !over) ...[
      Notice(
        micText,
        icon: Icons.mic_off,
        action: a.onRetryMic == null
            ? null
            : TextButton(onPressed: a.onRetryMic, child: Text(t.tryAgain)),
      ),
      const Gap(8),
    ],
  ];
}

List<Widget> _receipts(BuildContext context, SessionDoc d, List<String> parties) => [
  if (d.state == DealState.committed || d.state == DealState.reversed)
    for (final p in parties)
      if (d.receipts[p] != null) ...[
        const Gap(16),
        Text(
          parties.length > 1 ? '${context.t.receipt}: ${d.side(p).name}' : context.t.receipt,
          style: context.text.labelMedium,
        ),
        const Gap(4),
        Text(d.receipts[p]!, key: Key('receipt-$p'), style: context.text.titleLarge),
      ],
];

class _Opening extends StatelessWidget {
  const _Opening(this.s, this.a);
  final DealViewState s;
  final DealActions a;

  @override
  Widget build(BuildContext context) => Sheet(
    bottom: a.onDone == null ? null : OutlinedButton(onPressed: a.onDone, child: Text(context.t.end)),
    children: [
      const Gap(40),
      ..._trouble(context, s, a),
      if (s.link != LinkStatus.refused) const Center(child: CircularProgressIndicator()),
    ],
  );
}

class _StateLine extends StatelessWidget {
  const _StateLine(this.state, this.speaking);
  final DealState state;
  final bool speaking;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final (IconData icon, Color color) = speaking
        ? (Icons.record_voice_over, Tint.wait)
        : switch (state) {
            DealState.optIn => (Icons.front_hand_outlined, Tint.wait),
            DealState.listening => (Icons.hearing, Tint.black),
            DealState.proposed => (Icons.fact_check_outlined, Tint.black),
            DealState.needsApproval => (Icons.hourglass_top, Tint.wait),
            DealState.checked || DealState.approved => (Icons.check, Tint.yes),
            DealState.readBack => (Icons.record_voice_over, Tint.wait),
            DealState.confirming => (Icons.mic, Tint.black),
            DealState.committed => (Icons.check_circle, Tint.yes),
            DealState.reversed => (Icons.undo, Tint.no),
            DealState.rejected => (Icons.cancel, Tint.no),
            DealState.abandoned => (Icons.stop_circle_outlined, Tint.quiet),
          };
    return Semantics(
      liveRegion: true,
      child: Row(
        children: [
          Icon(icon, size: 38, color: color),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              speaking && !state.isOver ? t.agentTalking : stateText(t, state),
              key: const Key('state'),
              style: context.text.headlineMedium!.copyWith(color: color),
            ),
          ),
        ],
      ),
    );
  }
}

/// Who has agreed to be heard; the agent only counts a spoken yes.
class _OptIn extends StatelessWidget {
  const _OptIn(this.d);
  final SessionDoc d;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (final p in ['seller', 'buyer'])
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Tag(
            '${d.side(p).name.isEmpty ? (p == 'seller' ? context.t.seller : context.t.buyer) : d.side(p).name}: '
            '${(d.optIn[p] ?? false) ? context.t.saidYes : context.t.sayYes(yesWords[d.side(p).language]!)}',
            (d.optIn[p] ?? false) ? Icons.check_circle : Icons.radio_button_unchecked,
            (d.optIn[p] ?? false) ? Tint.yes : Tint.black,
          ),
        ),
    ],
  );
}

class _TapConfirm extends StatelessWidget {
  const _TapConfirm(this.party, this.name, this.onTap);
  final String party, name;
  final void Function(String, bool)? onTap;

  @override
  Widget build(BuildContext context) => Column(
    key: Key('tap-$party'),
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(context.t.tapInstead(name), style: context.text.titleMedium),
      const Gap(8),
      Row(
        children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () => onTap?.call(party, false),
              icon: const Icon(Icons.close, color: Tint.no),
              label: Text(context.t.no),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 2,
            child: FilledButton.icon(
              onPressed: () => onTap?.call(party, true),
              icon: const Icon(Icons.check),
              label: Text(context.t.yes),
            ),
          ),
        ],
      ),
    ],
  );
}

class _CaptionBox extends StatelessWidget {
  const _CaptionBox(this.captions);

  /// Newest first.
  final List<Caption> captions;

  @override
  Widget build(BuildContext context) {
    final lines = captions.where((c) => c.text.isNotEmpty).take(2).toList().reversed.toList();
    return Container(
      constraints: const BoxConstraints(minHeight: 96),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: Tint.soft, borderRadius: BorderRadius.circular(8)),
      alignment: Alignment.centerLeft,
      child: lines.isEmpty
          ? Text(context.t.captionEmpty, style: context.text.bodyMedium!.copyWith(color: Tint.quiet))
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final (i, c) in lines.indexed)
                  Text(
                    c.text,
                    style: i == lines.length - 1
                        ? context.text.titleLarge
                        : context.text.bodyMedium!.copyWith(color: Tint.quiet),
                  ),
              ],
            ),
    );
  }
}

class _Bottom extends StatefulWidget {
  const _Bottom(this.d, this.a, {this.change});
  final SessionDoc d;
  final DealActions a;
  final VoidCallback? change;

  @override
  State<_Bottom> createState() => _BottomState();
}

class _BottomState extends State<_Bottom> {
  bool _asking = false;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    if (widget.d.state.isOver) {
      return SizedBox(
        width: double.infinity,
        child: FilledButton(onPressed: widget.a.onDone, child: Text(t.done)),
      );
    }
    if (_asking) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(t.endAsk, style: context.text.titleMedium),
          const Gap(8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  key: const Key('end-yes'),
                  onPressed: widget.a.onEnd,
                  child: Text(t.end),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  onPressed: () => setState(() => _asking = false),
                  child: Text(t.keepGoing),
                ),
              ),
            ],
          ),
        ],
      );
    }
    return Row(
      children: [
        Expanded(
          child: OutlinedButton(
            key: const Key('end'),
            onPressed: () => setState(() => _asking = true),
            child: Text(t.end),
          ),
        ),
        if (widget.change != null) ...[
          const SizedBox(width: 12),
          Expanded(
            flex: 2,
            child: OutlinedButton.icon(
              key: const Key('change'),
              onPressed: widget.change,
              icon: const Icon(Icons.edit),
              label: Text(t.changeSomething),
            ),
          ),
        ],
      ],
    );
  }
}
