import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../data/api.dart';
import '../data/format.dart';
import '../data/models.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import '../ui/words.dart';
import 'deal_detail.dart';
import 'new_deal.dart';
import 'session.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  String? _loadedFor;
  Future<List<DealSummary>>? _deals;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final b = AppScope.of(context).business;
    if (b != null && b.id != _loadedFor) _load(b.id);
  }

  void _load(String id) {
    _loadedFor = id;
    _deals = AppScope.read(context).api.deals(id)..ignore();
  }

  Future<void> _go(Widget screen) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
    _reload();
  }

  void _reload() {
    if (mounted && _loadedFor != null) setState(() => _load(_loadedFor!));
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final app = AppScope.of(context);
    final b = app.business;
    final all = app.me?.businesses ?? const <Business>[];
    return Sheet(
      title: b?.name ?? t.appName,
      actions: [
        IconButton(
          iconSize: 30,
          tooltip: t.pickLanguage,
          icon: const Icon(Icons.translate),
          onPressed: () => _go(const _Settings()),
        ),
      ],
      children: [
        if (all.length > 1) ...[
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final x in all)
                ChoiceChip(
                  label: Padding(padding: const EdgeInsets.all(8), child: Text(x.name)),
                  selected: x.id == b?.id,
                  selectedColor: Tint.board,
                  onSelected: (_) => app.pickBusiness(x.id),
                ),
            ],
          ),
          const Gap(12),
        ],
        if (b == null) ...[
          Notice(t.noBusiness, icon: Icons.info_outline, color: Tint.wait),
          const Gap(16),
        ] else ...[
          _Start(
            icon: Icons.storefront,
            title: t.counterMode,
            hint: t.counterModeHint,
            main: true,
            onTap: () => _go(NewDealScreen(business: b, mode: 'counter')),
          ),
          const Gap(12),
          _Start(
            icon: Icons.call,
            title: t.callMode,
            hint: t.callModeHint,
            onTap: () => _go(NewDealScreen(business: b, mode: 'call')),
          ),
          const Gap(12),
        ],
        _Start(icon: Icons.dialpad, title: t.joinWithCode, onTap: () => _go(const JoinScreen())),
        if (b?.isOwner ?? false) ...[
          const Gap(12),
          _Start(
            icon: Icons.verified_user_outlined,
            title: t.ownerView,
            onTap: () async {
              await Navigator.of(context).pushNamed('/owner');
              _reload();
            },
          ),
        ],
        if (b != null) ...[
          const Gap(28),
          Text(t.recentDeals, style: context.text.titleLarge),
          const Gap(4),
          FutureBuilder(
            future: _deals,
            builder: (context, snap) {
              if (snap.hasError) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Gap(8),
                    Notice(errorText(t, snap.error!)),
                    TextButton(onPressed: _reload, child: Text(t.tryAgain)),
                  ],
                );
              }
              final deals = snap.data;
              if (deals == null) {
                return const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              if (deals.isEmpty) return Text(t.noDeals, style: context.text.bodyMedium);
              return Column(
                children: [
                  for (final d in deals)
                    _DealRow(d, b, () => _go(DealDetailScreen(business: b, dealId: d.id))),
                ],
              );
            },
          ),
        ],
      ],
    );
  }
}

class _Start extends StatelessWidget {
  const _Start({required this.icon, required this.title, this.hint, required this.onTap, this.main = false});
  final IconData icon;
  final String title;
  final String? hint;
  final VoidCallback onTap;
  final bool main;

  @override
  Widget build(BuildContext context) => Material(
    color: main ? Tint.board : Tint.paper,
    shape: RoundedRectangleBorder(
      side: const BorderSide(color: Tint.black, width: 2),
      borderRadius: BorderRadius.circular(8),
    ),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 18, vertical: main ? 26 : 16),
        child: Row(
          children: [
            Icon(icon, size: main ? 44 : 32),
            const SizedBox(width: 18),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: main ? context.text.headlineMedium : context.text.titleMedium),
                  if (hint != null) Text(hint!, style: context.text.bodyMedium),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _DealRow extends StatelessWidget {
  const _DealRow(this.d, this.mine, this.onTap);
  final DealSummary d;
  final Business mine;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final other = d.sellerName == mine.name ? d.buyerName : d.sellerName;
    final q = d.terms.quantity;
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Tint.line))),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(other, style: context.text.titleMedium),
                  Text(
                    [
                      if (q != null) '${quantityText(q)} ${unitName(context.t, d.terms.unit)}',
                      ?d.terms.item,
                    ].join(' '),
                    style: context.text.bodyMedium,
                  ),
                  if (d.state != DealState.committed) dealStateTag(context, d.state),
                ],
              ),
            ),
            const SizedBox(width: 12),
            if (d.terms.totalPaise != null) Text(rupees(d.terms.totalPaise!), style: context.text.titleLarge),
          ],
        ),
      ),
    );
  }
}

class JoinScreen extends StatefulWidget {
  const JoinScreen({super.key});

  @override
  State<JoinScreen> createState() => _JoinScreenState();
}

class _JoinScreenState extends State<JoinScreen> {
  final _code = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _join() async {
    final raw = _code.text.trim();
    if (raw.isEmpty) return setState(() => _error = context.t.badJoinCode);
    setState(() => _error = null);
    // A pasted guest link works here too.
    final token = guestTokenFrom(raw);
    try {
      final r = await AppScope.read(
        context,
      ).api.join(code: token == null ? raw.toUpperCase() : null, guestToken: token);
      if (!mounted) return;
      await Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(builder: (_) => SessionScreen(ref: r, role: r.role ?? 'buyer')),
      );
    } on ApiError catch (e) {
      if (!mounted) return;
      final bad = e.status == 404 || e.status == 400 || e.status == 410;
      setState(() => _error = bad ? context.t.badJoinCode : errorText(context.t, e));
    } catch (e) {
      if (mounted) setState(() => _error = errorText(context.t, e));
    }
  }

  @override
  Widget build(BuildContext context) => Sheet(
    title: context.t.joinWithCode,
    bottom: BusyButton(label: context.t.join, onPressed: _join),
    children: [
      TextField(
        controller: _code,
        autofocus: true,
        autocorrect: false,
        textCapitalization: TextCapitalization.characters,
        style: context.text.displayMedium,
        decoration: InputDecoration(labelText: context.t.joinCode),
        inputFormatters: [FilteringTextInputFormatter.deny(RegExp(r'\s'))],
        onSubmitted: (_) => _join(),
      ),
      const Gap(16),
      Text(context.t.aiNotice, style: context.text.bodyMedium),
      if (_error != null) ...[const Gap(16), Notice(_error!)],
    ],
  );
}

class _Settings extends StatelessWidget {
  const _Settings();

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return Sheet(
      title: context.t.pickLanguage,
      children: [
        LanguagePicker(value: app.language, onPick: app.setLanguage),
        const Gap(32),
        OutlinedButton(
          onPressed: () async {
            Navigator.of(context).pop();
            await app.signOut();
          },
          child: Text(context.t.signOut),
        ),
      ],
    );
  }
}
