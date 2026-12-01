import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../data/format.dart';
import '../data/models.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import '../ui/words.dart';

class OwnerScreen extends StatefulWidget {
  const OwnerScreen({super.key});

  @override
  State<OwnerScreen> createState() => _OwnerScreenState();
}

class _OwnerScreenState extends State<OwnerScreen> {
  String? _businessId, _sessionId;
  List<Approval>? _approvals;
  List<AgentAction> _actions = const [];
  SessionDoc? _session;
  StreamSubscription<void>? _aSub, _sSub, _nSub;
  Timer? _retry;
  final _answers = <String, String>{};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final id = _ownedBusiness(AppScope.of(context))?.id;
    if (id != null && id != _businessId) {
      _businessId = id;
      _listen();
    }
  }

  Business? _ownedBusiness(AppState app) {
    if (app.business?.isOwner ?? false) return app.business;
    return app.me?.businesses.where((b) => b.isOwner).firstOrNull;
  }

  void _listen() {
    final app = AppScope.read(context);
    _aSub?.cancel();
    _sSub?.cancel();
    _aSub = app.store.approvals(_businessId!).listen(
      (l) => setState(() => _approvals = l),
      onError: _failed,
      cancelOnError: true,
    );
    _sSub = app.store.recentSessions(app.user!.uid).listen(
      (l) {
        final running = l.where((s) => !s.state.isOver).firstOrNull ?? l.firstOrNull;
        setState(() => _session = running);
        if (running != null && running.id != _sessionId) {
          _sessionId = running.id;
          _watchActions();
        }
      },
      onError: _failed,
      cancelOnError: true,
    );
  }

  void _watchActions() {
    _nSub?.cancel();
    _nSub = AppScope.read(context).store.actions(_sessionId!).listen(
      (l) => setState(() => _actions = l),
      onError: _failed,
      cancelOnError: true,
    );
  }

  void _failed(Object e) {
    debugPrint('owner view: $e');
    _retry ??= Timer(const Duration(seconds: 3), () {
      _retry = null;
      if (!mounted) return;
      _listen();
      if (_sessionId != null) _watchActions();
    });
  }

  @override
  void dispose() {
    _retry?.cancel();
    _aSub?.cancel();
    _sSub?.cancel();
    _nSub?.cancel();
    super.dispose();
  }

  Future<void> _decide(Approval a, bool yes) async {
    setState(() => _answers.remove(a.id));
    try {
      await AppScope.read(context).api.decide(a.id, yes);
    } catch (e) {
      if (mounted) setState(() => _answers[a.id] = errorText(context.t, e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final b = _ownedBusiness(AppScope.of(context));
    if (b == null) return Sheet(title: t.ownerView, children: [Notice(t.noBusiness)]);
    final pending = _approvals?.where((a) => a.status == 'pending').toList();
    final decided = _approvals?.where((a) => a.status != 'pending').take(2) ?? const [];
    return Sheet(
      title: t.ownerView,
      children: [
        if (pending == null)
          const Center(child: CircularProgressIndicator())
        else if (pending.isEmpty)
          Text(t.noApprovals, style: context.text.bodyLarge),
        for (final a in [...?pending, ...decided]) ...[
          ApprovalCard(a, onDecide: (yes) => _decide(a, yes), error: _answers[a.id]),
          const Gap(12),
        ],
        const Gap(12),
        LatencyFigure(_session?.latencyMs),
        const Gap(20),
        Text(t.liveActions, style: context.text.titleLarge),
        const Gap(4),
        ActionPanel(_actions),
        const Gap(24),
        Text(t.askLedger, style: context.text.titleLarge),
        const Gap(8),
        _AskBox(b.id),
      ],
    );
  }
}

class ApprovalCard extends StatelessWidget {
  const ApprovalCard(this.a, {super.key, required this.onDecide, this.error});
  final Approval a;
  final Future<void> Function(bool approve) onDecide;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final pending = a.status == 'pending';
    final tag = switch (a.status) {
      'approved' => Tag(t.statusApproved, Icons.check_circle, Tint.yes),
      'rejected' => Tag(t.statusRejected, Icons.cancel, Tint.no),
      'timeout' => Tag(t.statusTimeout, Icons.timer_off, Tint.quiet),
      _ => Tag(t.statusPending, Icons.hourglass_top, Tint.wait),
    };
    final head = a.overLimit
        ? t.overLimit(a.party, rupees(a.wouldReachPaise!), rupees(a.limitPaise!))
        : (a.summary.isNotEmpty ? a.summary : a.reason);
    return Container(
      key: Key('approval-${a.id}'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: pending ? Tint.board : Tint.paper,
        border: Border.all(color: Tint.black, width: pending ? 3 : 1),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          tag,
          const Gap(8),
          Text(head, style: pending ? context.text.headlineMedium : context.text.titleMedium),
          if (a.quantity != null && a.item != null && a.totalPaise != null) ...[
            const Gap(6),
            Text(
              t.sellTo('${quantityText(a.quantity!)} ${unitName(t, a.unit)}', a.item!, rupees(a.totalPaise!)),
              style: context.text.bodyLarge,
            ),
          ],
          // The credit sentence already says why; other reasons need the words.
          if (a.overLimit && a.summary.isNotEmpty) ...[
            const Gap(6),
            Text(a.summary, style: context.text.bodyMedium),
          ],
          if (error != null) ...[
            const Gap(8),
            ColoredBox(color: Tint.paper, child: Notice(error!)),
          ],
          if (pending) ...[
            const Gap(14),
            _Decide(onDecide),
          ],
        ],
      ),
    );
  }
}

