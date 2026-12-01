import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vaakku/data/models.dart';
import 'package:vaakku/data/session_controller.dart';
import 'package:vaakku/data/session_socket.dart';
import 'package:vaakku/l10n/app_localizations.dart';
import 'package:vaakku/main.dart' show appDelegates;
import 'package:vaakku/screens/deal_detail.dart';
import 'package:vaakku/screens/owner.dart';
import 'package:vaakku/screens/session_views.dart';
import 'package:vaakku/ui/deal_card.dart';
import 'package:vaakku/ui/theme.dart';
import 'package:vaakku/ui/words.dart';

final now = DateTime(2026, 12, 1, 10);

const terms = Terms(
  dealId: 'd1',
  version: 2,
  item: 'Onion',
  quantity: 50,
  unit: 'kg',
  ratePaise: 4200,
  totalPaise: 210000,
  dueDate: '2026-12-05',
);

Future<void> show(WidgetTester tester, Widget w, {String lang = 'en', bool scroll = false}) async {
  tester.view.physicalSize = const Size(360, 780);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: vaakkuTheme(lang),
      locale: Locale(lang),
      localizationsDelegates: appDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: scroll ? Scaffold(body: SingleChildScrollView(child: w)) : w,
    ),
  );
  await tester.pump();
}

SessionDoc doc(
  DealState s, {
  Terms? deal = terms,
  Map<String, bool> confirmed = const {},
  Map<String, bool> optIn = const {},
  Map<String, String> receipts = const {},
}) => SessionDoc(
  id: 's',
  state: s,
  seller: const Side('Suresh', 'ml'),
  buyer: const Side('Ravi', 'hi'),
  deal: deal,
  confirmed: confirmed,
  optIn: optIn,
  receipts: receipts,
);

