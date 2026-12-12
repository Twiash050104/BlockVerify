/// Shared enums for BlockVerify, matching the values used as Firestore
/// string fields and the equivalent enums in the BlockVerify.sol contract.
library;

enum UserRole { manufacturer, hub, customer }

extension UserRoleX on UserRole {
  String get storageValue => name;

  String get displayLabel {
    switch (this) {
      case UserRole.manufacturer:
        return 'Manufacturer';
      case UserRole.hub:
        return 'Hub';
      case UserRole.customer:
        return 'Customer';
    }
  }

  static UserRole fromStorage(String value) {
    return UserRole.values.firstWhere(
      (r) => r.storageValue == value,
      orElse: () => throw ArgumentError('Unknown UserRole: $value'),
    );
  }
}

/// Canonical shipment lifecycle state. See ARCHITECTURE.md section 6 for the
/// documented simplification of which actions advance which states.
enum ShipmentStatus {
  created,
  manufacturerVerified,
  shipped,
  receivedAtHub,
  hubVerified,
  outForDelivery,
  delivered,
  customerConfirmed,
  completed,
}

extension ShipmentStatusX on ShipmentStatus {
  String get storageValue {
    switch (this) {
      case ShipmentStatus.created:
        return 'CREATED';
      case ShipmentStatus.manufacturerVerified:
        return 'MANUFACTURER_VERIFIED';
      case ShipmentStatus.shipped:
        return 'SHIPPED';
      case ShipmentStatus.receivedAtHub:
        return 'RECEIVED_AT_HUB';
      case ShipmentStatus.hubVerified:
        return 'HUB_VERIFIED';
      case ShipmentStatus.outForDelivery:
        return 'OUT_FOR_DELIVERY';
      case ShipmentStatus.delivered:
        return 'DELIVERED';
      case ShipmentStatus.customerConfirmed:
        return 'CUSTOMER_CONFIRMED';
      case ShipmentStatus.completed:
        return 'COMPLETED';
    }
  }

  String get displayLabel {
    switch (this) {
      case ShipmentStatus.created:
        return 'Order Created';
      case ShipmentStatus.manufacturerVerified:
        return 'Packed & Verified';
      case ShipmentStatus.shipped:
        return 'Shipped by Manufacturer';
      case ShipmentStatus.receivedAtHub:
        return 'Received by Hub';
      case ShipmentStatus.hubVerified:
        return 'Verified by Hub';
      case ShipmentStatus.outForDelivery:
        return 'Out for Delivery';
      case ShipmentStatus.delivered:
        return 'Delivered';
      case ShipmentStatus.customerConfirmed:
        return 'Customer Confirmed';
      case ShipmentStatus.completed:
        return 'Completed';
    }
  }

  static ShipmentStatus fromStorage(String value) {
    return ShipmentStatus.values.firstWhere(
      (s) => s.storageValue == value,
      orElse: () => throw ArgumentError('Unknown ShipmentStatus: $value'),
    );
  }
}

/// Blockchain event types recorded per shipment. Mirrors the eventType
/// argument emitted by ShipmentEventRecorded in BlockVerify.sol.
enum EventType {
  orderCreated,
  manufacturerVerified,
  shipped,
  hubReceived,
  hubVerified,
  delivered,
  customerConfirmed,
  issueReported,
  issueUnderReview,
  issueResolved,
}

extension EventTypeX on EventType {
  String get storageValue {
    switch (this) {
      case EventType.orderCreated:
        return 'ORDER_CREATED';
      case EventType.manufacturerVerified:
        return 'MANUFACTURER_VERIFIED';
      case EventType.shipped:
        return 'SHIPPED';
      case EventType.hubReceived:
        return 'HUB_RECEIVED';
      case EventType.hubVerified:
        return 'HUB_VERIFIED';
      case EventType.delivered:
        return 'DELIVERED';
      case EventType.customerConfirmed:
        return 'CUSTOMER_CONFIRMED';
      case EventType.issueReported:
        return 'ISSUE_REPORTED';
      case EventType.issueUnderReview:
        return 'ISSUE_UNDER_REVIEW';
      case EventType.issueResolved:
        return 'ISSUE_RESOLVED';
    }
  }

  static EventType fromStorage(String value) {
    return EventType.values.firstWhere(
      (e) => e.storageValue == value,
      orElse: () => throw ArgumentError('Unknown EventType: $value'),
    );
  }
}

