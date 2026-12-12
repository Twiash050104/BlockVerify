import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/evidence_model.dart';
import '../models/shipment_event_model.dart';
import '../models/shipment_model.dart';

/// Firestore reads for shipments, plus the one client-side write allowed
/// on this collection group: evidence capture (see firestore.rules —
/// shipment/event docs themselves are Cloud-Functions-only writes).
class ShipmentService {
  ShipmentService({FirebaseFirestore? firestore}) : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _shipmentsRef => _firestore.collection('shipments');

  Stream<List<ShipmentModel>> streamForManufacturer(String uid) => _shipmentsRef
      .where('manufacturerId', isEqualTo: uid)
      .orderBy('createdAt', descending: true)
      .snapshots()
      .map((s) => s.docs.map(ShipmentModel.fromFirestore).toList());

  Stream<List<ShipmentModel>> streamForHub(String uid) => _shipmentsRef
      .where('hubId', isEqualTo: uid)
      .orderBy('createdAt', descending: true)
      .snapshots()
      .map((s) => s.docs.map(ShipmentModel.fromFirestore).toList());

  Stream<List<ShipmentModel>> streamForCustomer(String uid) => _shipmentsRef
      .where('customerId', isEqualTo: uid)
      .orderBy('createdAt', descending: true)
      .snapshots()
      .map((s) => s.docs.map(ShipmentModel.fromFirestore).toList());

  Stream<ShipmentModel?> streamShipment(String shipmentId) => _shipmentsRef
      .doc(shipmentId)
      .snapshots()
      .map((doc) => doc.exists ? ShipmentModel.fromFirestore(doc) : null);

  Future<ShipmentModel?> getShipment(String shipmentId) async {
    final doc = await _shipmentsRef.doc(shipmentId).get();
    return doc.exists ? ShipmentModel.fromFirestore(doc) : null;
  }

  Stream<List<ShipmentEventModel>> streamEvents(String shipmentId) => _shipmentsRef
      .doc(shipmentId)
      .collection('events')
      .orderBy('timestamp')
      .snapshots()
      .map((s) => s.docs.map(ShipmentEventModel.fromFirestore).toList());

  Stream<List<EvidenceModel>> streamEvidence(String shipmentId) => _shipmentsRef
      .doc(shipmentId)
      .collection('evidence')
      .orderBy('timestamp')
      .snapshots()
      .map((s) => s.docs.map(EvidenceModel.fromFirestore).toList());

  Future<EvidenceModel?> getEvidence(String shipmentId, String evidenceId) async {
    final doc = await _shipmentsRef.doc(shipmentId).collection('evidence').doc(evidenceId).get();
    return doc.exists ? EvidenceModel.fromFirestore(doc) : null;
  }

  /// Reserves an evidence document ID ahead of upload, so the Storage path
  /// (shipments/{id}/{stage}/{evidenceId}.jpg) and the Firestore doc can
  /// share it.
  String newEvidenceId(String shipmentId) =>
      _shipmentsRef.doc(shipmentId).collection('evidence').doc().id;

  Future<void> saveEvidence(String shipmentId, EvidenceModel evidence) => _shipmentsRef
      .doc(shipmentId)
      .collection('evidence')
      .doc(evidence.evidenceId)
      .set(evidence.toMap());
}
