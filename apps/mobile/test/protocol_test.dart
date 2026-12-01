import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:vaakku/audio/audio_io.dart';
import 'package:vaakku/data/api.dart';
import 'package:vaakku/data/models.dart';
import 'package:vaakku/data/session_controller.dart';
import 'package:vaakku/data/session_socket.dart';

import 'fakes.dart';

class _Rig {
  _Rig({FakeTokens? tokens, int refuseFirst = 0}) : tokens = tokens ?? FakeTokens() {
    socket = SessionSocket(
      uri: Uri.parse('wss://g/ws/session/s1'),
      role: 'counter',
      tokens: this.tokens,
      onAudio: audio.add,
      onInterrupted: () => flushes++,
      connect: (u) {
        links.add(FakeSocket(refuse: links.length < refuseFirst));
        return links.last;
      },
    );
  }
  final FakeTokens tokens;
  final links = <FakeSocket>[];
  final audio = <Uint8List>[];
  int flushes = 0;
  late final SessionSocket socket;

  Map<String, dynamic> last() => jsonDecode(links.last.sent.last as String) as Map<String, dynamic>;
}

void _run(void Function(FakeAsync a, _Rig r) body, {FakeTokens? tokens, int refuseFirst = 0}) {
  fakeAsync((a) {
    final r = _Rig(tokens: tokens, refuseFirst: refuseFirst);
    r.socket.open();
    a.flushMicrotasks();
    body(a, r);
    r.socket.dispose();
    a.flushMicrotasks();
  });
}

void _ready(FakeAsync a, _Rig r) {
  r.links.last.say('{"type":"ready","in_rate":16000,"out_rate":24000}');
  a.flushMicrotasks();
}

