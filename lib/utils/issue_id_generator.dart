import 'package:cloud_firestore/cloud_firestore.dart';

/// Mints unique issue IDs like "ISS-0001", the same way
/// ShipmentIdGenerator mints shipment IDs — a single counters/issueCounter
/// document incremented inside a Firestore transaction.
class IssueIdGenerator {
  IssueIdGenerator(this._firestore);

  final FirebaseFirestore _firestore;

  static const _counterDocPath = 'counters/issueCounter';

  Future<String> generate() {
    final counterRef = _firestore.doc(_counterDocPath);

    return _firestore.runTransaction<String>((transaction) async {
      final snapshot = await transaction.get(counterRef);
      final nextSeq = (snapshot.data()?['seq'] as int? ?? 0) + 1;

      transaction.set(counterRef, {'seq': nextSeq});

      final paddedSeq = nextSeq.toString().padLeft(4, '0');
      return 'ISS-$paddedSeq';
    });
  }
}
