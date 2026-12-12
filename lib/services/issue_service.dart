import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/issue_model.dart';

/// Firestore reads for issues. All writes (report / update status /
/// resolve) go through BlockchainService's Cloud Functions calls, since
/// every issue transition is also a blockchain event — see firestore.rules.
class IssueService {
  IssueService({FirebaseFirestore? firestore}) : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _issuesRef => _firestore.collection('issues');

  /// Issues on one shipment, as seen by one of its participants.
  ///
  /// [participantField] must be whichever of 'manufacturerId' / 'hubId' /
  /// 'customerId' matches [participantUid] — both are required (not just
  /// shipmentId) because Firestore rejects a `list` query outright unless
  /// it can PROVE from the query's own filters alone that every possible
  /// result satisfies the security rule; a query filtered only by
  /// shipmentId can't be proven safe against a rule that checks
  /// manufacturerId/hubId/customerId, since nothing stops (as far as
  /// Firestore's rule engine can tell) a different shipment's issue from
  /// having the same shipmentId value. Adding the matching participant
  /// filter closes that gap. (No orderBy here deliberately — an
  /// equality-only compound query like this is auto-indexed by Firestore,
  /// so this needs no new composite index; results are sorted client-side
  /// instead, which is fine for the handful of issues one shipment has.)
  Stream<List<IssueModel>> streamForShipment({
    required String shipmentId,
    required String participantField,
    required String participantUid,
  }) => _issuesRef
      .where('shipmentId', isEqualTo: shipmentId)
      .where(participantField, isEqualTo: participantUid)
      .snapshots()
      .map((s) {
        final issues = s.docs.map(IssueModel.fromFirestore).toList();
        issues.sort((a, b) => b.createdAt.compareTo(a.createdAt));
        return issues;
      });

  /// Every issue visible to a manufacturer across all their shipments —
  /// regardless of which stage originated it, so they retain visibility
  /// even when they can't act on it (brief section 16: origin is shown,
  /// never hidden).
  Stream<List<IssueModel>> streamForManufacturer(String uid) => _issuesRef
      .where('manufacturerId', isEqualTo: uid)
      .orderBy('createdAt', descending: true)
      .snapshots()
      .map((s) => s.docs.map(IssueModel.fromFirestore).toList());

  Stream<List<IssueModel>> streamForHub(String uid) => _issuesRef
      .where('hubId', isEqualTo: uid)
      .orderBy('createdAt', descending: true)
      .snapshots()
      .map((s) => s.docs.map(IssueModel.fromFirestore).toList());

  Stream<List<IssueModel>> streamForCustomer(String uid) => _issuesRef
      .where('customerId', isEqualTo: uid)
      .orderBy('createdAt', descending: true)
      .snapshots()
      .map((s) => s.docs.map(IssueModel.fromFirestore).toList());

  Stream<IssueModel?> streamIssue(String issueId) =>
      _issuesRef.doc(issueId).snapshots().map((doc) => doc.exists ? IssueModel.fromFirestore(doc) : null);

  Stream<List<IssueStatusHistoryEntry>> streamStatusHistory(String issueId) => _issuesRef
      .doc(issueId)
      .collection('statusHistory')
      .orderBy('timestamp')
      .snapshots()
      .map((s) => s.docs.map(IssueStatusHistoryEntry.fromFirestore).toList());
}
