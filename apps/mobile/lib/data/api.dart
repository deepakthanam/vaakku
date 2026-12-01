import 'dart:convert';

import 'package:http/http.dart' as http;

import 'models.dart';

class ApiError implements Exception {
  ApiError(this.status, this.code, this.message);
  final int status;
  final String code, message;

  /// Status 0: the gateway could not be reached.
  bool get offline => status == 0;
  @override
  String toString() => 'ApiError($status, $code, $message)';
}

abstract interface class Tokens {
  Future<String?> idToken({bool refresh = false});

  /// Null when App Check is off or failing; that never blocks a call.
  Future<String?> appCheckToken();
}

class Api {
  Api(this.baseUrl, this.tokens, {http.Client? client}) : _http = client ?? http.Client();

  final String baseUrl;
  final Tokens tokens;
  final http.Client _http;

  Uri _uri(String path, [Map<String, String>? q]) {
    final b = baseUrl.endsWith('/') ? baseUrl.substring(0, baseUrl.length - 1) : baseUrl;
    return Uri.parse('$b$path').replace(queryParameters: q);
  }

  Uri socketUri(String sessionId) {
    final u = _uri('/ws/session/${Uri.encodeComponent(sessionId)}');
    return u.replace(scheme: u.scheme == 'http' ? 'ws' : 'wss');
  }

  Future<dynamic> _call(String method, String path, {Json? body, Map<String, String>? query}) async {
    var refreshed = false;
    while (true) {
      final req = http.Request(method, _uri(path, query));
      final id = await tokens.idToken(refresh: refreshed);
      final check = await tokens.appCheckToken();
      if (id != null) req.headers['Authorization'] = 'Bearer $id';
      if (check != null) req.headers['X-Firebase-AppCheck'] = check;
      if (body != null) {
        req.headers['Content-Type'] = 'application/json';
        req.body = jsonEncode(body);
      }
      final http.Response res;
      try {
        res = await http.Response.fromStream(
          await _http.send(req),
        ).timeout(const Duration(seconds: 30));
      } catch (e) {
        throw ApiError(0, 'offline', '$e');
      }
      if (res.statusCode == 401 && !refreshed) {
        refreshed = true;
        continue;
      }
      dynamic data;
      try {
        data = jsonDecode(utf8.decode(res.bodyBytes));
      } catch (_) {}
      if (res.statusCode >= 200 && res.statusCode < 300) return data;
      final m = data is Map ? data : const {};
      throw ApiError(res.statusCode, '${m['error'] ?? res.statusCode}', '${m['message'] ?? ''}');
    }
  }

  Json _obj(dynamic d) => d is Map<String, dynamic> ? d : <String, dynamic>{};
  List<Json> _rows(dynamic d) => [
    for (final x in (d is List ? d : const [])) _obj(x),
  ];

  Future<Me> me() async => Me.fromJson(_obj(await _call('GET', '/api/me')));
  Future<void> registerFcm(String token) => _call('POST', '/api/me/fcm', body: {'token': token});
  Future<void> setLanguage(String l) => _call('POST', '/api/me/language', body: {'language': l});

  Future<List<Party>> parties(String businessId) async =>
      _rows(await _call('GET', '/api/parties', query: {'business_id': businessId})).map(Party.fromJson).toList();

  Future<SessionRef> createSession({
    required String businessId,
    required String mode,
    String? partyId,
    String? buyerName,
    String? buyerPhone,
    required String sellerLanguage,
    required String buyerLanguage,
  }) async => SessionRef.fromJson(
    _obj(
      await _call(
        'POST',
        '/api/sessions',
        body: {
          'business_id': businessId,
          'mode': mode,
          'party_id': ?partyId,
          'buyer_name': ?buyerName,
          'buyer_phone': ?buyerPhone,
          'seller_language': sellerLanguage,
          'buyer_language': buyerLanguage,
        },
      ),
    ),
  );

  Future<SessionRef> join({String? code, String? guestToken}) async => SessionRef.fromJson(
    _obj(await _call('POST', '/api/sessions/join', body: {'join_code': ?code, 'guest_token': ?guestToken})),
  );

  Future<List<DealSummary>> deals(String businessId) async =>
      _rows(await _call('GET', '/api/deals', query: {'business_id': businessId})).map(DealSummary.fromJson).toList();

  Future<DealDetail> deal(String businessId, String id) async => DealDetail.fromJson(
    _obj(await _call('GET', '/api/deals/${Uri.encodeComponent(id)}', query: {'business_id': businessId})),
  );

  Future<void> undo(String businessId, String id, String reason) => _call(
    'POST',
    '/api/deals/${Uri.encodeComponent(id)}/undo',
    body: {'business_id': businessId, 'reason': reason},
  );

  Future<void> decide(String approvalId, bool approve, {String? note}) => _call(
    'POST',
    '/api/approvals/${Uri.encodeComponent(approvalId)}/decide',
    body: {'decision': approve ? 'approved' : 'rejected', 'note': ?note},
  );

  Future<String> ask(String businessId, String question, String language) async =>
      '${_obj(await _call('POST', '/api/ledger/ask', body: {'business_id': businessId, 'question': question, 'language': language}))['answer'] ?? ''}';
}
