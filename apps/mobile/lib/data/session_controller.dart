import 'dart:async';

import 'package:flutter/foundation.dart';

import '../audio/audio_io.dart';
import 'api.dart';
import 'models.dart';
import 'session_socket.dart';

enum MicState { starting, on, denied, failed }

/// One running deal: Firestore for what is shown, the socket for voice.
class SessionController extends ChangeNotifier {
  SessionController({
    required this.sessionId,
    required this.role,
    required Uri uri,
    required Tokens tokens,
    required this.watch,
    this.watchCaptions,
    AudioIO? audio,
    Connect? connect,
  }) : audio = audio ?? AudioIO() {
    socket = SessionSocket(
      uri: uri,
      role: role,
      tokens: tokens,
      onAudio: _play,
      onInterrupted: _flush,
      connect: connect,
    );
    socket.status.addListener(_statusChanged);
    socket.agentSpeaking.addListener(notifyListeners);
    socket.tapFallback.addListener(notifyListeners);
  }

  final String sessionId, role;
  final AudioIO audio;
  final Stream<SessionDoc> Function() watch;
  final Stream<List<Caption>> Function()? watchCaptions;
  late final SessionSocket socket;

  SessionDoc? doc;
  List<Caption> captions = const [];
  MicState mic = MicState.starting;
  bool speakerOn = true;
  bool _gone = false;
  Timer? _docRetry, _capRetry, _closeTimer;
  StreamSubscription<SessionDoc>? _docSub;
  StreamSubscription<List<Caption>>? _capSub;
  StreamSubscription<Uint8List>? _micSub;

  // When the audio received so far will have been heard (48 bytes per ms).
  DateTime _heardBy = DateTime(0);

  void _play(Uint8List b) {
    final now = DateTime.now();
    _heardBy = (_heardBy.isAfter(now) ? _heardBy : now).add(Duration(milliseconds: b.length ~/ 48));
    audio.play(b);
  }

  void _flush() {
    _heardBy = DateTime.now();
    audio.flush();
  }

  /// The side this device speaks for; a counter phone speaks for both.
  String get side => role == 'seller' ? 'seller' : 'buyer';
  bool get ended => socket.status.value == LinkStatus.closed || (doc?.state.isOver ?? false);

  Future<void> start() async {
    _watchDoc();
    _watchCaps();
    _micSub = audio.frames.listen(socket.sendFrame);
    unawaited(socket.open());
    await startMic();
  }

  Future<void> startMic() async {
    mic = MicState.starting;
    notifyListeners();
    try {
      await audio.start();
      mic = MicState.on;
    } on MicDenied {
      mic = MicState.denied;
    } catch (e) {
      debugPrint('mic: $e');
      mic = MicState.failed;
    }
    _changed();
  }

  void _watchDoc() {
    if (_gone) return;
    _docSub = watch().listen(
      (d) {
        doc = d;
        // A yes that arrived, or a new stage, retires the tap offer.
        socket.clearTapFallback([
          for (final p in ['seller', 'buyer'])
            if (d.didConfirm(p) || d.state != DealState.confirming) p,
        ]);
        if (d.state.isOver) _closeSoon();
        _changed();
      },
      // A rules refusal ends the stream; the last card stays and we try again.
      onError: (Object e) => _docRetry = Timer(const Duration(seconds: 2), _watchDoc),
      cancelOnError: true,
    );
  }

  void _watchCaps() {
    final w = watchCaptions;
    if (_gone || w == null) return;
    _capSub = w().listen(
      (c) {
        // Captions are deleted on close; keep the last ones on screen.
        if (c.isNotEmpty) captions = c;
        _changed();
      },
      onError: (Object e) => _capRetry = Timer(const Duration(seconds: 2), _watchCaps),
      cancelOnError: true,
    );
  }

  /// Lets the spoken receipt finish before the microphone is released.
  void _closeSoon() {
    _closeTimer ??= Timer(const Duration(seconds: 45), _release);
  }

  void _statusChanged() {
    final s = socket.status.value;
    if (s == LinkStatus.refused) unawaited(_release());
    if (s == LinkStatus.closed) {
      _closeTimer?.cancel();
      _closeTimer = Timer(_heardBy.difference(DateTime.now()) + const Duration(milliseconds: 400), _release);
    }
    _changed();
  }

  Future<void> _release() async {
    unawaited(_micSub?.cancel());
    _micSub = null;
    socket.dispose();
    try {
      await audio.stop();
    } catch (_) {}
  }

  /// Offered by the server over either channel, until that side has confirmed.
  bool tapOffered(String party) {
    final d = doc;
    if (d == null || d.state.isOver || d.didConfirm(party)) return false;
    return (d.tapFallback[party] ?? false) || socket.tapFallback.value.contains(party);
  }

  bool tapConfirm(String party, bool yes) {
    final v = doc?.deal?.version;
    return v != null && socket.tapConfirm(party, v, yes);
  }

  bool tapChange() => socket.tapChange();

  Future<void> setSpeaker(bool on) async {
    speakerOn = on;
    notifyListeners();
    try {
      await audio.setSpeaker(on);
    } catch (_) {}
  }

  void end() => socket.endSession();

  void _changed() {
    if (!_gone) notifyListeners();
  }

  @override
  void dispose() {
    _gone = true;
    _docRetry?.cancel();
    _capRetry?.cancel();
    _closeTimer?.cancel();
    unawaited(_docSub?.cancel());
    unawaited(_capSub?.cancel());
    socket.status.removeListener(_statusChanged);
    socket.agentSpeaking.removeListener(notifyListeners);
    socket.tapFallback.removeListener(notifyListeners);
    unawaited(_release());
    super.dispose();
  }
}
