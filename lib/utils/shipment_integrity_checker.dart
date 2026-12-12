import '../models/enums.dart';
import '../models/evidence_model.dart';
import '../models/shipment_event_model.dart';
import 'perceptual_hash.dart';

/// Deterministic, rule-based sanity checks over a shipment's own recorded
/// events (product feature #6 — "Rule-Based Exception / Missing-Step
/// Detection"). No AI/ML: every check here is a fixed, explainable
/// condition over data BlockVerify already has, looking for a shipment
/// whose current status implies an event that should exist but doesn't,
/// or whose events are internally inconsistent — which would indicate a
/// data-integrity problem (a partially-failed write, manual tampering with
/// Firestore, etc.) rather than a normal, healthy progression.
class ShipmentIntegrityChecker {
  ShipmentIntegrityChecker._();

  /// Which EventType must exist (CONFIRMED) once the shipment has reached
  /// or passed the given status.
  static const Map<ShipmentStatus, EventType> _requiredEventForStatus = {
    ShipmentStatus.shipped: EventType.manufacturerVerified,
    ShipmentStatus.outForDelivery: EventType.hubVerified,
    ShipmentStatus.completed: EventType.customerConfirmed,
  };

  /// The expected chronological order of on-chain events, used for the
  /// out-of-order check.
  static const List<EventType> _expectedOrder = [
    EventType.orderCreated,
    EventType.manufacturerVerified,
    EventType.shipped,
    EventType.hubReceived,
    EventType.hubVerified,
    EventType.delivered,
    EventType.customerConfirmed,
  ];

  /// The event type that actually carries the evidence photo for each
  /// physical handoff, in chain order — see writeShipmentEvent calls in
  /// functions/index.js. Deliberately NOT the "verified" events
  /// (MANUFACTURER_VERIFIED/HUB_VERIFIED), which don't carry their own
  /// evidenceId; the photo is attached to the receiving/confirming event.
  static const List<EventType> _evidenceCheckpoints = [
    EventType.manufacturerVerified,
    EventType.hubReceived,
    EventType.delivered,
  ];

  static List<String> check({
    required ShipmentStatus status,
    required List<ShipmentEventModel> events,
    List<EvidenceModel> evidence = const [],
  }) {
    final warnings = <String>[];

    // 1. Every event implied by the current status must actually exist and
    // be confirmed on-chain.
    for (final entry in _requiredEventForStatus.entries) {
      if (status.index < entry.key.index) continue;
      final exists = events.any((e) => e.eventType == entry.value && e.txStatus == TxStatus.confirmed);
      if (!exists) {
        warnings.add(
          'Expected ${_label(entry.value)} event not found, even though the shipment status is '
          '"${status.displayLabel}". This shipment\'s record may be incomplete.',
        );
      }
    }

    // 2. Any recorded event whose transaction never confirmed, while the
    // shipment nonetheless progressed further, is a data inconsistency.
    final unconfirmed = events.where((e) => e.txStatus == TxStatus.failed || e.txStatus == TxStatus.pending);
    for (final e in unconfirmed) {
      warnings.add(
        'The ${_label(e.eventType)} event is recorded as ${e.txStatus.storageValue} rather than confirmed on-chain.',
      );
    }

    // 3. Events should appear in the expected chronological stage order.
    ShipmentEventModel? previous;
    for (final type in _expectedOrder) {
      final event = events.where((e) => e.eventType == type && e.txStatus == TxStatus.confirmed).firstOrNull;
      if (event == null) continue;
      if (previous != null && event.timestamp.isBefore(previous.timestamp)) {
        warnings.add(
          '${_label(event.eventType)} is timestamped before ${_label(previous.eventType)}, '
          'which is out of the expected order.',
        );
      }
      previous = event;
    }

    // 4. Visual consistency between consecutive handoff photos — catches a
    // package physically swapped between stages, which SHA-256 tamper
    // detection alone cannot (a photo of a substituted item still hashes
    // and verifies fine on its own; see PerceptualHash's doc comment).
    EvidenceModel? previousEvidence;
    for (final eventType in _evidenceCheckpoints) {
      final event = events.where((e) => e.eventType == eventType && e.txStatus == TxStatus.confirmed).firstOrNull;
      if (event?.evidenceId == null) continue;
      final currentEvidence = evidence.where((e) => e.evidenceId == event!.evidenceId).firstOrNull;
      if (currentEvidence == null) continue;

      if (previousEvidence != null &&
          !PerceptualHash.isPlausiblySameItem(previousEvidence.perceptualHash, currentEvidence.perceptualHash)) {
        warnings.add(
          'The photo at "${_label(eventType)}" looks visually different from the previous stage\'s photo — '
          'the package may have been swapped. This is an automated visual check, not proof; review both photos '
          'yourself before concluding anything.',
        );
      }
      previousEvidence = currentEvidence;
    }

    return warnings;
  }

  static String _label(EventType type) {
    switch (type) {
      case EventType.orderCreated:
        return 'Order Created';
      case EventType.manufacturerVerified:
        return 'Manufacturer Verified';
      case EventType.shipped:
        return 'Shipped';
      case EventType.hubReceived:
        return 'Hub Received';
      case EventType.hubVerified:
        return 'Hub Verified';
      case EventType.delivered:
        return 'Delivered';
      case EventType.customerConfirmed:
        return 'Customer Confirmed';
      case EventType.issueReported:
        return 'Issue Reported';
      case EventType.issueUnderReview:
        return 'Issue Under Review';
      case EventType.issueResolved:
        return 'Issue Resolved';
    }
  }
}

extension _FirstOrNull<T> on Iterable<T> {
  T? get firstOrNull {
    final it = iterator;
    return it.moveNext() ? it.current : null;
  }
}
