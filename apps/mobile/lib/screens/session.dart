import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../app_state.dart';
import '../data/models.dart';
import '../data/session_controller.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import '../ui/words.dart';
import 'session_views.dart';

/// Runs a deal. [role] is the WebSocket role: seller, buyer, counter or guest.
class SessionScreen extends StatefulWidget {
  const SessionScreen({super.key, required this.ref, required this.role, this.onDone});
  final SessionRef ref;
  final String role;

  /// Defaults to going back home.
  final VoidCallback? onDone;

  @override
  State<SessionScreen> createState() => _SessionScreenState();
}

class _SessionScreenState extends State<SessionScreen> {
  SessionController? _c;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c != null) return;
    final app = AppScope.read(context);
    final side = widget.role == 'seller' ? 'seller' : 'buyer';
    _c = SessionController(
      sessionId: widget.ref.id,
      role: widget.role,
      uri: app.api.socketUri(widget.ref.id),
      tokens: app.api.tokens,
      watch: () => app.store.session(widget.ref.id),
      watchCaptions: widget.role == 'counter' ? null : () => app.store.captions(widget.ref.id, side),
    )..start();
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  void _done() => widget.onDone != null ? widget.onDone!() : Navigator.of(context).pop();

  void _say(String s) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(s, style: const TextStyle(fontSize: 18))));

  @override
  Widget build(BuildContext context) {
    final c = _c!;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (did, _) {
        // Back never drops a running deal by accident; End is the way out.
        if (!did && (c.ended || c.doc == null)) _done();
      },
      child: ListenableBuilder(
        listenable: c,
        builder: (context, _) {
          final s = DealViewState.of(c);
          final t = context.t;
          final a = DealActions(
            onTap: (p, y) {
              if (!c.tapConfirm(p, y)) _say(t.reconnecting);
            },
            onChange: () {
              if (!c.tapChange()) _say(t.reconnecting);
            },
            onEnd: () {
              c.end();
              // With no link there is nobody to wait for.
              if (!c.socket.isReady) return _done();
              Future.delayed(const Duration(seconds: 4), () {
                if (mounted && !c.ended) _done();
              });
            },
            onDone: _done,
            onRetryMic: c.startMic,
            onSpeaker: c.setSpeaker,
          );
          // The server closed before Firestore said why: do not trap the user.
          if (c.doc != null && c.ended && !c.doc!.state.isOver) {
            return Sheet(
              bottom: SizedBox(
                width: double.infinity,
                child: FilledButton(onPressed: _done, child: Text(t.done)),
              ),
              children: [const Gap(40), Notice(t.stAbandoned, icon: Icons.stop_circle_outlined, color: Tint.quiet)],
            );
          }
          return widget.role == 'counter'
              ? CounterView(s: s, a: a)
              : CallView(
                  s: s,
                  a: a,
                  joinPanel: widget.ref.joinCode == null ? null : JoinPanel(widget.ref),
                );
        },
      ),
    );
  }
}

class JoinPanel extends StatelessWidget {
  const JoinPanel(this.ref, {super.key});
  final SessionRef ref;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(t.shareCode, style: context.text.bodyLarge),
          const Gap(8),
          Container(
            color: Tint.board,
            padding: const EdgeInsets.all(12),
            alignment: Alignment.center,
            child: FittedBox(
              child: SelectableText(
                ref.joinCode!,
                style: context.text.displayLarge!.copyWith(letterSpacing: 6),
              ),
            ),
          ),
          if (ref.guestLink != null) ...[
            const Gap(8),
            BusyButton(
              outlined: true,
              icon: Icons.share,
              label: t.shareLink,
              onPressed: () async {
                try {
                  await SharePlus.instance.share(ShareParams(text: t.shareText(ref.guestLink!)));
                } catch (_) {
                  // The link is on screen below for copying.
                }
              },
            ),
            const Gap(4),
            SelectableText(ref.guestLink!, style: context.text.labelMedium),
          ],
        ],
      ),
    );
  }
}
