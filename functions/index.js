const { initializeApp } = require('firebase-admin/app');
const { onCall } = require('firebase-functions/v2/https');

initializeApp();

const { contractAs, onChainId, evidenceHashToBytes32, submitTransaction } = require('./lib/contract');
const {
  db,
  Timestamp,
  HttpsError,
  getUserProfile,
  requireRole,
  getShipmentOrThrow,
  getIssueOrThrow,
  getEvidence,
  writeShipmentEvent,
  updateShipmentStatus,
  refreshHasOpenIssue,
  mintSequentialId,
} = require('./lib/firestoreHelpers');
const { createShipmentCore } = require('./lib/shipmentCreation');
const { getCheckpointEvidence, guardAgainstEvidenceMismatch } = require('./lib/evidenceConsistency');

const RUNTIME_OPTS = { region: 'us-central1', timeoutSeconds: 60 };

// IssueStatus enum values, matching BlockVerify.sol exactly.
const ISSUE_STATUS_UNDER_REVIEW = 1;

/// Manufacturer creates a shipment: writes the Firestore doc AND calls the
/// on-chain createShipment() in the same operation, so the two can never
/// drift apart (ARCHITECTURE.md section 5).
exports.createShipment = onCall(RUNTIME_OPTS, async (request) => {
  if (!request.auth) throw new HttpsError('unauthenticated', 'Sign in required.');
  const caller = await getUserProfile(request.auth.uid);
  requireRole(caller, 'manufacturer');

  const { shipmentId, productName, productDescription, quantity, orderReference, hubId, customerId, destinationHub } =
    request.data;
  if (!shipmentId || !productName || !hubId || !customerId) {
    throw new HttpsError('invalid-argument', 'Missing required shipment fields.');
  }

  const existing = await db().collection('shipments').doc(shipmentId).get();
  if (existing.exists) throw new HttpsError('already-exists', 'That shipment ID already exists.');

  const [hub, customer] = await Promise.all([getUserProfile(hubId), getUserProfile(customerId)]);
  if (hub.role !== 'hub') throw new HttpsError('invalid-argument', 'Selected hub account is not a Hub role.');
  if (customer.role !== 'customer') {
    throw new HttpsError('invalid-argument', 'Selected customer account is not a Customer role.');
  }

  const result = await createShipmentCore({
    shipmentId,
    productName,
    productDescription,
    quantity,
    orderReference,
    manufacturer: caller,
    hub,
    customer,
    destinationHub,
  });

  // A manually-created shipment still needs an orders/{orderId} doc — the
  // customer's "Orders" tab reads only from that collection (OrderService.
  // streamForCustomer), not from shipments directly. Without this, a
  // shipment created here would exist on-chain and in Firestore but never
  // appear anywhere the customer actually looks for it. No price was ever
  // entered in this manual flow (unlike a real purchase via placeOrder),
  // so the monetary fields are honestly zero rather than invented.
  const orderId = await mintSequentialId('orderCounter', 'ORD');
  await db()
    .collection('orders')
    .doc(orderId)
    .set({
      customerId: customer.uid,
      customerName: customer.name,
      productId: '',
      productName,
      productImageUrl: null,
      quantity,
      unitPrice: 0,
      deliveryFee: 0,
      total: 0,
      shipmentId,
      manufacturerId: caller.uid,
      hubId: hub.uid,
      createdAt: Timestamp.now(),
    });

  return { ...result, orderId };
});

