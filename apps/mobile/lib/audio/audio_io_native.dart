import 'dart:async';

import 'package:flutter/services.dart';
import 'package:record/record.dart';

import 'audio_io.dart';
import 'framing.dart';

AudioIO create() => AndroidAudioIO();

class _TrackSink implements PcmSink {
  _TrackSink(this._ch);
  final MethodChannel _ch;

  Future<void> _send(String method, [Object? arg]) async {
    try {
      await _ch.invokeMethod<void>(method, arg);
    } on PlatformException {
      // The track was released meanwhile.
    }
  }

  // Channel messages keep their order, so a flush cannot overtake a write.
  @override
  void write(Uint8List pcm16) => unawaited(_send('play', pcm16));
  @override
  void flush() => unawaited(_send('flush'));
}

class AndroidAudioIO implements AudioIO {
  static const _channel = MethodChannel('vaakku/audio');
  final _frames = StreamController<Uint8List>.broadcast();
  final _player = PcmPlayer();
  final _chunker = FrameChunker();
  AudioRecorder? _rec;
  StreamSubscription<Uint8List>? _sub;

  @override
  Stream<Uint8List> get frames => _frames.stream;

  @override
  Future<void> start() async {
    if (_rec != null) return;
    final rec = _rec = AudioRecorder();
    try {
      if (!await rec.hasPermission()) throw MicDenied();
      if (_rec != rec) return; // stopped while the permission prompt was open
      // Sets MODE_IN_COMMUNICATION and the speaker before the mic opens, so the
      // echo canceller attaches to the right route.
      await _channel.invokeMethod<void>('start', {'rate': playbackRate, 'speaker': true});
      _player.attach(_TrackSink(_channel));
      _chunker.reset();
      final mic = await rec.startStream(
        const RecordConfig(
          encoder: AudioEncoder.pcm16bits,
          sampleRate: captureRate,
          numChannels: 1,
          echoCancel: true,
          noiseSuppress: true,
          autoGain: true,
          audioInterruption: AudioInterruptionMode.none,
          audioRouteChange: AudioRouteChangeMode.follow,
          streamBufferSize: frameBytes,
          androidConfig: AndroidRecordConfig(
            audioSource: AndroidAudioSource.voiceCommunication,
            manageBluetooth: false,
          ),
        ),
      );
      _sub = mic.listen((c) => _chunker.add(c).forEach(_frames.add));
    } catch (_) {
      await stop();
      rethrow;
    }
  }

  @override
  void play(Uint8List bytes) => _player.play(bytes);

  @override
  void flush() => _player.flush();

  @override
  Future<void> stop() async {
    final rec = _rec;
    if (rec == null) return;
    _rec = null;
    _player.detach();
    unawaited(_sub?.cancel());
    _sub = null;
    try {
      await rec.stop();
      await rec.dispose();
    } finally {
      await _channel.invokeMethod<void>('stop');
    }
  }

  @override
  Future<void> setSpeaker(bool on) => _channel.invokeMethod<void>('speaker', on);
}
