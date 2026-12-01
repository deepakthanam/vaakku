import 'package:cloud_firestore/cloud_firestore.dart';

import 'models.dart';

/// Read-only Firestore views. Errors surface on the stream; callers keep the
/// last value they had, so a dropped connection never blanks the screen.
class Store {
  FirebaseFirestore get _db => FirebaseFirestore.instance;

  Stream<SessionDoc> session(String id) => _db
      .doc('sessions/$id')
      .snapshots()
      .where((d) => d.exists)
      .map((d) => SessionDoc.fromJson(d.id, d.data() ?? {}));

  Stream<List<AgentAction>> actions(String sessionId) => _db
      .collection('sessions/$sessionId/actions')
      .orderBy('n', descending: true)
      .limit(30)
      .snapshots()
      .map((q) => [for (final d in q.docs) AgentAction.fromJson(d.data())]);

  /// Newest first.
  Stream<List<Caption>> captions(String sessionId, String side) => _db
      .collection('sessions/$sessionId/captions')
      .where('for', whereIn: [side, 'both'])
      .orderBy('n', descending: true)
      .limit(4)
      .snapshots()
      .map((q) => [for (final d in q.docs) Caption.fromJson(d.data())]);

  Stream<List<Approval>> approvals(String businessId) => _db
      .collection('businesses/$businessId/approvals')
      .orderBy('at', descending: true)
      .limit(20)
      .snapshots()
      .map((q) => [for (final d in q.docs) Approval.fromJson(d.id, d.data())]);

  Stream<List<SessionDoc>> recentSessions(String uid) => _db
      .collection('sessions')
      .where('reader_uids', arrayContains: uid)
      .orderBy('updated_at', descending: true)
      .limit(5)
      .snapshots()
      .map((q) => [for (final d in q.docs) SessionDoc.fromJson(d.id, d.data())]);
}