/// E-commerce order placement (product feature: Order → Shipment
/// integration). Reuses createShipmentCore — the exact same code path
/// exports.createShipment uses — so an order-generated shipment is
/// identical in every respect to a manually-created one; every existing
/// Manufacturer/Hub/Customer verification screen picks it up automatically.
///
/// Hub assignment is a documented simplification: the customer never
/// chooses a hub in a real checkout flow, so this assigns the first
/// registered Hub account. A real system would need warehouse/routing
/// logic, which is out of scope for this prototype (see ARCHITECTURE.md).
exports.placeOrder = onCall(RUNTIME_OPTS, async (request) => {
  if (!request.auth) throw new HttpsError('unauthenticated', 'Sign in required.');
  const customer = await getUserProfile(request.auth.uid);
  requireRole(customer, 'customer');

  const { productId, quantity } = request.data || {};
  if (!productId || !Number.isInteger(quantity) || quantity <= 0) {
    throw new HttpsError('invalid-argument', 'A product and a valid quantity are required.');
  }

  const productRef = db().collection('products').doc(productId);

  // Transactional stock check-and-decrement — avoids overselling if two
  // customers order the last few units at the same time. Returns the
  // pre-decrement product data directly (rather than re-reading it
  // afterward) so the rest of this function uses the exact snapshot the
  // transaction validated against, and so we don't pay for a redundant read.
  const product = await db().runTransaction(async (transaction) => {
    const productDoc = await transaction.get(productRef);
    if (!productDoc.exists) throw new HttpsError('not-found', 'Product not found.');
    const data = productDoc.data();
    if (data.stock < quantity) {
      throw new HttpsError('failed-precondition', `Only ${data.stock} left in stock.`);
    }
    transaction.update(productRef, { stock: data.stock - quantity });
    return data;
  });

  const [manufacturer, hubSnapshot] = await Promise.all([
    getUserProfile(product.manufacturerId),
    db().collection('users').where('role', '==', 'hub').limit(1).get(),
  ]);

  if (hubSnapshot.empty) {
    throw new HttpsError('failed-precondition', 'No hub is registered yet to fulfill this order.');
  }
  const hubDoc = hubSnapshot.docs[0];
  const hub = { uid: hubDoc.id, ...hubDoc.data() };

  // Mint the order ID from its own counter — independent of, but mirroring
  // the format of, the existing shipment counter (ARCHITECTURE.md: shipment
  // ID format itself is intentionally left unchanged).
  const orderId = await mintSequentialId('orderCounter', 'ORD');

  // Shipment IDs are minted the same way the manual flow does (via the
  // existing counters/shipmentCounter, incremented client-side normally —
  // here server-side, since this whole call is server-initiated).
  const shipmentId = await mintSequentialId('shipmentCounter', 'BV');

  const unitPrice = product.price;
  const deliveryFee = 0;
  const total = unitPrice * quantity + deliveryFee;

  const { txHash } = await createShipmentCore({
    shipmentId,
    productName: product.name,
    productDescription: product.description,
    quantity,
    orderReference: orderId,
    manufacturer,
    hub,
    customer,
    destinationHub: 'Nearest Hub',
  });

  await db()
    .collection('orders')
    .doc(orderId)
    .set({
      customerId: customer.uid,
      customerName: customer.name,
      productId,
      productName: product.name,
      productImageUrl: product.imageUrl ?? null,
      quantity,
      unitPrice,
      deliveryFee,
      total,
      shipmentId,
      manufacturerId: manufacturer.uid,
      hubId: hub.uid,
      createdAt: Timestamp.now(),
    });

  return { orderId, shipmentId, txHash };
});

