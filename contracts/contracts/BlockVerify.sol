// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "@openzeppelin/contracts/access/Ownable.sol";

/// @title BlockVerify
/// @notice Immutable supply-chain audit trail for the BlockVerify college
/// prototype. Storage holds only the current state of each shipment/issue;
/// the actual append-only history is the sequence of ShipmentEventRecorded
/// logs, which is cheaper to write and independently queryable via
/// eth_getLogs — see ARCHITECTURE.md section 7 for the full rationale.
///
/// Every state-changing function is called by a Cloud Functions relayer
/// holding one of exactly three role wallets (Manufacturer / Hub /
/// Customer), never by an end user's own key — see ARCHITECTURE.md
/// section 1 ("Why a relayer instead of the app signing directly").
contract BlockVerify is Ownable {
    enum Role {
        NONE,
        MANUFACTURER,
        HUB,
        CUSTOMER
    }

    enum ShipmentStatus {
        CREATED,
        MANUFACTURER_VERIFIED,
        SHIPPED,
        RECEIVED_AT_HUB,
        HUB_VERIFIED,
        OUT_FOR_DELIVERY,
        DELIVERED,
        CUSTOMER_CONFIRMED,
        COMPLETED
    }

    enum IssueStatus {
        OPEN,
        UNDER_REVIEW,
        RESOLVED
    }

    struct Shipment {
        address manufacturer;
        address hub;
        address customer;
        ShipmentStatus status;
        uint256 createdAt;
        uint256 lastUpdated;
        bool exists;
    }

    struct Issue {
        bytes32 shipmentId;
        Role originStage;
        IssueStatus status;
        uint256 createdAt;
        bool exists;
    }

    mapping(address => Role) public roleOf;
    mapping(bytes32 => Shipment) public shipments;
    mapping(bytes32 => Issue) public issues;

    event RoleRegistered(address indexed account, Role role);

    event ShipmentCreated(
        bytes32 indexed shipmentId,
        address manufacturer,
        address hub,
        address customer,
        uint256 timestamp
    );

    /// The actual immutable audit trail. eventType mirrors EventType in the
    /// Flutter app (models/enums.dart) exactly, e.g. "MANUFACTURER_VERIFIED".
    event ShipmentEventRecorded(
        bytes32 indexed shipmentId,
        string eventType,
        address indexed actor,
        bytes32 evidenceHash,
        uint256 timestamp
    );

    event IssueReported(
        bytes32 indexed issueId,
        bytes32 indexed shipmentId,
        Role originStage,
        bytes32 evidenceHash,
        uint256 timestamp
    );

    event IssueStatusChanged(
        bytes32 indexed issueId,
        IssueStatus newStatus,
        address indexed actor,
        uint256 timestamp
    );

    constructor() Ownable(msg.sender) {}

    modifier onlyRole(Role r) {
        require(roleOf[msg.sender] == r, "BlockVerify: unauthorized role");
        _;
    }

    modifier shipmentExists(bytes32 shipmentId) {
        require(shipments[shipmentId].exists, "BlockVerify: shipment not found");
        _;
    }

    /// Owner-only setup call, made once per relayer wallet right after
    /// deployment (see contracts/scripts/registerRoles.js).
    function registerRoleAddress(address account, Role role) external onlyOwner {
        require(account != address(0), "BlockVerify: zero address");
        require(role != Role.NONE, "BlockVerify: invalid role");
        roleOf[account] = role;
        emit RoleRegistered(account, role);
    }

    function createShipment(bytes32 shipmentId, address hub, address customer)
        external
        onlyRole(Role.MANUFACTURER)
    {
        require(!shipments[shipmentId].exists, "BlockVerify: shipment already exists");
        require(roleOf[hub] == Role.HUB, "BlockVerify: hub address not authorized");
        require(roleOf[customer] == Role.CUSTOMER, "BlockVerify: customer address not authorized");

        shipments[shipmentId] = Shipment({
            manufacturer: msg.sender,
            hub: hub,
            customer: customer,
            status: ShipmentStatus.CREATED,
            createdAt: block.timestamp,
            lastUpdated: block.timestamp,
            exists: true
        });

        emit ShipmentCreated(shipmentId, msg.sender, hub, customer, block.timestamp);
        emit ShipmentEventRecorded(shipmentId, "ORDER_CREATED", msg.sender, bytes32(0), block.timestamp);
    }

    /// Advances CREATED -> MANUFACTURER_VERIFIED -> SHIPPED in one
    /// transaction (see ARCHITECTURE.md section 6 for why these are
    /// combined into a single actor-triggered action).
    function verifyManufacturer(bytes32 shipmentId, bytes32 evidenceHash)
        external
        onlyRole(Role.MANUFACTURER)
        shipmentExists(shipmentId)
    {
        Shipment storage s = shipments[shipmentId];
        require(s.manufacturer == msg.sender, "BlockVerify: not this shipment's manufacturer");
        require(s.status == ShipmentStatus.CREATED, "BlockVerify: invalid shipment state");

        s.status = ShipmentStatus.SHIPPED;
        s.lastUpdated = block.timestamp;

        emit ShipmentEventRecorded(shipmentId, "MANUFACTURER_VERIFIED", msg.sender, evidenceHash, block.timestamp);
        emit ShipmentEventRecorded(shipmentId, "SHIPPED", msg.sender, evidenceHash, block.timestamp);
    }

    /// Advances SHIPPED -> RECEIVED_AT_HUB -> HUB_VERIFIED -> OUT_FOR_DELIVERY.
    function verifyAtHub(bytes32 shipmentId, bytes32 evidenceHash)
        external
        onlyRole(Role.HUB)
        shipmentExists(shipmentId)
    {
        Shipment storage s = shipments[shipmentId];
        require(s.hub == msg.sender, "BlockVerify: not this shipment's hub");
        require(s.status == ShipmentStatus.SHIPPED, "BlockVerify: invalid shipment state");

        s.status = ShipmentStatus.OUT_FOR_DELIVERY;
        s.lastUpdated = block.timestamp;

        emit ShipmentEventRecorded(shipmentId, "HUB_RECEIVED", msg.sender, evidenceHash, block.timestamp);
        emit ShipmentEventRecorded(shipmentId, "HUB_VERIFIED", msg.sender, evidenceHash, block.timestamp);
    }

    /// Advances OUT_FOR_DELIVERY -> DELIVERED -> CUSTOMER_CONFIRMED -> COMPLETED.
    function customerConfirm(bytes32 shipmentId, bytes32 evidenceHash)
        external
        onlyRole(Role.CUSTOMER)
        shipmentExists(shipmentId)
    {
        Shipment storage s = shipments[shipmentId];
        require(s.customer == msg.sender, "BlockVerify: not this shipment's customer");
        require(s.status == ShipmentStatus.OUT_FOR_DELIVERY, "BlockVerify: invalid shipment state");

        s.status = ShipmentStatus.COMPLETED;
        s.lastUpdated = block.timestamp;

        emit ShipmentEventRecorded(shipmentId, "DELIVERED", msg.sender, evidenceHash, block.timestamp);
        emit ShipmentEventRecorded(shipmentId, "CUSTOMER_CONFIRMED", msg.sender, evidenceHash, block.timestamp);
    }

    /// Callable by any authorized role; originStage is always the caller's
    /// own role, never a caller-supplied value — this is what makes issue
    /// origin trustworthy (brief section 16) rather than spoofable.
    function reportIssue(bytes32 issueId, bytes32 shipmentId, bytes32 evidenceHash)
        external
        shipmentExists(shipmentId)
    {
        Role callerRole = roleOf[msg.sender];
        require(callerRole != Role.NONE, "BlockVerify: unauthorized role");
        require(!issues[issueId].exists, "BlockVerify: issue already exists");
        require(_isShipmentParticipant(shipmentId, msg.sender), "BlockVerify: not a participant on this shipment");

        issues[issueId] = Issue({
            shipmentId: shipmentId,
            originStage: callerRole,
            status: IssueStatus.OPEN,
            createdAt: block.timestamp,
            exists: true
        });

        emit IssueReported(issueId, shipmentId, callerRole, evidenceHash, block.timestamp);
        emit ShipmentEventRecorded(shipmentId, "ISSUE_REPORTED", msg.sender, evidenceHash, block.timestamp);
    }

    /// OPEN -> UNDER_REVIEW. Restricted to the role that owns the issue
    /// (brief section 16: a Hub-reported issue can only be moved by Hub).
    function updateIssueStatus(bytes32 issueId, IssueStatus newStatus) external {
        Issue storage issue = issues[issueId];
        require(issue.exists, "BlockVerify: issue not found");
        require(roleOf[msg.sender] == issue.originStage, "BlockVerify: not this issue's owning stage");
        require(newStatus == IssueStatus.UNDER_REVIEW, "BlockVerify: use resolveIssue() to resolve");
        require(issue.status == IssueStatus.OPEN, "BlockVerify: issue not open");

        issue.status = IssueStatus.UNDER_REVIEW;

        emit IssueStatusChanged(issueId, IssueStatus.UNDER_REVIEW, msg.sender, block.timestamp);
        emit ShipmentEventRecorded(issue.shipmentId, "ISSUE_UNDER_REVIEW", msg.sender, bytes32(0), block.timestamp);
    }

    /// OPEN or UNDER_REVIEW -> RESOLVED. Same origin-stage restriction as
    /// updateIssueStatus.
    function resolveIssue(bytes32 issueId) external {
        Issue storage issue = issues[issueId];
        require(issue.exists, "BlockVerify: issue not found");
        require(roleOf[msg.sender] == issue.originStage, "BlockVerify: not this issue's owning stage");
        require(issue.status != IssueStatus.RESOLVED, "BlockVerify: issue already resolved");

        issue.status = IssueStatus.RESOLVED;

        emit IssueStatusChanged(issueId, IssueStatus.RESOLVED, msg.sender, block.timestamp);
        emit ShipmentEventRecorded(issue.shipmentId, "ISSUE_RESOLVED", msg.sender, bytes32(0), block.timestamp);
    }

    /// Read-only — callable directly from Flutter via web3dart with no
    /// signing key required (used by the evidence-integrity demo).
    function getShipment(bytes32 shipmentId) external view returns (Shipment memory) {
        return shipments[shipmentId];
    }

    function getIssue(bytes32 issueId) external view returns (Issue memory) {
        return issues[issueId];
    }

    function _isShipmentParticipant(bytes32 shipmentId, address account) private view returns (bool) {
        Shipment storage s = shipments[shipmentId];
        return account == s.manufacturer || account == s.hub || account == s.customer;
    }
}
