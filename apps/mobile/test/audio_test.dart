import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:vaakku/audio/framing.dart';

class _Sink implements PcmSink {
  final log = <Object>[];
  @override
  void write(Uint8List b) => log.add(b.toList());
  @override
  void flush() => log.add('flush');
}

Uint8List b(List<int> l) => Uint8List.fromList(l);

void main() {
  group('framing', () {
    test('a frame is 100 ms of PCM16 mono at 16 kHz', () {
      expect(frameBytes, captureRate * 2 ~/ 10);
    });

    test('odd-sized chunks become exact frames with nothing lost or reordered', () {
      final c = FrameChunker();
      final src = Uint8List.fromList(List.generate(10000, (i) => i % 251));
      final out = <Uint8List>[];
      for (var i = 0, n = 1; i < src.length; i += n, n = n * 3 % 997 + 1) {
        out.addAll(c.add(src.sublist(i, (i + n).clamp(0, src.length))));
      }
      expect(out.map((f) => f.length), everyElement(3200));
      expect(out.length, 3);
      expect(out.expand((f) => f), src.take(9600));
      expect(c.pending, 400);
    });

    test('a large chunk yields several separate frames', () {
      final out = FrameChunker().add(Uint8List(6400)..[3200] = 7);
      expect(out.length, 2);
      expect(out[0][0], 0);
      expect(out[1][0], 7);
    });

    test('reset drops the part frame of an earlier recording', () {
      final c = FrameChunker(4)..add(b([1, 2, 3]));
      c.reset();
      expect(c.add(b([4, 5, 6, 7])), [
        [4, 5, 6, 7],
      ]);
    });
  });

  group('playback', () {
    test('plays in order', () {
      final s = _Sink();
      PcmPlayer()
        ..attach(s)
        ..play(b([1, 2]))
        ..play(b([3, 4]));
      expect(s.log, [
        [1, 2],
        [3, 4],
      ]);
    });

    test('a sample split over two messages is joined again', () {
      final s = _Sink();
      PcmPlayer()
        ..attach(s)
        ..play(b([1, 2, 3]))
        ..play(b([4, 5, 6]));
      expect(s.log, [
        [1, 2],
        [3, 4, 5, 6],
      ]);
    });

    test('flush reaches the sink before it returns', () {
      final s = _Sink();
      final p = PcmPlayer()
        ..attach(s)
        ..play(b([1, 2]));
      p.flush();
      expect(s.log.last, 'flush');
    });

    test('flush drops audio waiting for the sink and any half sample', () {
      final s = _Sink();
      final p = PcmPlayer()
        ..play(b([1, 2, 3]))
        ..flush();
      expect(p.waiting, 0);
      p.attach(s);
      p.play(b([9, 9]));
      expect(s.log, [
        [9, 9],
      ]);
    });

    test('audio that came before the sink is played once it is there', () {
      final s = _Sink();
      PcmPlayer()
        ..play(b([1, 2]))
        ..attach(s);
      expect(s.log, [
        [1, 2],
      ]);
    });
  });
}