/// Advances CREATED -> SHIPPED in one transaction, emitting both
/// MANUFACTURER_VERIFIED and SHIPPED (ARCHITECTURE.md section 6).
exports.verifyManufacturer = onCall(RUNTIME_OPTS, async (request) => {
  if (!request.auth) throw new HttpsError('unauthenticated', 'Sign in required.');
  const caller = await getUserProfile(request.auth.uid);
  requireRole(caller, 'manufacturer');

  const { shipmentId, evidenceId, note } = request.data;
  const shipment = await getShipmentOrThrow(shipmentId);
  if (shipment.manufacturerId !== caller.uid) {
    throw new HttpsError('permission-denied', 'Not this shipment\'s manufacturer.');
  }
  if (shipment.status !== 'CREATED') {
    throw new HttpsError('failed-precondition', 'This shipment has already been verified.');
  }

  const evidence = await getEvidence(shipmentId, evidenceId);
  const evidenceHash = evidenceHashToBytes32(evidence?.sha256Hash);

  const receipt = await submitTransaction(
    contractAs('manufacturer').verifyManufacturer(shipment.onChainId, evidenceHash),
  );

  await updateShipmentStatus(shipmentId, 'SHIPPED');

  const actor = { uid: caller.uid, name: caller.name, role: 'manufacturer' };
  await writeShipmentEvent(shipmentId, {
    eventType: 'MANUFACTURER_VERIFIED',
    actor,
    evidenceId,
    evidenceHash: evidence?.sha256Hash,
    note,
    txHash: receipt.hash,
  });
  await writeShipmentEvent(shipmentId, { eventType: 'SHIPPED', actor, txHash: receipt.hash });

  return { txHash: receipt.hash };
});

/// Advances SHIPPED -> OUT_FOR_DELIVERY, emitting HUB_RECEIVED and
/// HUB_VERIFIED.
exports.verifyAtHub = onCall(RUNTIME_OPTS, async (request) => {
  if (!request.auth) throw new HttpsError('unauthenticated', 'Sign in required.');
  const caller = await getUserProfile(request.auth.uid);
  requireRole(caller, 'hub');

  const { shipmentId, evidenceId, note } = request.data;
  const shipment = await getShipmentOrThrow(shipmentId);
  if (shipment.hubId !== caller.uid) {
    throw new HttpsError('permission-denied', 'Not this shipment\'s hub.');
  }
  if (shipment.status !== 'SHIPPED') {
    throw new HttpsError('failed-precondition', 'This shipment is not awaiting hub verification.');
  }

  const evidence = await getEvidence(shipmentId, evidenceId);
  const evidenceHash = evidenceHashToBytes32(evidence?.sha256Hash);

  // Fraud guard: does this photo visually match what the manufacturer
  // actually shipped? Blocks the transaction and auto-opens a
  // customer-visible issue if not — see evidenceConsistency.js.
  const manufacturerEvidence = await getCheckpointEvidence(shipmentId, 'MANUFACTURER_VERIFIED');
  await guardAgainstEvidenceMismatch({
    shipment,
    shipmentId,
    previousEvidence: manufacturerEvidence,
    newEvidence: evidence ? { id: evidenceId, ...evidence } : null,
    originStage: 'HUB',
    previousStageLabel: 'Packed & Verified (Manufacturer)',
    currentStageLabel: 'Received by Hub',
  });

  const receipt = await submitTransaction(
    contractAs('hub').verifyAtHub(shipment.onChainId, evidenceHash),
  );

  await updateShipmentStatus(shipmentId, 'OUT_FOR_DELIVERY');

  const actor = { uid: caller.uid, name: caller.name, role: 'hub' };
  await writeShipmentEvent(shipmentId, {
    eventType: 'HUB_RECEIVED',
    actor,
    evidenceId,
    evidenceHash: evidence?.sha256Hash,
    note,
    txHash: receipt.hash,
  });
  await writeShipmentEvent(shipmentId, { eventType: 'HUB_VERIFIED', actor, txHash: receipt.hash });

  return { txHash: receipt.hash };
});

