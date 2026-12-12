const { getFirestore, FieldValue, Timestamp } = require('firebase-admin/firestore');
const { HttpsError } = require('firebase-functions/v2/https');

function db() {
  return getFirestore();
}

async function getUserProfile(uid) {
  const doc = await db().collection('users').doc(uid).get();
  if (!doc.exists) throw new HttpsError('failed-precondition', 'No profile found for this account.');
  return { uid, ...doc.data() };
}

/// Throws unless [caller]'s Firestore role matches [expectedRole] — the
/// server-side half of every role check (the contract enforces the other
/// half on-chain via roleOf[msg.sender]).
function requireRole(caller, expectedRole) {
  if (caller.role !== expectedRole) {
    throw new HttpsError('permission-denied', `Only a ${expectedRole} account may perform this action.`);
  }
}

async function getShipmentOrThrow(shipmentId) {
  const doc = await db().collection('shipments').doc(shipmentId).get();
  if (!doc.exists) throw new HttpsError('not-found', 'Shipment not found.');
  return { shipmentId, ...doc.data() };
}

async function getIssueOrThrow(issueId) {
  const doc = await db().collection('issues').doc(issueId).get();
  if (!doc.exists) throw new HttpsError('not-found', 'Issue not found.');
  return { issueId, ...doc.data() };
}

async function getEvidence(shipmentId, evidenceId) {
  if (!evidenceId) return null;
  const doc = await db().collection('shipments').doc(shipmentId).collection('evidence').doc(evidenceId).get();
  if (!doc.exists) throw new HttpsError('not-found', 'Evidence not found.');
  return doc.data();
}

/// Mirrors one blockchain event into shipments/{id}/events, matching the
/// ShipmentEventModel shape the Flutter app reads (models/shipment_event_model.dart).
async function writeShipmentEvent(shipmentId, { eventType, actor, evidenceId, evidenceHash, note, txHash }) {
  await db()
    .collection('shipments')
    .doc(shipmentId)
    .collection('events')
    .add({
      eventType,
      actorUid: actor.uid,
      actorName: actor.name,
      actorRole: actor.role,
      timestamp: Timestamp.now(),
      note: note ?? null,
      evidenceId: evidenceId ?? null,
      evidenceHash: evidenceHash ?? null,
      txHash,
      txStatus: 'CONFIRMED',
      blockExplorerUrl: `https://sepolia.etherscan.io/tx/${txHash}`,
    });
}

async function updateShipmentStatus(shipmentId, status) {
  await db().collection('shipments').doc(shipmentId).update({ status, updatedAt: Timestamp.now() });
}

/// Mints a sequential, human-readable ID like "ORD-2026-000123" from a
/// per-year counter document (counters/{counterDocId}) — shared by every
/// place that needs one (order IDs, server-minted shipment IDs), so the
/// numbering scheme only lives in one place.
async function mintSequentialId(counterDocId, prefix) {
  const year = new Date().getFullYear();
  const counterRef = db().doc(`counters/${counterDocId}`);
  return db().runTransaction(async (transaction) => {
    const snap = await transaction.get(counterRef);
    const data = snap.data();
    const nextSeq = data && data.year === year ? data.seq + 1 : 1;
    transaction.set(counterRef, { year, seq: nextSeq });
    return `${prefix}-${year}-${String(nextSeq).padStart(6, '0')}`;
  });
}

/// Mints an issue ID like "ISS-0001" from counters/issueCounter — matches
/// lib/utils/issue_id_generator.dart's scheme exactly (no year, 4-digit
/// counter only), since issues use a different, older numbering scheme
/// than orders/shipments.
async function mintIssueId() {
  const counterRef = db().doc('counters/issueCounter');
  return db().runTransaction(async (transaction) => {
    const snap = await transaction.get(counterRef);
    const nextSeq = (snap.data()?.seq ?? 0) + 1;
    transaction.set(counterRef, { seq: nextSeq });
    return `ISS-${String(nextSeq).padStart(4, '0')}`;
  });
}

/// Recomputes hasOpenIssue from the actual issues collection rather than
/// trusting a caller-supplied flag.
async function refreshHasOpenIssue(shipmentId) {
  const openIssues = await db()
    .collection('issues')
    .where('shipmentId', '==', shipmentId)
    .where('status', '!=', 'RESOLVED')
    .limit(1)
    .get();
  await db()
    .collection('shipments')
    .doc(shipmentId)
    .update({ hasOpenIssue: !openIssues.empty });
}

module.exports = {
  db,
  FieldValue,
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
  mintIssueId,
};