class _Decide extends StatefulWidget {
  const _Decide(this.onDecide);
  final Future<void> Function(bool) onDecide;

  @override
  State<_Decide> createState() => _DecideState();
}

class _DecideState extends State<_Decide> {
  bool _busy = false;

  Future<void> _go(bool yes) async {
    setState(() => _busy = true);
    await widget.onDecide(yes);
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: OutlinedButton.icon(
          key: const Key('reject'),
          onPressed: _busy ? null : () => _go(false),
          style: OutlinedButton.styleFrom(backgroundColor: Tint.paper),
          icon: const Icon(Icons.close, color: Tint.no),
          label: FittedBox(child: Text(context.t.reject)),
        ),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: FilledButton.icon(
          key: const Key('approve'),
          onPressed: _busy ? null : () => _go(true),
          style: FilledButton.styleFrom(backgroundColor: Tint.yes, foregroundColor: Colors.white),
          icon: const Icon(Icons.check),
          label: FittedBox(child: Text(context.t.approve)),
        ),
      ),
    ],
  );
}

class LatencyFigure extends StatelessWidget {
  const LatencyFigure(this.ms, {super.key});
  final int? ms;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(context.t.responseTime, style: context.text.titleMedium),
      Text(
        ms == null ? '–' : '${groupIndian(ms!)} ms',
        key: const Key('latency'),
        style: context.text.displayLarge!.copyWith(
          fontSize: 72,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    ],
  );
}

/// Every tool call, newest first.
class ActionPanel extends StatelessWidget {
  const ActionPanel(this.actions, {super.key});
  final List<AgentAction> actions;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    if (actions.isEmpty) return Text(t.noActions, style: context.text.bodyMedium);
    return Column(
      children: [
        for (final a in actions)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Tint.line))),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(a.tool, style: context.text.titleMedium),
                      if (a.summary.isNotEmpty) Text(a.summary, style: context.text.bodyMedium),
                      switch (a.status) {
                        'ok' => Tag(t.actOk, Icons.check_circle, Tint.yes),
                        'refused' => Tag(t.actRefused, Icons.block, Tint.no),
                        'error' => Tag(t.actError, Icons.error, Tint.no),
                        _ => Tag(t.actRunning, Icons.sync, Tint.wait),
                      },
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                if (a.latencyMs != null) Text('${a.latencyMs} ms', style: context.text.titleMedium),
              ],
            ),
          ),
      ],
    );
  }
}

class _AskBox extends StatefulWidget {
  const _AskBox(this.businessId);
  final String businessId;

  @override
  State<_AskBox> createState() => _AskBoxState();
}

class _AskBoxState extends State<_AskBox> {
  final _q = TextEditingController();
  String? _answer, _error;

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  Future<void> _ask() async {
    final q = _q.text.trim();
    if (q.isEmpty) return;
    final app = AppScope.read(context);
    setState(() => _answer = _error = null);
    try {
      final a = await app.api.ask(widget.businessId, q, app.language);
      if (mounted) setState(() => _answer = a);
    } catch (e) {
      if (mounted) setState(() => _error = errorText(context.t, e));
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TextField(
        controller: _q,
        minLines: 1,
        maxLines: 3,
        style: context.text.bodyLarge,
        decoration: InputDecoration(hintText: context.t.askHint),
        textInputAction: TextInputAction.send,
        onSubmitted: (_) => _ask(),
      ),
      const Gap(8),
      BusyButton(label: context.t.ask, onPressed: _ask),
      if (_answer != null) ...[const Gap(12), Text(_answer!, style: context.text.titleLarge)],
      if (_error != null) ...[const Gap(12), Notice(_error!)],
    ],
  );
}
