import 'dart:async';
import 'dart:typed_data';

import 'package:stream_channel/stream_channel.dart';
import 'package:vaakku/audio/audio_io.dart';
import 'package:vaakku/data/api.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

class FakeTokens implements Tokens {
  FakeTokens({this.check = 'app'});
  final String? check;
  final refreshes = <bool>[];

  @override
  Future<String?> idToken({bool refresh = false}) async {
    refreshes.add(refresh);
    return refresh ? 'fresh' : 'id';
  }

  @override
  Future<String?> appCheckToken() async => check;
}

class FakeSocket with StreamChannelMixin<dynamic> implements WebSocketChannel {
  FakeSocket({this.refuse = false});
  final bool refuse;
  final sent = <dynamic>[];
  final _in = StreamController<dynamic>();
  late final _sink = _FakeSink(this);

  @override
  int? closeCode;
  @override
  String? closeReason;
  @override
  String? get protocol => null;
  @override
  Future<void> get ready => refuse ? Future.error('refused') : Future.value();
  @override
  Stream<dynamic> get stream => _in.stream;
  @override
  WebSocketSink get sink => _sink;

  void say(dynamic m) => _in.add(m);
  void drop([int? code]) {
    closeCode = code;
    _in.close();
  }
}

class _FakeSink implements WebSocketSink {
  _FakeSink(this.s);
  final FakeSocket s;
  bool closed = false;

  @override
  void add(dynamic data) {
    if (closed) throw StateError('closed');
    s.sent.add(data);
  }

  @override
  void addError(Object error, [StackTrace? st]) {}
  @override
  Future<dynamic> addStream(Stream<dynamic> stream) => stream.forEach(add);
  @override
  Future<dynamic> close([int? code, String? reason]) async => closed = true;
  @override
  Future<dynamic> get done => Future.value();
}

class FakeAudio implements AudioIO {
  final mic = StreamController<Uint8List>.broadcast();
  final log = <String>[];
  Object? failStart;

  @override
  Stream<Uint8List> get frames => mic.stream;
  @override
  Future<void> start() async {
    if (failStart != null) throw failStart!;
    log.add('start');
  }

  @override
  void play(Uint8List b) => log.add('play ${b.length}');
  @override
  void flush() => log.add('flush');
  @override
  Future<void> stop() async => log.add('stop');
  @override
  Future<void> setSpeaker(bool on) async => log.add('speaker $on');
}
