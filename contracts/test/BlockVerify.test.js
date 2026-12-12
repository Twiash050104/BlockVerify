const { expect } = require('chai');
const { ethers } = require('hardhat');
const { anyValue } = require('@nomicfoundation/hardhat-chai-matchers/withArgs');

const Role = { NONE: 0, MANUFACTURER: 1, HUB: 2, CUSTOMER: 3 };
const ShipmentStatus = {
  CREATED: 0,
  MANUFACTURER_VERIFIED: 1,
  SHIPPED: 2,
  RECEIVED_AT_HUB: 3,
  HUB_VERIFIED: 4,
  OUT_FOR_DELIVERY: 5,
  DELIVERED: 6,
  CUSTOMER_CONFIRMED: 7,
  COMPLETED: 8,
};
const IssueStatus = { OPEN: 0, UNDER_REVIEW: 1, RESOLVED: 2 };

const shipmentId = ethers.keccak256(ethers.toUtf8Bytes('BV-2026-000001'));
const issueId = ethers.keccak256(ethers.toUtf8Bytes('ISS-0001'));
const evidenceHash = ethers.keccak256(ethers.toUtf8Bytes('fake-image-bytes'));

async function deployRegistered() {
  const [owner, manufacturer, hub, customer, stranger] = await ethers.getSigners();

  const BlockVerify = await ethers.getContractFactory('BlockVerify');
  const contract = await BlockVerify.deploy();

  await contract.registerRoleAddress(manufacturer.address, Role.MANUFACTURER);
  await contract.registerRoleAddress(hub.address, Role.HUB);
  await contract.registerRoleAddress(customer.address, Role.CUSTOMER);

  return { contract, owner, manufacturer, hub, customer, stranger };
}

