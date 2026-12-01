import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../data/format.dart';
import '../data/models.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import '../ui/words.dart';
import 'session.dart';

/// Who is buying and which language each side speaks, for both modes.
class NewDealScreen extends StatefulWidget {
  const NewDealScreen({super.key, required this.business, required this.mode});
  final Business business;
  final String mode;

  @override
  State<NewDealScreen> createState() => _NewDealScreenState();
}

class _NewDealScreenState extends State<NewDealScreen> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  Future<List<Party>>? _parties;
  Party? _party;
  bool _isNew = false;
  String _mine = 'en', _theirs = 'hi';
  String? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_parties != null) return;
    final app = AppScope.read(context);
    _mine = app.language;
    _loadParties();
  }

  void _loadParties() => _parties = AppScope.read(context).api.parties(widget.business.id)..ignore();

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    final t = context.t;
    String? name, phone;
    if (_party == null) {
      name = _name.text.trim();
      phone = normalisePhone(_phone.text);
      if (!_isNew) return setState(() => _error = t.whoIsBuying);
      if (name.isEmpty) return setState(() => _error = t.needName);
      if (phone == null) return setState(() => _error = t.badPhone);
    }
    setState(() => _error = null);
    try {
      final ref = await AppScope.read(context).api.createSession(
        businessId: widget.business.id,
        mode: widget.mode,
        partyId: _party?.id,
        buyerName: name,
        buyerPhone: phone,
        sellerLanguage: _mine,
        buyerLanguage: _theirs,
      );
      if (!mounted) return;
      await Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => SessionScreen(ref: ref, role: widget.mode == 'counter' ? 'counter' : 'seller'),
        ),
      );
    } catch (e) {
      if (mounted) setState(() => _error = errorText(context.t, e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final call = widget.mode == 'call';
    return Sheet(
      title: call ? t.callMode : t.counterMode,
      bottom: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_error != null) ...[Notice(_error!), const Gap(8)],
          BusyButton(label: call ? t.startCall : t.startDeal, icon: call ? Icons.call : Icons.mic, onPressed: _start),
        ],
      ),
      children: [
        Text(t.whoIsBuying, style: context.text.headlineMedium),
        const Gap(12),
        FutureBuilder(
          future: _parties,
          builder: (context, snap) {
            if (snap.hasError) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Notice(errorText(t, snap.error!)),
                  TextButton(onPressed: () => setState(_loadParties), child: Text(t.tryAgain)),
                ],
              );
            }
            if (!snap.hasData) return const Center(child: CircularProgressIndicator());
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final p in snap.data!)
                  _Choice(
                    p.name,
                    p.phone,
                    _party?.id == p.id,
                    () => setState(() {
                      _party = p;
                      _isNew = false;
                      _theirs = p.language;
                    }),
                  ),
              ],
            );
          },
        ),
        _Choice(
          t.newBuyer,
          null,
          _isNew,
          () => setState(() {
            _party = null;
            _isNew = true;
          }),
        ),
        if (_isNew) ...[
          const Gap(8),
          TextField(
            controller: _name,
            style: context.text.titleLarge,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(labelText: t.buyerName),
          ),
          const Gap(12),
          TextField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            style: context.text.titleLarge,
            decoration: InputDecoration(labelText: t.buyerPhone, prefixText: '+91 '),
          ),
        ],
        const Gap(24),
        Text(t.youSpeak, style: context.text.titleMedium),
        const Gap(8),
        LanguagePicker(value: _mine, onPick: (l) => setState(() => _mine = l)),
        const Gap(20),
        Text(t.theySpeak, style: context.text.titleMedium),
        const Gap(8),
        LanguagePicker(value: _theirs, onPick: (l) => setState(() => _theirs = l)),
      ],
    );
  }
}

class _Choice extends StatelessWidget {
  const _Choice(this.title, this.sub, this.on, this.onTap);
  final String title;
  final String? sub;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Semantics(
      selected: on,
      button: true,
      child: Material(
        color: on ? Tint.board : Tint.paper,
        shape: RoundedRectangleBorder(
          side: BorderSide(color: Tint.black, width: on ? 2 : 1),
          borderRadius: BorderRadius.circular(8),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                Icon(on ? Icons.check_circle : Icons.circle_outlined, size: 28),
                const SizedBox(width: 14),
                Expanded(child: Text(title, style: context.text.titleMedium)),
                if (sub != null) Text(sub!, style: context.text.labelMedium),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