/// Advances OUT_FOR_DELIVERY -> COMPLETED, emitting DELIVERED and
/// CUSTOMER_CONFIRMED.
exports.customerConfirm = onCall(RUNTIME_OPTS, async (request) => {
  if (!request.auth) throw new HttpsError('unauthenticated', 'Sign in required.');
  const caller = await getUserProfile(request.auth.uid);
  requireRole(caller, 'customer');

  const { shipmentId, evidenceId, note } = request.data;
  const shipment = await getShipmentOrThrow(shipmentId);
  if (shipment.customerId !== caller.uid) {
    throw new HttpsError('permission-denied', 'Not this shipment\'s customer.');
  }
  if (shipment.status !== 'OUT_FOR_DELIVERY') {
    throw new HttpsError('failed-precondition', 'This shipment is not out for delivery yet.');
  }

  const evidence = await getEvidence(shipmentId, evidenceId);
  const evidenceHash = evidenceHashToBytes32(evidence?.sha256Hash);

  // Fraud guard: does this delivery photo visually match what the hub
  // actually received? Same check as verifyAtHub, one stage later.
  const hubEvidence = await getCheckpointEvidence(shipmentId, 'HUB_RECEIVED');
  await guardAgainstEvidenceMismatch({
    shipment,
    shipmentId,
    previousEvidence: hubEvidence,
    newEvidence: evidence ? { id: evidenceId, ...evidence } : null,
    originStage: 'CUSTOMER',
    previousStageLabel: 'Received by Hub',
    currentStageLabel: 'Delivered',
  });

  const receipt = await submitTransaction(
    contractAs('customer').customerConfirm(shipment.onChainId, evidenceHash),
  );

  await updateShipmentStatus(shipmentId, 'COMPLETED');

  const actor = { uid: caller.uid, name: caller.name, role: 'customer' };
  await writeShipmentEvent(shipmentId, {
    eventType: 'DELIVERED',
    actor,
    evidenceId,
    evidenceHash: evidence?.sha256Hash,
    note,
    txHash: receipt.hash,
  });
  await writeShipmentEvent(shipmentId, { eventType: 'CUSTOMER_CONFIRMED', actor, txHash: receipt.hash });

  return { txHash: receipt.hash };
});

/// Any of the three roles may report an issue on a shipment they're a
/// participant on. originStage is always the CALLER's own role — never a
/// client-supplied value — which is what keeps issue origin trustworthy
/// (brief section 16).
exports.reportIssue = onCall(RUNTIME_OPTS, async (request) => {
  if (!request.auth) throw new HttpsError('unauthenticated', 'Sign in required.');
  const caller = await getUserProfile(request.auth.uid);

  const { issueId, shipmentId, issueType, description, evidenceId } = request.data;
  if (!issueId || !shipmentId || !issueType || !description) {
    throw new HttpsError('invalid-argument', 'Missing required issue fields.');
  }

  const shipment = await getShipmentOrThrow(shipmentId);
  const isParticipant = [shipment.manufacturerId, shipment.hubId, shipment.customerId].includes(caller.uid);
  if (!isParticipant) {
    throw new HttpsError('permission-denied', 'You are not a participant on this shipment.');
  }

  const existing = await db().collection('issues').doc(issueId).get();
  if (existing.exists) throw new HttpsError('already-exists', 'That issue ID already exists.');

  const evidence = await getEvidence(shipmentId, evidenceId);
  const evidenceHash = evidenceHashToBytes32(evidence?.sha256Hash);

  const receipt = await submitTransaction(
    contractAs(caller.role).reportIssue(onChainId(issueId), shipment.onChainId, evidenceHash),
  );

  const originStage = caller.role.toUpperCase();

  await db()
    .collection('issues')
    .doc(issueId)
    .set({
      shipmentId,
      originStage,
      manufacturerId: shipment.manufacturerId,
      hubId: shipment.hubId,
      customerId: shipment.customerId,
      reportedByUid: caller.uid,
      reportedByName: caller.name,
      issueType,
      description,
      evidenceId: evidenceId ?? null,
      evidenceHash: evidence?.sha256Hash ?? null,
      status: 'OPEN',
      resolutionNote: null,
      resolvedByUid: null,
      resolvedAt: null,
      createdAt: Timestamp.now(),
      updatedAt: Timestamp.now(),
    });

  await refreshHasOpenIssue(shipmentId);

  await writeShipmentEvent(shipmentId, {
    eventType: 'ISSUE_REPORTED',
    actor: { uid: caller.uid, name: caller.name, role: caller.role },
    evidenceId,
    evidenceHash: evidence?.sha256Hash,
    note: description,
    txHash: receipt.hash,
  });

  return { issueId, txHash: receipt.hash };
});

