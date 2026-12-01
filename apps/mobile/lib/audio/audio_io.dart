import 'dart:typed_data';

import 'audio_io_native.dart' if (dart.library.js_interop) 'audio_io_web.dart' as impl;

class MicDenied implements Exception {}

/// Microphone in (PCM16 16 kHz, 100 ms frames) and agent voice out (PCM16 24 kHz).
abstract class AudioIO {
  factory AudioIO() => impl.create();

  /// Throws [MicDenied] when the user refuses the microphone.
  Future<void> start();
  Stream<Uint8List> get frames;
  void play(Uint8List bytes);

  /// Stops the sound now and drops everything queued.
  void flush();
  Future<void> stop();
  Future<void> setSpeaker(bool on);
}
