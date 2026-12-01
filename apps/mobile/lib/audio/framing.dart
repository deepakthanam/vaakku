import 'dart:typed_data';

const captureRate = 16000;
const playbackRate = 24000;

/// 100 ms of PCM16 mono at 16 kHz.
const frameBytes = 3200;

/// Cuts arbitrary microphone chunks into frames of exactly [size] bytes.
class FrameChunker {
  FrameChunker([this.size = frameBytes]);

  final int size;
  late Uint8List _buf = Uint8List(size);
  int _n = 0;

  int get pending => _n;

  List<Uint8List> add(Uint8List chunk) {
    final out = <Uint8List>[];
    var i = 0;
    while (i < chunk.length) {
      final k = (size - _n < chunk.length - i) ? size - _n : chunk.length - i;
      _buf.setRange(_n, _n + k, chunk, i);
      _n += k;
      i += k;
      if (_n == size) {
        out.add(_buf);
        _buf = Uint8List(size);
        _n = 0;
      }
    }
    return out;
  }

  void reset() => _n = 0;
}

/// Where decoded audio goes: the Android AudioTrack or the web playback worklet.
abstract class PcmSink {
  void write(Uint8List pcm16);
  void flush();
}

/// Feeds the sink in order, keeping chunks on sample boundaries. Audio that
/// arrives before the sink is ready waits here; [flush] drops it as well.
class PcmPlayer {
  PcmSink? _sink;
  final List<Uint8List> _waiting = [];
  int? _oddByte;

  int get waiting => _waiting.length;

  void attach(PcmSink sink) {
    _sink = sink;
    _waiting.forEach(sink.write);
    _waiting.clear();
  }

  void detach() {
    flush();
    _sink = null;
  }

  void play(Uint8List bytes) {
    if (bytes.isEmpty) return;
    final builder = BytesBuilder();
    if (_oddByte != null) builder.addByte(_oddByte!);
    builder.add(bytes);
    var all = builder.takeBytes();
    _oddByte = all.length.isOdd ? all.last : null;
    if (_oddByte != null) all = all.sublist(0, all.length - 1);
    if (all.isEmpty) return;
    final sink = _sink;
    sink == null ? _waiting.add(all) : sink.write(all);
  }

  /// Synchronous: nothing queued before this call is heard after it.
  void flush() {
    _waiting.clear();
    _oddByte = null;
    _sink?.flush();
  }
}
