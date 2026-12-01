typedef Json = Map<String, dynamic>;

int? _int(Object? v) => v is num ? v.round() : (v is String ? num.tryParse(v)?.round() : null);
String? _str(Object? v) => v == null || '$v'.isEmpty ? null : '$v';
Json _map(Object? v) => v is Map ? v.map((k, x) => MapEntry('$k', x)) : {};
List<String> _list(Object? v) => v is List ? [for (final x in v) '$x'] : const [];

/// Firestore Timestamp, ISO text or DateTime, without depending on Firestore here.
DateTime? parseTime(Object? v) {
  if (v is DateTime) return v;
  if (v is String) return DateTime.tryParse(v)?.toLocal();
  if (v == null) return null;
  try {
    return (v as dynamic).toDate() as DateTime;
  } catch (_) {
    return null;
  }
}

/// `ml-IN` and `ml` are the same language to the interface.
String langCode(Object? v, [String fallback = 'en']) {
  final c = '${v ?? ''}'.split(RegExp('[-_]')).first.toLowerCase();
  return const ['ml', 'hi', 'ta', 'en'].contains(c) ? c : fallback;
}

class Business {
  Business(this.id, this.name, this.role);
  factory Business.fromJson(Json j) => Business('${j['id']}', '${j['name'] ?? ''}', '${j['role'] ?? ''}');
  final String id, name, role;
  bool get isOwner => role == 'owner';
}

class Me {
  Me(this.id, this.name, this.language, this.businesses);
  factory Me.fromJson(Json j) {
    final u = _map(j['user']);
    return Me('${u['id']}', _str(u['display_name']) ?? '', langCode(u['language']), [
      for (final b in (j['businesses'] as List? ?? const [])) Business.fromJson(_map(b)),
    ]);
  }
  final String id, name, language;
  final List<Business> businesses;
}

class Party {
  Party(this.id, this.name, this.phone, this.language);
  factory Party.fromJson(Json j) =>
      Party('${j['id']}', '${j['display_name'] ?? ''}', '${j['phone'] ?? ''}', langCode(j['language']));
  final String id, name, phone, language;
}

class SessionRef {
  SessionRef(this.id, {this.joinCode, this.guestLink, this.role});
  factory SessionRef.fromJson(Json j) => SessionRef(
    '${j['session_id']}',
    joinCode: _str(j['join_code']),
    guestLink: _str(j['guest_link']),
    role: _str(j['role']),
  );
  final String id;
  final String? joinCode, guestLink, role;
}

enum DealState {
  optIn('OPT_IN'),
  listening('LISTENING'),
  proposed('PROPOSED'),
  checked('CHECKED'),
  needsApproval('NEEDS_APPROVAL'),
  approved('APPROVED'),
  rejected('REJECTED'),
  readBack('READ_BACK'),
  confirming('CONFIRMING'),
  committed('COMMITTED'),
  reversed('REVERSED'),
  abandoned('ABANDONED');

  const DealState(this.wire);
  final String wire;

  static DealState parse(Object? v) =>
      values.firstWhere((s) => s.wire == '$v'.toUpperCase(), orElse: () => DealState.listening);

  bool get isOver => this == committed || this == reversed || this == abandoned;
}

class Terms {
  const Terms({
    this.dealId,
    this.version = 0,
    this.item,
    this.quantity,
    this.unit,
    this.ratePaise,
    this.totalPaise,
    this.dueDate,
    this.lowConfidence = const [],
    this.missing = const [],
  });

  factory Terms.fromJson(Json j) => Terms(
    dealId: _str(j['deal_id']) ?? _str(j['id']),
    version: _int(j['version']) ?? 0,
    item: _str(j['item']),
    quantity: j['quantity'] is num ? j['quantity'] as num : num.tryParse('${j['quantity']}'),
    unit: _str(j['unit']),
    ratePaise: _int(j['rate_paise']),
    totalPaise: _int(j['total_paise']),
    dueDate: _str(j['due_date']),
    lowConfidence: _list(j['low_confidence']),
    missing: _list(j['missing']),
  );

  final String? dealId, item, unit, dueDate;
  final int version;
  final num? quantity;
  final int? ratePaise, totalPaise;
  final List<String> lowConfidence, missing;

  bool _in(List<String> l, String f) => l.contains(f) || l.contains('${f}_paise') || l.contains('${f}_date');
  bool isMissing(String field) => _in(missing, field);
  bool isLow(String field) =>
      _in(lowConfidence, field) || (field == 'item' && _in(lowConfidence, 'item_id'));
}

class Side {
  const Side(this.name, this.language);
  factory Side.fromJson(Json j) => Side(_str(j['name']) ?? '', langCode(j['language']));
  final String name, language;
}

class SessionDoc {
  const SessionDoc({
    this.id = '',
    this.mode = 'counter',
    this.state = DealState.optIn,
    this.seller = const Side('', 'en'),
    this.buyer = const Side('', 'en'),
    this.joinCode,
    this.deal,
    this.confirmed = const {},
    this.optIn = const {},
    this.approval,
    this.tapFallback = const {},
    this.agentSpeaking = false,
    this.latencyMs,
    this.receipts = const {},
  });