/// Status of the underlying blockchain transaction for an event, tracked
/// separately from the shipment/issue status itself.
enum TxStatus { none, pending, confirmed, failed }

extension TxStatusX on TxStatus {
  String get storageValue {
    switch (this) {
      case TxStatus.none:
        return 'NONE';
      case TxStatus.pending:
        return 'PENDING';
      case TxStatus.confirmed:
        return 'CONFIRMED';
      case TxStatus.failed:
        return 'FAILED';
    }
  }

  static TxStatus fromStorage(String? value) {
    if (value == null) return TxStatus.none;
    return TxStatus.values.firstWhere(
      (t) => t.storageValue == value,
      orElse: () => TxStatus.none,
    );
  }
}

enum IssueStatus { open, underReview, resolved }

extension IssueStatusX on IssueStatus {
  String get storageValue {
    switch (this) {
      case IssueStatus.open:
        return 'OPEN';
      case IssueStatus.underReview:
        return 'UNDER_REVIEW';
      case IssueStatus.resolved:
        return 'RESOLVED';
    }
  }

  String get displayLabel {
    switch (this) {
      case IssueStatus.open:
        return 'Open';
      case IssueStatus.underReview:
        return 'Under Review';
      case IssueStatus.resolved:
        return 'Resolved';
    }
  }

  static IssueStatus fromStorage(String value) {
    return IssueStatus.values.firstWhere(
      (s) => s.storageValue == value,
      orElse: () => throw ArgumentError('Unknown IssueStatus: $value'),
    );
  }
}

/// Which stage an issue originated at. Immutable once an issue is created,
/// and used to restrict who may transition its status (see brief section 16).
enum IssueOriginStage { manufacturer, hub, customer }

extension IssueOriginStageX on IssueOriginStage {
  String get storageValue {
    switch (this) {
      case IssueOriginStage.manufacturer:
        return 'MANUFACTURER';
      case IssueOriginStage.hub:
        return 'HUB';
      case IssueOriginStage.customer:
        return 'CUSTOMER';
    }
  }

  String get displayLabel {
    switch (this) {
      case IssueOriginStage.manufacturer:
        return 'Manufacturer';
      case IssueOriginStage.hub:
        return 'Hub';
      case IssueOriginStage.customer:
        return 'Customer';
    }
  }

  static IssueOriginStage fromStorage(String value) {
    return IssueOriginStage.values.firstWhere(
      (s) => s.storageValue == value,
      orElse: () => throw ArgumentError('Unknown IssueOriginStage: $value'),
    );
  }

  static IssueOriginStage fromUserRole(UserRole role) {
    switch (role) {
      case UserRole.manufacturer:
        return IssueOriginStage.manufacturer;
      case UserRole.hub:
        return IssueOriginStage.hub;
      case UserRole.customer:
        return IssueOriginStage.customer;
    }
  }
}

enum IssueType { damaged, tampered, wrongItem, missingItem, other }

extension IssueTypeX on IssueType {
  String get storageValue {
    switch (this) {
      case IssueType.damaged:
        return 'DAMAGED';
      case IssueType.tampered:
        return 'TAMPERED';
      case IssueType.wrongItem:
        return 'WRONG_ITEM';
      case IssueType.missingItem:
        return 'MISSING_ITEM';
      case IssueType.other:
        return 'OTHER';
    }
  }

  String get displayLabel {
    switch (this) {
      case IssueType.damaged:
        return 'Damaged Package';
      case IssueType.tampered:
        return 'Tampered Package';
      case IssueType.wrongItem:
        return 'Wrong Item';
      case IssueType.missingItem:
        return 'Missing Item';
      case IssueType.other:
        return 'Other';
    }
  }

  static IssueType fromStorage(String value) {
    return IssueType.values.firstWhere(
      (t) => t.storageValue == value,
      orElse: () => throw ArgumentError('Unknown IssueType: $value'),
    );
  }
}

/// Evidence capture stage — which actor/step captured the media.
enum EvidenceStage { manufacturer, hub, customer }

extension EvidenceStageX on EvidenceStage {
  String get storageValue => name;

  static EvidenceStage fromStorage(String value) {
    return EvidenceStage.values.firstWhere(
      (s) => s.storageValue == value,
      orElse: () => throw ArgumentError('Unknown EvidenceStage: $value'),
    );
  }
}
