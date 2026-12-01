import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'audio_io.dart';
import 'framing.dart';

AudioIO create() => WebAudioIO();

class _WorkletSink implements PcmSink {
  _WorkletSink(this._port);
  final web.MessagePort _port;

  // A private copy, so the buffer starts at the first sample.
  @override
  void write(Uint8List pcm16) => _port.postMessage(Uint8List.fromList(pcm16).buffer.toJS);

  @override
  void flush() => _port.postMessage('flush'.toJS);
}

class WebAudioIO implements AudioIO {
  final _frames = StreamController<Uint8List>.broadcast();
  final _player = PcmPlayer();
  web.AudioContext? _ctx;
  web.MediaStream? _mic;
  web.AudioWorkletNode? _capture, _play;
  JSFunction? _resume;

  @override
  Stream<Uint8List> get frames => _frames.stream;

  @override
  Future<void> start() async {
    if (_ctx != null) return;
    final ctx = web.AudioContext(web.AudioContextOptions(latencyHint: 'interactive'.toJS));
    _ctx = ctx;
    try {
      // Not awaited: before a user gesture this promise stays pending.
      ctx.resume();
      final web.MediaStream mic;
      try {
        mic = await web.window.navigator.mediaDevices
            .getUserMedia(
              web.MediaStreamConstraints(
                audio: web.MediaTrackConstraints(
                  echoCancellation: true.toJS,
                  noiseSuppression: true.toJS,
                  autoGainControl: true.toJS,
                  channelCount: 1.toJS,
                ),
              ),
            )
            .toDart;
      } catch (_) {
        throw MicDenied();
      }
      if (_ctx != ctx) return _endTracks(mic);
      _mic = mic;
      await ctx.audioWorklet.addModule('audio/vaakku_worklet.js').toDart;
      if (_ctx != ctx) return;
      final capture = web.AudioWorkletNode(
        ctx,
        'vaakku-capture',
        web.AudioWorkletNodeOptions(
          numberOfInputs: 1,
          numberOfOutputs: 1,
          channelCount: 1,
          channelCountMode: 'explicit',
        ),
      );
      capture.port.onmessage = ((web.MessageEvent e) {
        _frames.add((e.data as JSArrayBuffer).toDart.asUint8List());
      }).toJS;
      // Connected so the browser keeps pulling it; its output is silence.
      ctx.createMediaStreamSource(mic).connect(capture);
      capture.connect(ctx.destination);
      final play = web.AudioWorkletNode(
        ctx,
        'vaakku-playback',
        web.AudioWorkletNodeOptions(
          numberOfInputs: 0,
          numberOfOutputs: 1,
          outputChannelCount: [1.toJS].toJS,
        ),
      );
      play.connect(ctx.destination);
      _capture = capture;
      _play = play;
      _player.attach(_WorkletSink(play.port));
      // Browsers may suspend the context until a touch; wake it on the next one.
      _resume = ((web.Event _) {
        if (ctx.state == 'suspended') ctx.resume();
      }).toJS;
      web.document.addEventListener('pointerdown', _resume);
    } catch (_) {
      await stop();
      rethrow;
    }
  }

  void _endTracks(web.MediaStream m) {
    for (final t in m.getTracks().toDart) {
      t.stop();
    }
  }

  @override
  void play(Uint8List bytes) => _player.play(bytes);

  @override
  void flush() => _player.flush();

  @override
  Future<void> stop() async {
    _player.detach();
    _capture?.port.postMessage('stop'.toJS);
    _play?.port.postMessage('stop'.toJS);
    _capture = _play = null;
    if (_resume != null) web.document.removeEventListener('pointerdown', _resume);
    _resume = null;
    final mic = _mic;
    _mic = null;
    if (mic != null) _endTracks(mic);
    final ctx = _ctx;
    _ctx = null;
    if (ctx != null && ctx.state != 'closed') await ctx.close().toDart;
  }

  /// Browsers pick the output device themselves.
  @override
  Future<void> setSpeaker(bool on) async {}
}