/// OPEN -> UNDER_REVIEW. Restricted to the role that owns the issue.
exports.updateIssueStatus = onCall(RUNTIME_OPTS, async (request) => {
  if (!request.auth) throw new HttpsError('unauthenticated', 'Sign in required.');
  const caller = await getUserProfile(request.auth.uid);

  const { issueId } = request.data;
  const issue = await getIssueOrThrow(issueId);
  if (caller.role.toUpperCase() !== issue.originStage) {
    throw new HttpsError('permission-denied', "Only this issue's origin stage may update it.");
  }
  if (issue.status !== 'OPEN') {
    throw new HttpsError('failed-precondition', 'This issue is not open.');
  }

  const receipt = await submitTransaction(
    contractAs(caller.role).updateIssueStatus(onChainId(issueId), ISSUE_STATUS_UNDER_REVIEW),
  );

  await db().collection('issues').doc(issueId).update({ status: 'UNDER_REVIEW', updatedAt: Timestamp.now() });
  await db()
    .collection('issues')
    .doc(issueId)
    .collection('statusHistory')
    .add({
      status: 'UNDER_REVIEW',
      actorUid: caller.uid,
      actorName: caller.name,
      timestamp: Timestamp.now(),
      txHash: receipt.hash,
      txStatus: 'CONFIRMED',
    });

  await writeShipmentEvent(issue.shipmentId, {
    eventType: 'ISSUE_UNDER_REVIEW',
    actor: { uid: caller.uid, name: caller.name, role: caller.role },
    txHash: receipt.hash,
  });

  return { txHash: receipt.hash };
});

