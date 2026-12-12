import 'package:cloud_firestore/cloud_firestore.dart';

/// Mints unique, human-readable shipment IDs like "BV-2026-000123".
///
/// The sequence is stored in a single counters/shipmentCounter document and
/// incremented inside a Firestore transaction so concurrent shipment
/// creation never collides. The sequence resets to 1 at the start of each
/// calendar year.
class ShipmentIdGenerator {
  ShipmentIdGenerator(this._firestore);

  final FirebaseFirestore _firestore;

  static const _counterDocPath = 'counters/shipmentCounter';

  Future<String> generate() {
    final counterRef = _firestore.doc(_counterDocPath);
    final year = DateTime.now().year;

    return _firestore.runTransaction<String>((transaction) async {
      final snapshot = await transaction.get(counterRef);
      final data = snapshot.data();

      final storedYear = data?['year'] as int?;
      final nextSeq = (storedYear == year) ? ((data?['seq'] as int? ?? 0) + 1) : 1;

      transaction.set(counterRef, {'year': year, 'seq': nextSeq});

      final paddedSeq = nextSeq.toString().padLeft(6, '0');
      return 'BV-$year-$paddedSeq';
    });
  }
}
