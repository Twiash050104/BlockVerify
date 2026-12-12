const { contractAs, roleWalletAddress, onChainId, submitTransaction } = require('./contract');
const { db, Timestamp, writeShipmentEvent } = require('./firestoreHelpers');

/// The single code path that creates a shipment — writes the on-chain
/// createShipment() transaction AND the Firestore doc together, so the two
/// can never drift apart (ARCHITECTURE.md section 5). Used by both the
/// manufacturer's manual "Create Shipment" flow (exports.createShipment)
/// and the e-commerce "placeOrder" flow — deliberately one implementation,
/// not two, per the "do not duplicate the shipment system" constraint.
async function createShipmentCore({
  shipmentId,
  productName,
  productDescription,
  quantity,
  orderReference,
  manufacturer,
  hub,
  customer,
  destinationHub,
}) {
  const contract = contractAs('manufacturer');
  const id = onChainId(shipmentId);

  const receipt = await submitTransaction(
    contract.createShipment(id, roleWalletAddress('hub'), roleWalletAddress('customer')),
  );

  await db()
    .collection('shipments')
    .doc(shipmentId)
    .set({
      productName,
      productDescription: productDescription ?? '',
      quantity,
      orderReference: orderReference ?? '',
      manufacturerId: manufacturer.uid,
      manufacturerName: manufacturer.name,
      hubId: hub.uid,
      hubName: hub.name,
      destinationHub: destinationHub ?? '',
      customerId: customer.uid,
      customerName: customer.name,
      status: 'CREATED',
      hasOpenIssue: false,
      onChainId: id,
      createdAt: Timestamp.now(),
      updatedAt: Timestamp.now(),
    });

  await writeShipmentEvent(shipmentId, {
    eventType: 'ORDER_CREATED',
    actor: { uid: manufacturer.uid, name: manufacturer.name, role: 'manufacturer' },
    txHash: receipt.hash,
  });

  return { shipmentId, onChainId: id, txHash: receipt.hash };
}

module.exports = { createShipmentCore };