/// OPEN or UNDER_REVIEW -> RESOLVED. Same origin-stage restriction.
/// Public, unauthenticated verification lookup (product features #4 and
/// #5 — "Public Shipment Verification" and "Verification Record"). Callable
/// with no signed-in user at all: this is the one deliberate exception to
/// "every action requires a Firebase Auth session" elsewhere in this file,
/// intended to be reached by scanning a shipment's QR code.
///
/// Returns ONLY safe, non-sensitive fields — no names, emails, order
/// references, notes/descriptions, or issue details. Note for a real
/// production deployment: this endpoint has no App Check / rate limiting,
/// which is an accepted simplification for this academic prototype (see
/// ARCHITECTURE.md limitations) but would need hardening before public use
/// at scale.
exports.getPublicShipmentStatus = onCall(RUNTIME_OPTS, async (request) => {
  const { shipmentId } = request.data || {};
  if (!shipmentId || typeof shipmentId !== 'string') {
    throw new HttpsError('invalid-argument', 'A shipment ID is required.');
  }

  const shipmentDoc = await db().collection('shipments').doc(shipmentId).get();
  if (!shipmentDoc.exists) {
    throw new HttpsError('not-found', 'No shipment found with that ID.');
  }
  const shipment = shipmentDoc.data();

  const [eventsSnap, evidenceSnap] = await Promise.all([
    db().collection('shipments').doc(shipmentId).collection('events').get(),
    db().collection('shipments').doc(shipmentId).collection('evidence').get(),
  ]);

  const events = eventsSnap.docs.map((d) => d.data());
  const evidence = evidenceSnap.docs.map((d) => ({ id: d.id, ...d.data() }));

  const hasConfirmedEvent = (type) => events.some((e) => e.eventType === type && e.txStatus === 'CONFIRMED');

  const manufacturerVerified = hasConfirmedEvent('MANUFACTURER_VERIFIED');
  const hubVerified = hasConfirmedEvent('HUB_VERIFIED');
  const deliveryConfirmed = hasConfirmedEvent('CUSTOMER_CONFIRMED');

  // Lightweight integrity check: does each evidence item's on-file hash
  // match the hash that was actually recorded on the matching confirmed
  // event? (A deeper, live on-chain recompute is available to authenticated
  // users in-app via EvidenceIntegrityScreen; this public summary trades
  // that cost for a cheap, still-meaningful consistency check suitable for
  // an unauthenticated endpoint.)
  let evidenceIntegrity = null;
  if (evidence.length > 0) {
    evidenceIntegrity = evidence.every((ev) => {
      const matchingEvent = events.find((e) => e.evidenceId === ev.id);
      return matchingEvent && matchingEvent.evidenceHash === ev.sha256Hash;
    });
  }

  const blockchainEventCount = events.filter((e) => e.txStatus === 'CONFIRMED').length;
  const blockchainAuditVerified = blockchainEventCount > 0 && events.every((e) => e.txStatus === 'CONFIRMED');

  // The real on-chain transaction behind the shipment's current status —
  // used by the app to detect a scanned QR label that no longer matches
  // this shipment's checkpoint (see lib/utils/qr_fingerprint.dart).
  const confirmedEvents = events
    .filter((e) => e.txStatus === 'CONFIRMED' && e.txHash)
    .sort((a, b) => (a.timestamp?.toMillis?.() ?? 0) - (b.timestamp?.toMillis?.() ?? 0));
  const latestConfirmedTxHash = confirmedEvents.length > 0 ? confirmedEvents[confirmedEvents.length - 1].txHash : null;

  return {
    shipmentId,
    productName: shipment.productName ?? null,
    quantity: shipment.quantity ?? null,
    finalStatus: shipment.status,
    manufacturerVerified,
    hubVerified,
    deliveryConfirmed,
    evidenceIntegrity,
    evidenceCount: evidence.length,
    blockchainAuditVerified,
    blockchainEventCount,
    hasOpenIssue: shipment.hasOpenIssue ?? false,
    network: 'Ethereum Sepolia',
    contractAddress: process.env.CONTRACT_ADDRESS ?? null,
    latestConfirmedTxHash,
  };
});

exports.resolveIssue = onCall(RUNTIME_OPTS, async (request) => {
  if (!request.auth) throw new HttpsError('unauthenticated', 'Sign in required.');
  const caller = await getUserProfile(request.auth.uid);

  const { issueId, resolutionNote } = request.data;
  const issue = await getIssueOrThrow(issueId);
  if (caller.role.toUpperCase() !== issue.originStage) {
    throw new HttpsError('permission-denied', "Only this issue's origin stage may resolve it.");
  }
  if (issue.status === 'RESOLVED') {
    throw new HttpsError('failed-precondition', 'This issue is already resolved.');
  }

  const receipt = await submitTransaction(contractAs(caller.role).resolveIssue(onChainId(issueId)));

  await db()
    .collection('issues')
    .doc(issueId)
    .update({
      status: 'RESOLVED',
      resolutionNote: resolutionNote ?? null,
      resolvedByUid: caller.uid,
      resolvedAt: Timestamp.now(),
      updatedAt: Timestamp.now(),
    });
  await db()
    .collection('issues')
    .doc(issueId)
    .collection('statusHistory')
    .add({
      status: 'RESOLVED',
      actorUid: caller.uid,
      actorName: caller.name,
      timestamp: Timestamp.now(),
      txHash: receipt.hash,
      txStatus: 'CONFIRMED',
    });

  await refreshHasOpenIssue(issue.shipmentId);

  await writeShipmentEvent(issue.shipmentId, {
    eventType: 'ISSUE_RESOLVED',
    actor: { uid: caller.uid, name: caller.name, role: caller.role },
    note: resolutionNote,
    txHash: receipt.hash,
  });

  return { txHash: receipt.hash };
});
