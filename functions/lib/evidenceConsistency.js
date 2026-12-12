const { db, Timestamp, HttpsError, mintIssueId } = require('./firestoreHelpers');
const { isPlausiblySameItem } = require('./perceptualHash');

/// Finds the evidence doc attached to a specific prior checkpoint event
/// (e.g. MANUFACTURER_VERIFIED) by following that event's own evidenceId —
/// not by guessing "whichever evidence doc has this stage," since a
/// shipment can have more than one evidence doc for the same stage (e.g.
/// an issue reported by that same role also captures a photo). Following
/// the event's evidenceId always finds the one real checkpoint photo.
async function getCheckpointEvidence(shipmentId, eventType) {
  const eventsSnap = await db()
    .collection('shipments')
    .doc(shipmentId)
    .collection('events')
    .where('eventType', '==', eventType)
    .where('txStatus', '==', 'CONFIRMED')
    .limit(1)
    .get();
  if (eventsSnap.empty) return null;

  const evidenceId = eventsSnap.docs[0].data().evidenceId;
  if (!evidenceId) return null;

  const doc = await db().collection('shipments').doc(shipmentId).collection('evidence').doc(evidenceId).get();
  return doc.exists ? { id: doc.id, ...doc.data() } : null;
}

/// The core fraud-detection gate (see PerceptualHash's doc comment for
/// why SHA-256 alone can't catch this): compares a newly-captured
/// checkpoint photo against the previous stage's photo. If they look
/// nothing alike, this:
///   1. Records an automated, customer-visible issue explaining what was
///      found — Firestore-only, deliberately not blockchain-anchored the
///      way a human-filed issue is, since this is a same-transaction
///      safety check rather than a separate reported event; a human can
///      still file a "real" on-chain issue afterward if warranted.
///   2. Throws, which the caller (verifyAtHub / customerConfirm) must let
///      propagate BEFORE submitting its own blockchain transaction — so a
///      mismatched handoff never advances the shipment's on-chain status
///      at all, not even to later be disputed.
///
/// No-op (returns normally, nothing recorded) when either photo has no
/// perceptual hash on file, or when they're plausibly the same item.
async function guardAgainstEvidenceMismatch({
  shipment,
  shipmentId,
  previousEvidence,
  newEvidence,
  originStage,
  previousStageLabel,
  currentStageLabel,
}) {
  if (!previousEvidence || !newEvidence) return;
  if (isPlausiblySameItem(previousEvidence.perceptualHash, newEvidence.perceptualHash)) return;

  const issueId = await mintIssueId();
  await db()
    .collection('issues')
    .doc(issueId)
    .set({
      shipmentId,
      originStage,
      manufacturerId: shipment.manufacturerId,
      hubId: shipment.hubId,
      customerId: shipment.customerId,
      reportedByUid: 'system',
      reportedByName: 'BlockVerify Automated Check',
      issueType: 'WRONG_ITEM',
      description:
        `Automated check: the photo captured at "${currentStageLabel}" does not visually match the photo ` +
        `from "${previousStageLabel}". The product may have been misplaced or swapped in transit. We are ` +
        'looking into this at the earliest and will update you as soon as it is resolved.',
      evidenceId: newEvidence.id,
      evidenceHash: newEvidence.sha256Hash ?? null,
      status: 'OPEN',
      resolutionNote: null,
      resolvedByUid: null,
      resolvedAt: null,
      createdAt: Timestamp.now(),
      updatedAt: Timestamp.now(),
    });

  await db().collection('shipments').doc(shipmentId).update({ hasOpenIssue: true });

  throw new HttpsError(
    'failed-precondition',
    `This photo doesn't visually match the evidence from the previous stage — the shipment can't proceed ` +
      `as "${currentStageLabel}" until this is resolved. We've automatically opened issue ${issueId} and ` +
      'notified the customer. If this was a photography mistake (bad lighting/angle), retake the photo and ' +
      'try again; if the product genuinely looks different, do not proceed — escalate to the manufacturer.',
  );
}

module.exports = { getCheckpointEvidence, guardAgainstEvidenceMismatch };
