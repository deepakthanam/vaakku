import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../data/api.dart';
import '../data/models.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import '../ui/words.dart';
import 'session.dart';

/// Opened from a guest link: a plain notice first, then the call screen.
class GuestScreen extends StatefulWidget {
  const GuestScreen({super.key, required this.token});
  final String token;

  @override
  State<GuestScreen> createState() => _GuestScreenState();
}

class _GuestScreenState extends State<GuestScreen> {
  SessionRef? _ref;
  String? _error;

  Future<void> _join() async {
    final app = AppScope.read(context);
    setState(() => _error = null);
    try {
      await app.ensureGuest();
      final ref = await app.api.join(guestToken: widget.token);
      if (mounted) setState(() => _ref = ref);
    } on ApiError catch (e) {
      if (!mounted) return;
      final bad = const [400, 403, 404, 409, 410].contains(e.status);
      setState(() => _error = bad ? context.t.badLink : errorText(context.t, e));
    } catch (e) {
      if (mounted) setState(() => _error = errorText(context.t, e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final app = AppScope.of(context);
    final ref = _ref;
    if (ref != null) {
      return SessionScreen(ref: ref, role: ref.role ?? 'guest', onDone: () => setState(() => _ref = null));
    }
    return Sheet(
      bottom: BusyButton(label: t.allowMic, icon: Icons.mic, onPressed: _join),
      children: [
        const Gap(8),
        LanguagePicker(value: app.language, onPick: app.setLanguage),
        const Gap(24),
        Text(t.guestTitle, style: context.text.headlineMedium),
        const Gap(16),
        Container(
          color: Tint.board,
          padding: const EdgeInsets.all(18),
          child: Text(t.aiNotice, key: const Key('ai-notice'), style: context.text.titleMedium!.copyWith(height: 1.45)),
        ),
        if (_error != null) ...[const Gap(16), Notice(_error!)],
      ],
    );
  }
}