void main() {
  group('socket', () {
    test('the first frame is auth', () {
      _run((a, r) {
        expect(r.last(), {'type': 'auth', 'id_token': 'id', 'app_check_token': 'app', 'role': 'counter'});
        expect(r.socket.status.value, LinkStatus.connecting);
        _ready(a, r);
        expect(r.socket.status.value, LinkStatus.ready);
      });
    });

    test('a missing App Check token does not stop the session', () {
      _run((a, r) => expect(r.last()['app_check_token'], ''), tokens: FakeTokens(check: null));
    });

    test('mic frames go up only once ready', () {
      _run((a, r) {
        r.socket.sendFrame(Uint8List(3200));
        expect(r.links.single.sent.length, 1);
        _ready(a, r);
        r.socket.sendFrame(Uint8List(3200));
        expect((r.links.single.sent.last as Uint8List).length, 3200);
      });
    });

    test('audio and control messages are handled in order', () {
      _run((a, r) {
        _ready(a, r);
        r.links.last
          ..say(Uint8List(480))
          ..say('{"type":"agent_speaking","value":true}')
          ..say('{"type":"latency","ms":812}')
          ..say('{"type":"tap_fallback","party":"buyer"}')
          ..say('{"type":"interrupted"}')
          ..say('not json')
          ..say('{"type":"something_new"}');
        a.flushMicrotasks();
        expect(r.audio.single.length, 480);
        expect(r.socket.agentSpeaking.value, true);
        expect(r.socket.latencyMs.value, 812);
        expect(r.socket.tapFallback.value, {'buyer'});
        expect(r.flushes, 1);
        expect(r.socket.status.value, LinkStatus.ready);
      });
    });

    test('taps carry party, version and answer', () {
      _run((a, r) {
        expect(r.socket.tapConfirm('buyer', 3, true), false, reason: 'no link yet');
        _ready(a, r);
        expect(r.socket.tapConfirm('buyer', 3, true), true);
        expect(r.last(), {'type': 'tap_confirm', 'party': 'buyer', 'deal_version': 3, 'answer': 'yes'});
        r.socket.tapConfirm('seller', 4, false);
        expect(r.last()['answer'], 'no');
        r.socket.tapChange();
        expect(r.last(), {'type': 'tap_change'});
        r.socket.endSession();
        expect(r.last(), {'type': 'end_session'});
      });
    });

    test('a dropped link stops sound, reconnects and sends auth again', () {
      _run((a, r) {
        _ready(a, r);
        r.links.last.drop(1006);
        a.flushMicrotasks();
        expect(r.socket.status.value, LinkStatus.retrying);
        expect(r.flushes, 1);
        r.socket.sendFrame(Uint8List(3200));
        a.elapse(const Duration(seconds: 1));
        expect(r.links.length, 2);
        expect(r.last()['type'], 'auth');
        expect(r.links[1].sent.length, 1, reason: 'stale speech is not sent');
        _ready(a, r);
        expect(r.socket.status.value, LinkStatus.ready);
      });
    });

    test('backoff grows and one failure schedules one attempt', () {
      _run((a, r) {
        expect(r.links.length, 1);
        a.elapse(const Duration(milliseconds: 600));
        expect(r.links.length, 2);
        a.elapse(const Duration(seconds: 60));
        expect(r.links.length, inInclusiveRange(9, 20));
      }, refuseFirst: 1000);
    });

    test('a server that never says ready is dropped', () {
      _run((a, r) {
        a.elapse(const Duration(seconds: 17));
        expect(r.links.length, 2);
      });
    });

    test('4401 refreshes the token once, then gives up', () {
      _run((a, r) {
        r.links.last.say('{"type":"error","code":"unauthenticated","message":""}');
        r.links.last.drop(4401);
        a.elapse(const Duration(seconds: 1));
        expect(r.tokens.refreshes, [false, true]);
        expect(r.last()['id_token'], 'fresh');
        r.links.last.drop(4401);
        a.elapse(const Duration(seconds: 20));
        expect(r.socket.status.value, LinkStatus.refused);
        expect(r.links.length, 2);
      });
    });

    test('4403 is final', () {
      _run((a, r) {
        r.links.last.drop(4403);
        a.elapse(const Duration(seconds: 20));
        expect(r.socket.status.value, LinkStatus.refused);
        expect(r.links.length, 1);
      });
    });

    test('closed ends it without cutting the last words', () {
      _run((a, r) {
        _ready(a, r);
        r.links.last.say('{"type":"closed"}');
        a.flushMicrotasks();
        r.links.last.drop(1000);
        a.elapse(const Duration(seconds: 20));
        expect(r.socket.status.value, LinkStatus.closed);
        expect(r.links.length, 1);
        expect(r.flushes, 0);
      });
    });

    test('an end pressed while offline is sent after reconnecting', () {
      _run((a, r) {
        _ready(a, r);
        r.links.last.drop(1006);
        a.flushMicrotasks();
        r.socket.endSession();
        a.elapse(const Duration(seconds: 1));
        _ready(a, r);
        expect(r.last(), {'type': 'end_session'});
      });
    });
  });

  group('controller', () {
    (SessionController, FakeAudio, StreamController<SessionDoc>, FakeSocket) make({Object? micError}) {
      final docs = StreamController<SessionDoc>.broadcast(sync: true);
      final audio = FakeAudio()..failStart = micError;
      final link = FakeSocket();
      final c = SessionController(
        sessionId: 's',
        role: 'seller',
        uri: Uri.parse('ws://g'),
        tokens: FakeTokens(),
        watch: () => docs.stream,
        audio: audio,
        connect: (_) => link,
      );
      return (c, audio, docs, link);
    }

    const confirming = SessionDoc(state: DealState.confirming, deal: Terms(dealId: 'd', version: 7));

    test('interrupted flushes the player; a drop keeps the card', () {
      fakeAsync((a) {
        final (c, audio, docs, link) = make();
        c.start();
        a.flushMicrotasks();
        docs.add(confirming);
        link.say('{"type":"ready"}');
        link.say(Uint8List(960));
        link.say('{"type":"interrupted"}');
        a.flushMicrotasks();
        expect(audio.log, ['start', 'play 960', 'flush']);
        link.drop(1006);
        a.flushMicrotasks();
        expect(c.doc?.deal?.version, 7);
        c.dispose();
        a.flushMicrotasks();
        expect(audio.log.last, 'stop');
      });
    });

    test('tap is offered only while that side still has to answer', () {
      fakeAsync((a) {
        final (c, _, docs, link) = make();
        c.start();
        a.flushMicrotasks();
        docs.add(confirming);
        expect(c.tapOffered('buyer'), false);
        link.say('{"type":"ready"}');
        link.say('{"type":"tap_fallback","party":"buyer"}');
        a.flushMicrotasks();
        expect(c.tapOffered('buyer'), true);
        expect(c.tapOffered('seller'), false);
        expect(c.tapConfirm('buyer', true), true);
        expect(jsonDecode(link.sent.last as String)['deal_version'], 7);
        docs.add(const SessionDoc(state: DealState.confirming, confirmed: {'buyer': true}));
        expect(c.tapOffered('buyer'), false);
        c.dispose();
        a.flushMicrotasks();
      });
    });

    test('the last words are heard before the audio is released', () {
      fakeAsync((a) {
        final (c, audio, _, link) = make();
        c.start();
        a.flushMicrotasks();
        link.say('{"type":"ready"}');
        link.say(Uint8List(48 * 2000)); // two seconds
        link.say('{"type":"closed"}');
        a.flushMicrotasks();
        a.elapse(const Duration(milliseconds: 1500));
        expect(audio.log, isNot(contains('stop')));
        a.elapse(const Duration(seconds: 2));
        expect(audio.log.last, 'stop');
        expect(audio.log, isNot(contains('flush')));
        c.dispose();
        a.flushMicrotasks();
      });
    });

    test('a refused microphone is reported, not thrown', () {
      fakeAsync((a) {
        final (c, _, _, _) = make(micError: MicDenied());
        c.start();
        a.flushMicrotasks();
        expect(c.mic, MicState.denied);
        c.dispose();
        a.flushMicrotasks();
      });
    });
  });

  group('rest', () {
    test('headers, path and body follow the protocol', () async {
      late http.Request got;
      final api = Api(
        'https://g/',
        FakeTokens(),
        client: MockClient((r) async {
          got = r;
          return http.Response('{"session_id":"s","join_code":"K7Q2","guest_link":"https://h/#/guest/t"}', 200);
        }),
      );
      final s = await api.createSession(
        businessId: 'b',
        mode: 'call',
        partyId: 'p',
        sellerLanguage: 'ml',
        buyerLanguage: 'hi',
      );
      expect(got.url.toString(), 'https://g/api/sessions');
      expect(got.headers['Authorization'], 'Bearer id');
      expect(got.headers['X-Firebase-AppCheck'], 'app');
      expect(jsonDecode(got.body), {
        'business_id': 'b',
        'mode': 'call',
        'party_id': 'p',
        'seller_language': 'ml',
        'buyer_language': 'hi',
      });
      expect(s.joinCode, 'K7Q2');
      expect(api.socketUri('s').toString(), 'wss://g/ws/session/s');
    });

    test('401 retries once with a fresh token', () async {
      final auth = <String?>[];
      final api = Api(
        'http://g',
        FakeTokens(check: null),
        client: MockClient((r) async {
          auth.add(r.headers['Authorization']);
          return auth.length == 1 ? http.Response('{"error":"x"}', 401) : http.Response('[]', 200);
        }),
      );
      expect(await api.parties('b'), isEmpty);
      expect(auth, ['Bearer id', 'Bearer fresh']);
      expect(api.socketUri('s').scheme, 'ws');
    });

    test('errors carry the code and message', () async {
      final api = Api(
        'https://g',
        FakeTokens(),
        client: MockClient((_) async => http.Response('{"error":"too_late","message":"Undo closed"}', 409)),
      );
      await expectLater(
        api.undo('b', 'd', 'r'),
        throwsA(isA<ApiError>().having((e) => e.code, 'code', 'too_late').having((e) => e.status, 'status', 409)),
      );
    });

    test('no network is its own error', () async {
      final api = Api('https://g', FakeTokens(), client: MockClient((_) async => throw http.ClientException('x')));
      await expectLater(api.me(), throwsA(isA<ApiError>().having((e) => e.offline, 'offline', true)));
    });

    test('a session document parses', () {
      final s = SessionDoc.fromJson('s', {
        'mode': 'counter',
        'state': 'NEEDS_APPROVAL',
        'seller': {'name': 'Suresh', 'language': 'ml-IN'},
        'buyer': {'name': 'Babu', 'language': 'hi'},
        'deal': {
          'deal_id': 'd', 'version': 2, 'item': 'Onion', 'quantity': 50.0, 'unit': 'kg',
          'rate_paise': 4200, 'total_paise': 210000, 'due_date': null,
          'low_confidence': ['rate_paise'], 'missing': ['due_date'],
        },
        'confirmed': {'seller': true, 'buyer': false},
        'approval': 'pending',
        'last_latency_ms': 900,
        'receipts': null,
      });
      expect(s.state, DealState.needsApproval);
      expect(s.seller.language, 'ml');
      expect(s.deal!.isLow('rate'), true);
      expect(s.deal!.isMissing('due'), true);
      expect(s.didConfirm('seller'), true);
      expect(s.receipts, isEmpty);
      expect(SessionDoc.fromJson('s', {}).deal, isNull);
    });
  });
}
