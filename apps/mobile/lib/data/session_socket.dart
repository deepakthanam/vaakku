import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'api.dart';

enum LinkStatus { connecting, ready, retrying, closed, refused }

typedef Connect = WebSocketChannel Function(Uri uri);

/// The session WebSocket: authenticates, streams mic frames up, hands agent
/// audio and control messages down, and reconnects with backoff until the
/// session is closed. Frames captured while there is no link are dropped:
/// late speech must never be taken for a current answer.
class SessionSocket {
  SessionSocket({
    required this.uri,
    required this.role,
    required this.tokens,
    required this.onAudio,
    required this.onInterrupted,
    Connect? connect,
    Random? random,
  }) : _connect = connect ?? WebSocketChannel.connect,
       _random = random ?? Random();

  final Uri uri;
  final String role;
  final Tokens tokens;
  final void Function(Uint8List) onAudio;
  final void Function() onInterrupted;
  final Connect _connect;
  final Random _random;

  static const maxBackoff = Duration(seconds: 8);
  static const readyTimeout = Duration(seconds: 15);

  final status = ValueNotifier(LinkStatus.connecting);
  final agentSpeaking = ValueNotifier(false);
  final latencyMs = ValueNotifier<int?>(null);
  final tapFallback = ValueNotifier<Set<String>>({});

  /// The last error code the server sent, if any.
  final error = ValueNotifier<String?>(null);

  WebSocketChannel? _ch;
  Timer? _timer;
  int _attempt = 0;
  bool _stopped = false;
  bool _refreshToken = false;
  bool _endWanted = false;

  Future<void> open() async {
    if (_stopped) return;
    _timer?.cancel();
    WebSocketChannel? local;
    try {
      final id = await tokens.idToken(refresh: _refreshToken);
      final check = await tokens.appCheckToken();
      if (_stopped) return;
      final ch = local = _connect(uri);
      _ch = ch;
      ch.stream.listen(
        (m) => _ch == ch ? _receive(m) : null,
        onError: (Object _) => _lost(ch),
        onDone: () => _lost(ch),
      );
      await ch.ready.timeout(readyTimeout);
      if (_ch != ch) return;
      ch.sink.add(
        jsonEncode({'type': 'auth', 'id_token': id ?? '', 'app_check_token': check ?? '', 'role': role}),
      );
    } catch (_) {
      // onDone may have handled this link already.
      if (_ch == local) _lost(local);
      return;
    }
    // A link that never says "ready" is as good as lost.
    _timer = Timer(readyTimeout, () {
      if (status.value != LinkStatus.ready && _ch == local) _lost(local);
    });
  }

  void _receive(dynamic m) {
    if (m is! String) {
      if (m is List<int>) onAudio(m is Uint8List ? m : Uint8List.fromList(m));
      return;
    }
    final dynamic j;
    try {
      j = jsonDecode(m);
    } catch (_) {
      return;
    }
    if (j is! Map) return;
    switch (j['type']) {
      case 'ready':
        _timer?.cancel();
        _attempt = 0;
        _refreshToken = false;
        error.value = null;
        status.value = LinkStatus.ready;
        if (_endWanted) _send({'type': 'end_session'});
      case 'interrupted':
        onInterrupted();
      case 'agent_speaking':
        agentSpeaking.value = j['value'] == true;
      case 'latency':
        latencyMs.value = (j['ms'] as num?)?.round();
      case 'tap_fallback':
        tapFallback.value = {...tapFallback.value, '${j['party']}'};
      case 'error':
        error.value = '${j['code'] ?? 'error'}';
      case 'closed':
        _finish(LinkStatus.closed);
    }
  }

  void _lost(WebSocketChannel? ch) {
    if (_stopped || ch != _ch) return;
    final code = ch?.closeCode;
    _ch = null;
    _timer?.cancel();
    unawaited(ch?.sink.close().catchError((_) => null));
    onInterrupted();
    agentSpeaking.value = false;
    if (code == 4403 || (code == 4401 && _refreshToken)) return _finish(LinkStatus.refused);
    if (code == 4401) _refreshToken = true;
    status.value = LinkStatus.retrying;
    final base = min(maxBackoff.inMilliseconds, 500 * (1 << min(_attempt, 5)));
    _attempt++;
    _timer = Timer(Duration(milliseconds: base ~/ 2 + _random.nextInt(base ~/ 2 + 1)), open);
  }

  void _send(Map<String, Object?> m) => _ch?.sink.add(jsonEncode(m));

  bool get isReady => status.value == LinkStatus.ready;

  void sendFrame(Uint8List frame) {
    if (isReady) _ch?.sink.add(frame);
  }

  /// False when there is no link, so the caller can say so.
  bool tapConfirm(String party, int dealVersion, bool yes) {
    if (!isReady) return false;
    _send({'type': 'tap_confirm', 'party': party, 'deal_version': dealVersion, 'answer': yes ? 'yes' : 'no'});
    return true;
  }

  bool tapChange() {
    if (!isReady) return false;
    _send({'type': 'tap_change'});
    return true;
  }

  /// Sent on the next connection if the link is down right now.
  void endSession() {
    _endWanted = true;
    if (isReady) _send({'type': 'end_session'});
  }

  void clearTapFallback(Iterable<String> parties) {
    final next = tapFallback.value.difference(parties.toSet());
    if (next.length != tapFallback.value.length) tapFallback.value = next;
  }

  void _finish(LinkStatus s) {
    if (_stopped) return;
    _stopped = true;
    _timer?.cancel();
    final ch = _ch;
    _ch = null;
    unawaited(ch?.sink.close().catchError((_) => null));
    agentSpeaking.value = false;
    // After a normal close the last words already received are still played.
    if (s == LinkStatus.refused) onInterrupted();
    status.value = s;
  }

  void dispose() => _finish(LinkStatus.closed);
}