void main() {
  setUpAll(() async {
    await initializeDateFormatting();
    for (final f in ['NotoSans', 'NotoSansDevanagari', 'NotoSansMalayalam', 'NotoSansTamil']) {
      final bytes = File('assets/fonts/$f.ttf').readAsBytesSync();
      await (FontLoader(f)..addFont(Future.value(ByteData.sublistView(bytes)))).load();
    }
  });

  group('deal card', () {
    testWidgets('full terms', (tester) async {
      await show(
        tester,
        DealCard(terms: terms, confirmed: const {'seller': true, 'buyer': false}, seller: 'Suresh', buyer: 'Ravi', now: now),
        scroll: true,
      );
      expect(find.text('Onion'), findsOneWidget);
      expect(find.text('50'), findsOneWidget);
      expect(find.text('₹42'), findsOneWidget);
      expect(find.text('₹2,100'), findsOneWidget);
      expect(find.text('Saturday'), findsOneWidget);
      expect(find.text('5 Dec, in 4 days'), findsOneWidget);
      expect(find.descendant(of: find.byKey(const Key('chip-seller')), matching: find.text('Said yes')), findsOneWidget);
      expect(find.descendant(of: find.byKey(const Key('chip-buyer')), matching: find.text('Waiting')), findsOneWidget);
      expect(find.text('Not sure'), findsNothing);
    });

    testWidgets('deal numbers are 40sp or more', (tester) async {
      await show(tester, DealCard(terms: terms, now: now), scroll: true);
      for (final s in ['50', '₹42', '₹2,100']) {
        expect(tester.widget<Text>(find.text(s)).style!.fontSize, greaterThanOrEqualTo(40), reason: s);
      }
    });

    testWidgets('low confidence is marked by icon and words', (tester) async {
      await show(
        tester,
        DealCard(
          terms: const Terms(item: 'Onion', quantity: 2, unit: 'mann', ratePaise: 100, lowConfidence: ['unit', 'rate']),
          now: now,
        ),
        scroll: true,
      );
      expect(find.byKey(const Key('low-quantity')), findsOneWidget);
      expect(find.byKey(const Key('low-rate')), findsOneWidget);
      expect(find.byKey(const Key('low-item')), findsNothing);
    });

    testWidgets('missing fields are blank', (tester) async {
      await show(
        tester,
        DealCard(
          terms: const Terms(item: 'Onion', quantity: 50, missing: ['unit', 'rate', 'due_date']),
          now: now,
        ),
        scroll: true,
      );
      for (final f in ['unit', 'rate', 'due', 'total']) {
        expect(find.byKey(Key('blank-$f')), findsOneWidget, reason: f);
      }
      expect(find.byKey(const Key('blank-item')), findsNothing);
    });

    testWidgets('no terms yet shows every slot blank', (tester) async {
      await show(tester, const DealCard(terms: null), scroll: true);
      for (final f in ['item', 'quantity', 'rate', 'total', 'due']) {
        expect(find.byKey(Key('blank-$f')), findsOneWidget, reason: f);
      }
    });

    for (final lang in ['ml', 'hi', 'ta']) {
      testWidgets('reads in $lang', (tester) async {
        await show(
          tester,
          DealCard(terms: terms, confirmed: const {}, now: DateTime(2026, 12, 4)),
          lang: lang,
          scroll: true,
        );
        final t = lookupAppLocalizations(Locale(lang));
        expect(find.text(t.tomorrow), findsOneWidget);
        expect(find.text(t.waitingYes), findsNWidgets(2));
        expect(find.text('₹2,100'), findsOneWidget);
      });
    }
  });

  group('counter screen', () {
    Future<List<String>> pump(
      WidgetTester tester,
      SessionDoc? d, {
      Set<String> taps = const {},
      LinkStatus link = LinkStatus.ready,
      MicState mic = MicState.on,
      bool speaking = false,
      String lang = 'en',
    }) async {
      final log = <String>[];
      await show(
        tester,
        CounterView(
          s: DealViewState(doc: d, tapOffers: taps, link: link, mic: mic, agentSpeaking: speaking, now: now),
          a: DealActions(
            onTap: (p, y) => log.add('$p $y'),
            onEnd: () => log.add('end'),
            onDone: () => log.add('done'),
            onRetryMic: () => log.add('mic'),
          ),
        ),
        lang: lang,
      );
      return log;
    }

    // Every state, in every language, on a small phone: the right headline and no overflow.
    for (final lang in ['en', 'ml', 'hi', 'ta']) {
      for (final s in DealState.values) {
        testWidgets('${s.wire} $lang', (tester) async {
          await pump(
            tester,
            doc(s, receipts: {'seller': 'Receipt S', 'buyer': 'Receipt B'}),
            lang: lang,
            taps: s == DealState.confirming ? {'seller', 'buyer'} : {},
          );
          final t = lookupAppLocalizations(Locale(lang));
          expect(tester.widget<Text>(find.byKey(const Key('state'))).data, stateText(t, s));
          expect(find.byType(DealCard), s == DealState.optIn ? findsNothing : findsOneWidget);
          final quiet = s == DealState.listening || s == DealState.proposed;
          expect(find.text(t.silentUntil), quiet ? findsOneWidget : findsNothing);
          final receipts = s == DealState.committed || s == DealState.reversed;
          expect(find.text('Receipt S'), receipts ? findsOneWidget : findsNothing);
          expect(find.text('Receipt B'), receipts ? findsOneWidget : findsNothing);
          expect(find.text(t.done), s.isOver ? findsOneWidget : findsNothing);
          expect(find.byKey(const Key('end')), s.isOver ? findsNothing : findsOneWidget);
        });
      }
    }

    testWidgets('opt-in shows who has said yes', (tester) async {
      await pump(tester, doc(DealState.optIn, optIn: {'seller': true}));
      expect(find.text('Suresh: Said yes'), findsOneWidget);
      expect(find.textContaining('Ravi: Say'), findsOneWidget);
    });

    testWidgets('shows both languages', (tester) async {
      await pump(tester, doc(DealState.listening));
      expect(find.text('Understands മലയാളം and हिन्दी'), findsOneWidget);
    });

    testWidgets('the agent speaking replaces the listening line', (tester) async {
      await pump(tester, doc(DealState.listening), speaking: true);
      expect(find.text('Vaakku is speaking'), findsOneWidget);
      expect(find.text('Silent until the terms settle'), findsNothing);
    });

    testWidgets('no tap buttons unless offered, only the spoken prompt', (tester) async {
      await pump(tester, doc(DealState.confirming));
      expect(find.byKey(const Key('tap-seller')), findsNothing);
      expect(find.textContaining('haan'), findsOneWidget);
      expect(find.textContaining('athe'), findsOneWidget);
    });

    testWidgets('tap buttons appear for the offered side only', (tester) async {
      final log = await pump(tester, doc(DealState.confirming), taps: {'buyer'});
      expect(find.byKey(const Key('tap-seller')), findsNothing);
      final yes = find.descendant(of: find.byKey(const Key('tap-buyer')), matching: find.text('Yes'));
      await tester.ensureVisible(yes);
      await tester.tap(yes);
      final no = find.descendant(of: find.byKey(const Key('tap-buyer')), matching: find.text('No'));
      await tester.tap(no);
      expect(log, ['buyer true', 'buyer false']);
    });

    testWidgets('ending asks first', (tester) async {
      final log = await pump(tester, doc(DealState.listening));
      await tester.tap(find.byKey(const Key('end')));
      await tester.pump();
      expect(log, isEmpty);
      expect(find.text('Stop now? Nothing is written yet.'), findsOneWidget);
      await tester.tap(find.byKey(const Key('end-yes')));
      expect(log, ['end']);
    });

    testWidgets('a dropped line keeps the card on screen', (tester) async {
      await pump(tester, doc(DealState.readBack), link: LinkStatus.retrying);
      expect(find.text('Line dropped. Joining again…'), findsOneWidget);
      expect(find.text('₹2,100'), findsOneWidget);
    });

    testWidgets('a refused microphone says what to do', (tester) async {
      final log = await pump(tester, doc(DealState.listening), mic: MicState.denied);
      await tester.tap(find.text('Try again'));
      expect(log, ['mic']);
    });

    testWidgets('survives large system text', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pump(tester, doc(DealState.confirming), taps: {'seller', 'buyer'}, lang: 'ml');
    });
  });

  group('call screen', () {
    Future<List<String>> pump(
      WidgetTester tester,
      SessionDoc d, {
      String side = 'buyer',
      List<Caption> captions = const [],
      Set<String> taps = const {},
      String lang = 'en',
    }) async {
      final log = <String>[];
      await show(
        tester,
        CallView(
          s: DealViewState(doc: d, side: side, captions: captions, tapOffers: taps, now: now),
          a: DealActions(onChange: () => log.add('change'), onTap: (p, y) => log.add('$p $y'), onSpeaker: (_) {}),
        ),
        lang: lang,
      );
      return log;
    }

    testWidgets('who hears what, captions oldest first', (tester) async {
      await pump(
        tester,
        doc(DealState.listening),
        captions: [Caption(2, 'seller', 'buyer', 'second'), Caption(1, 'seller', 'buyer', 'first')],
      );
      expect(find.text('You hears हिन्दी'), findsNothing);
      expect(find.text('You hear हिन्दी'), findsOneWidget);
      expect(find.text('Suresh hears മലയാളം'), findsOneWidget);
      expect(tester.getTopLeft(find.text('first')).dy, lessThan(tester.getTopLeft(find.text('second')).dy));
    });

    testWidgets('prompts for yes in the language of this side', (tester) async {
      await pump(tester, doc(DealState.confirming));
      expect(find.textContaining('haan'), findsOneWidget);
      await pump(tester, doc(DealState.confirming), side: 'seller');
      expect(find.textContaining('athe'), findsOneWidget);
      await pump(tester, doc(DealState.confirming, confirmed: {'buyer': true}));
      expect(find.byKey(const Key('say-yes')), findsNothing);
    });

    testWidgets('shows whether the other side has said yes', (tester) async {
      await pump(tester, doc(DealState.confirming));
      expect(find.text('Suresh: Waiting'), findsOneWidget);
      await pump(tester, doc(DealState.confirming, confirmed: {'seller': true}));
      expect(find.text('Suresh: Said yes'), findsOneWidget);
    });

    testWidgets('change something sends tap_change', (tester) async {
      final log = await pump(tester, doc(DealState.confirming));
      await tester.tap(find.byKey(const Key('change')));
      expect(log, ['change']);
    });

    for (final lang in ['ml', 'hi', 'ta']) {
      for (final s in DealState.values) {
        testWidgets('fits ${s.wire} $lang', (tester) => pump(tester, doc(s), lang: lang, taps: {'buyer'}));
      }
    }
  });

  group('owner', () {
    Approval approval([String status = 'pending']) => Approval(
      id: 'a1',
      party: 'Babu Stores',
      item: 'Onion',
      quantity: 100,
      unit: 'kg',
      totalPaise: 420000,
      limitPaise: 1000000,
      wouldReachPaise: 1240000,
      status: status,
    );

    testWidgets('says the limit in one sentence and decides', (tester) async {
      final log = <bool>[];
      await show(tester, ApprovalCard(approval(), onDecide: (y) async => log.add(y)), scroll: true);
      expect(find.text('Babu Stores would reach ₹12,400 against a ₹10,000 limit'), findsOneWidget);
      expect(find.text('100 kg Onion for ₹4,200'), findsOneWidget);
      await tester.tap(find.byKey(const Key('approve')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('reject')));
      await tester.pump();
      expect(log, [true, false]);
    });

    for (final (s, text) in [('approved', 'Approved'), ('rejected', 'Rejected'), ('timeout', 'Too late to answer')]) {
      testWidgets('$s has no buttons', (tester) async {
        await show(tester, ApprovalCard(approval(s), onDecide: (_) async {}), scroll: true);
        expect(find.text(text), findsOneWidget);
        expect(find.byKey(const Key('approve')), findsNothing);
      });
    }

    testWidgets('a reason other than credit is shown as given', (tester) async {
      await show(
        tester,
        ApprovalCard(
          Approval(id: 'x', party: 'Ravi', reason: 'duplicate', summary: 'Same deal 2 minutes ago'),
          onDecide: (_) async {},
        ),
        scroll: true,
      );
      expect(find.text('Same deal 2 minutes ago'), findsOneWidget);
    });

    for (final lang in ['ml', 'hi', 'ta']) {
      testWidgets('card fits in $lang', (tester) async {
        await show(tester, ApprovalCard(approval(), onDecide: (_) async {}), lang: lang, scroll: true);
        expect(find.textContaining('₹12,400'), findsOneWidget);
      });
    }

    testWidgets('actions and latency', (tester) async {
      await show(
        tester,
        Column(
          children: [
            const LatencyFigure(1180),
            ActionPanel([
              AgentAction(2, 'commit_deal', 'refused', 41, 'buyer has not said yes'),
              AgentAction(1, 'propose_deal', 'ok', 63, ''),
            ]),
          ],
        ),
        scroll: true,
      );
      expect(find.text('1,180 ms'), findsOneWidget);
      expect(find.text('41 ms'), findsOneWidget);
      expect(find.text('Refused'), findsOneWidget);
    });
  });

  testWidgets('undo asks on the page and needs a reason', (tester) async {
    final log = <String>[];
    final d = DealDetail(
      DealSummary('d1', terms, DealState.committed, 'Suresh', 'Ravi', true),
      [Confirmation('seller', 'voice', 'ml', 'https://x/a.wav'), Confirmation('buyer', 'tap', 'hi', null)],
      [JournalEntry('e1', 'sale', '1100', 'Receivable', 210000, 0)],
      true,
    );
    await show(tester, DealDetailBody(d, now: now, onUndo: (r) async => log.add(r)), scroll: true);
    expect(find.text('Play'), findsOneWidget);
    expect(find.text('No recording'), findsOneWidget);
    expect(find.text('Receivable'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('undo')));
    await tester.tap(find.byKey(const Key('undo')));
    await tester.pump();
    await tester.ensureVisible(find.byKey(const Key('undo-yes')));
    await tester.tap(find.byKey(const Key('undo-yes')));
    expect(log, isEmpty);
    await tester.enterText(find.byType(TextField), 'wrong rate');
    await tester.pump();
    await tester.ensureVisible(find.byKey(const Key('undo-yes')));
    await tester.tap(find.byKey(const Key('undo-yes')));
    await tester.pump();
    expect(log, ['wrong rate']);
  });
}