  factory SessionDoc.fromJson(String id, Json j) {
    Map<String, bool> flags(String k) => _map(j[k]).map((a, b) => MapEntry(a, b == true));
    final deal = _map(j['deal']);
    return SessionDoc(
      id: id,
      mode: _str(j['mode']) ?? 'counter',
      state: DealState.parse(j['state']),
      seller: Side.fromJson(_map(j['seller'])),
      buyer: Side.fromJson(_map(j['buyer'])),
      joinCode: _str(j['join_code']),
      deal: deal.isEmpty ? null : Terms.fromJson(deal),
      confirmed: flags('confirmed'),
      optIn: flags('opt_in'),
      approval: _str(j['approval']),
      tapFallback: flags('tap_fallback'),
      agentSpeaking: j['agent_speaking'] == true,
      latencyMs: _int(j['last_latency_ms']),
      receipts: {
        for (final e in _map(j['receipts']).entries)
          if (_str(e.value) != null) e.key: '${e.value}',
      },
    );
  }

  final String id, mode;
  final DealState state;
  final Side seller, buyer;
  final String? joinCode, approval;
  final Terms? deal;
  final Map<String, bool> confirmed, optIn, tapFallback;
  final Map<String, String> receipts;
  final bool agentSpeaking;
  final int? latencyMs;

  Side side(String party) => party == 'seller' ? seller : buyer;
  bool didConfirm(String party) => confirmed[party] ?? false;
}

class AgentAction {
  AgentAction(this.n, this.tool, this.status, this.latencyMs, this.summary);
  factory AgentAction.fromJson(Json j) => AgentAction(
    _int(j['n']) ?? 0,
    '${j['tool'] ?? ''}',
    '${j['status'] ?? ''}',
    _int(j['latency_ms']),
    _str(j['summary']) ?? '',
  );
  final int n;
  final String tool, status, summary;
  final int? latencyMs;
}

class Caption {
  Caption(this.n, this.speaker, this.forSide, this.text);
  factory Caption.fromJson(Json j) =>
      Caption(_int(j['n']) ?? 0, '${j['speaker'] ?? ''}', '${j['for'] ?? ''}', _str(j['text']) ?? '');
  final int n;
  final String speaker, forSide, text;
}

class Approval {
  Approval({
    required this.id,
    required this.party,
    this.item,
    this.quantity,
    this.unit,
    this.totalPaise,
    this.limitPaise,
    this.wouldReachPaise,
    this.reason = '',
    this.summary = '',
    this.status = 'pending',
    this.at,
  });
  factory Approval.fromJson(String id, Json j) => Approval(
    id: _str(j['id']) ?? id,
    // `party` may be a name or an object with one.
    party: j['party'] is Map ? '${_map(j['party'])['name'] ?? ''}' : '${j['party'] ?? ''}',
    item: _str(j['item']),
    quantity: j['quantity'] is num ? j['quantity'] as num : num.tryParse('${j['quantity']}'),
    unit: _str(j['unit']),
    totalPaise: _int(j['total_paise']),
    limitPaise: _int(j['limit_paise']),
    wouldReachPaise: _int(j['would_reach_paise']),
    reason: _str(j['reason']) ?? '',
    summary: _str(j['summary']) ?? '',
    status: _str(j['status']) ?? 'pending',
    at: parseTime(j['at']),
  );
  final String id, party, reason, summary, status;
  final String? item, unit;
  final num? quantity;
  final int? totalPaise, limitPaise, wouldReachPaise;
  final DateTime? at;

  bool get overLimit => limitPaise != null && wouldReachPaise != null && wouldReachPaise! > limitPaise!;
}

class DealSummary {
  DealSummary(this.id, this.terms, this.state, this.sellerName, this.buyerName, this.canUndo);
  factory DealSummary.fromJson(Json j) => DealSummary(
    '${j['id']}',
    Terms.fromJson(j),
    DealState.parse(j['state']),
    _str(j['seller_name']) ?? '',
    _str(j['buyer_name']) ?? '',
    j['can_undo'] == true,
  );
  final String id, sellerName, buyerName;
  final Terms terms;
  final DealState state;
  final bool canUndo;
}

class Confirmation {
  Confirmation(this.party, this.method, this.language, this.clipUrl);
  factory Confirmation.fromJson(Json j) =>
      Confirmation('${j['party']}', '${j['method']}', langCode(j['language']), _str(j['clip_url']));
  final String party, method, language;
  final String? clipUrl;
}

class JournalEntry {
  JournalEntry(this.id, this.kind, this.code, this.name, this.debit, this.credit);
  factory JournalEntry.fromJson(Json j) => JournalEntry(
    '${j['id']}',
    '${j['kind'] ?? ''}',
    '${j['code'] ?? ''}',
    '${j['name'] ?? ''}',
    _int(j['debit_paise']) ?? 0,
    _int(j['credit_paise']) ?? 0,
  );
  final String id, kind, code, name;
  final int debit, credit;
}

class DealDetail {
  DealDetail(this.deal, this.confirmations, this.entries, this.canUndo);
  factory DealDetail.fromJson(Json j) => DealDetail(
    DealSummary.fromJson(_map(j['deal'])),
    [for (final c in (j['confirmations'] as List? ?? const [])) Confirmation.fromJson(_map(c))],
    [for (final e in (j['entries'] as List? ?? const [])) JournalEntry.fromJson(_map(e))],
    j['can_undo'] == true,
  );
  final DealSummary deal;
  final List<Confirmation> confirmations;
  final List<JournalEntry> entries;
  final bool canUndo;
}