describe('BlockVerify', function () {
  describe('role registration', function () {
    it('only the owner can register a role address', async function () {
      const { contract, manufacturer, stranger } = await deployRegistered();
      await expect(
        contract.connect(stranger).registerRoleAddress(stranger.address, Role.HUB),
      ).to.be.revertedWithCustomError(contract, 'OwnableUnauthorizedAccount');

      expect(await contract.roleOf(manufacturer.address)).to.equal(Role.MANUFACTURER);
    });
  });

  describe('createShipment', function () {
    it('creates a shipment and emits ORDER_CREATED', async function () {
      const { contract, manufacturer, hub, customer } = await deployRegistered();

      await expect(contract.connect(manufacturer).createShipment(shipmentId, hub.address, customer.address))
        .to.emit(contract, 'ShipmentCreated')
        .withArgs(shipmentId, manufacturer.address, hub.address, customer.address, anyValue)
        .and.to.emit(contract, 'ShipmentEventRecorded')
        .withArgs(shipmentId, 'ORDER_CREATED', manufacturer.address, ethers.ZeroHash, anyValue);

      const shipment = await contract.getShipment(shipmentId);
      expect(shipment.status).to.equal(ShipmentStatus.CREATED);
      expect(shipment.exists).to.equal(true);
    });

    it('rejects a caller that is not a registered manufacturer', async function () {
      const { contract, hub, customer, stranger } = await deployRegistered();
      await expect(
        contract.connect(stranger).createShipment(shipmentId, hub.address, customer.address),
      ).to.be.revertedWith('BlockVerify: unauthorized role');
    });

    it('rejects hub/customer addresses that are not registered for that role', async function () {
      const { contract, manufacturer, customer, stranger } = await deployRegistered();
      await expect(
        contract.connect(manufacturer).createShipment(shipmentId, stranger.address, customer.address),
      ).to.be.revertedWith('BlockVerify: hub address not authorized');
    });

    it('rejects creating the same shipmentId twice', async function () {
      const { contract, manufacturer, hub, customer } = await deployRegistered();
      await contract.connect(manufacturer).createShipment(shipmentId, hub.address, customer.address);
      await expect(
        contract.connect(manufacturer).createShipment(shipmentId, hub.address, customer.address),
      ).to.be.revertedWith('BlockVerify: shipment already exists');
    });
  });

  describe('full happy-path lifecycle (brief section 33)', function () {
    it('CREATED -> SHIPPED -> OUT_FOR_DELIVERY -> COMPLETED', async function () {
      const { contract, manufacturer, hub, customer } = await deployRegistered();
      await contract.connect(manufacturer).createShipment(shipmentId, hub.address, customer.address);

      await expect(contract.connect(manufacturer).verifyManufacturer(shipmentId, evidenceHash))
        .to.emit(contract, 'ShipmentEventRecorded')
        .withArgs(shipmentId, 'MANUFACTURER_VERIFIED', manufacturer.address, evidenceHash, anyValue);
      expect((await contract.getShipment(shipmentId)).status).to.equal(ShipmentStatus.SHIPPED);

      await expect(contract.connect(hub).verifyAtHub(shipmentId, evidenceHash))
        .to.emit(contract, 'ShipmentEventRecorded')
        .withArgs(shipmentId, 'HUB_VERIFIED', hub.address, evidenceHash, anyValue);
      expect((await contract.getShipment(shipmentId)).status).to.equal(ShipmentStatus.OUT_FOR_DELIVERY);

      await expect(contract.connect(customer).customerConfirm(shipmentId, evidenceHash))
        .to.emit(contract, 'ShipmentEventRecorded')
        .withArgs(shipmentId, 'CUSTOMER_CONFIRMED', customer.address, evidenceHash, anyValue);
      expect((await contract.getShipment(shipmentId)).status).to.equal(ShipmentStatus.COMPLETED);
    });

    it('rejects skipping a stage, e.g. hub verifying before manufacturer does', async function () {
      const { contract, manufacturer, hub, customer } = await deployRegistered();
      await contract.connect(manufacturer).createShipment(shipmentId, hub.address, customer.address);

      await expect(contract.connect(hub).verifyAtHub(shipmentId, evidenceHash)).to.be.revertedWith(
        'BlockVerify: invalid shipment state',
      );
    });

    it('rejects a customer confirming twice', async function () {
      const { contract, manufacturer, hub, customer } = await deployRegistered();
      await contract.connect(manufacturer).createShipment(shipmentId, hub.address, customer.address);
      await contract.connect(manufacturer).verifyManufacturer(shipmentId, evidenceHash);
      await contract.connect(hub).verifyAtHub(shipmentId, evidenceHash);
      await contract.connect(customer).customerConfirm(shipmentId, evidenceHash);

      await expect(contract.connect(customer).customerConfirm(shipmentId, evidenceHash)).to.be.revertedWith(
        'BlockVerify: invalid shipment state',
      );
    });

    it('rejects a role acting outside its own function, e.g. customer calling verifyManufacturer', async function () {
      const { contract, manufacturer, hub, customer } = await deployRegistered();
      await contract.connect(manufacturer).createShipment(shipmentId, hub.address, customer.address);

      await expect(contract.connect(customer).verifyManufacturer(shipmentId, evidenceHash)).to.be.revertedWith(
        'BlockVerify: unauthorized role',
      );
    });
  });

  describe('fraud / issue lifecycle (brief section 34)', function () {
    it('lets the hub report a damaged-package issue after manufacturer verification', async function () {
      const { contract, manufacturer, hub, customer } = await deployRegistered();
      await contract.connect(manufacturer).createShipment(shipmentId, hub.address, customer.address);
      await contract.connect(manufacturer).verifyManufacturer(shipmentId, evidenceHash);

      await expect(contract.connect(hub).reportIssue(issueId, shipmentId, evidenceHash))
        .to.emit(contract, 'IssueReported')
        .withArgs(issueId, shipmentId, Role.HUB, evidenceHash, anyValue);

      const issue = await contract.getIssue(issueId);
      expect(issue.originStage).to.equal(Role.HUB);
      expect(issue.status).to.equal(IssueStatus.OPEN);

      // Shipment itself is untouched by the issue (brief section 21:
      // shipment status and issue status are tracked independently).
      expect((await contract.getShipment(shipmentId)).status).to.equal(ShipmentStatus.SHIPPED);
    });

    it('takes a reported issue through OPEN -> UNDER_REVIEW -> RESOLVED', async function () {
      const { contract, manufacturer, hub, customer } = await deployRegistered();
      await contract.connect(manufacturer).createShipment(shipmentId, hub.address, customer.address);
      await contract.connect(manufacturer).verifyManufacturer(shipmentId, evidenceHash);
      await contract.connect(hub).reportIssue(issueId, shipmentId, evidenceHash);

      await contract.connect(hub).updateIssueStatus(issueId, IssueStatus.UNDER_REVIEW);
      expect((await contract.getIssue(issueId)).status).to.equal(IssueStatus.UNDER_REVIEW);

      await expect(contract.connect(hub).resolveIssue(issueId))
        .to.emit(contract, 'IssueStatusChanged')
        .withArgs(issueId, IssueStatus.RESOLVED, hub.address, anyValue);
      expect((await contract.getIssue(issueId)).status).to.equal(IssueStatus.RESOLVED);
    });

    it('preserves issue ownership: only the origin stage may move its own issue (brief section 16)', async function () {
      const { contract, manufacturer, hub, customer } = await deployRegistered();
      await contract.connect(manufacturer).createShipment(shipmentId, hub.address, customer.address);
      await contract.connect(manufacturer).verifyManufacturer(shipmentId, evidenceHash);
      await contract.connect(hub).reportIssue(issueId, shipmentId, evidenceHash);

      await expect(
        contract.connect(customer).updateIssueStatus(issueId, IssueStatus.UNDER_REVIEW),
      ).to.be.revertedWith("BlockVerify: not this issue's owning stage");

      await expect(contract.connect(manufacturer).resolveIssue(issueId)).to.be.revertedWith(
        "BlockVerify: not this issue's owning stage",
      );
    });

    it('rejects a non-participant reporting an issue on a shipment they are not part of', async function () {
      const { contract, manufacturer, hub, customer, stranger } = await deployRegistered();
      await contract.registerRoleAddress(stranger.address, Role.CUSTOMER);
      await contract.connect(manufacturer).createShipment(shipmentId, hub.address, customer.address);

      await expect(
        contract.connect(stranger).reportIssue(issueId, shipmentId, evidenceHash),
      ).to.be.revertedWith('BlockVerify: not a participant on this shipment');
    });

    it('rejects resolving an already-resolved issue', async function () {
      const { contract, manufacturer, hub, customer } = await deployRegistered();
      await contract.connect(manufacturer).createShipment(shipmentId, hub.address, customer.address);
      await contract.connect(manufacturer).verifyManufacturer(shipmentId, evidenceHash);
      await contract.connect(hub).reportIssue(issueId, shipmentId, evidenceHash);
      await contract.connect(hub).resolveIssue(issueId);

      await expect(contract.connect(hub).resolveIssue(issueId)).to.be.revertedWith(
        'BlockVerify: issue already resolved',
      );
    });
  });
});
