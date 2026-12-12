# BlockVerify — Architecture (Phase 1 & 2)

Fraud Detection Using Blockchain for E-Commerce Supply Chain — academic prototype.

Decisions locked in for this build:
- Blockchain: **Ethereum Sepolia testnet** (public, free test ETH, real block explorer for the viva)
- Transaction signing: **Backend relayer** (Firebase Cloud Functions hold the signing keys; the Flutter app never touches a private key)
- Evidence media: **Photos only** for v1 (image_picker); video is an optional stretch goal later

---

## 1. System Architecture

```
                              BLOCKVERIFY
                                   |
                                Flutter (Android)
                                   |
        +--------------+----------+----------+--------------+
        |              |                     |              |
   Firebase Auth   Cloud Firestore   Firebase Storage   Cloud Functions
        |              |                     |              |
   Identity      App data / audit       Evidence         Relayer service
   & roles       trail cache          images (JPEG)      (holds 3 role
                                                            wallet keys)
                                                                |
                                                          ethers.js (write)
                                                                |
                                                     Ethereum Sepolia Testnet
                                                                |
                                                          BlockVerify.sol
                                                       (Solidity smart contract)
                                                                ^
                                                                |
                                                   web3dart (read-only, no key)
                                                                |
                                                        Flutter (verification /
                                                         evidence-integrity UI)
```

Two separate data stores, two separate jobs:
- **Firebase** answers "what does the app currently know?" — fast reads, live UI, all normal CRUD.
- **Blockchain (via the relayer)** answers "what verification events were submitted and can't be silently rewritten?" — the immutable audit trail. It is never the primary source for rendering the UI; Firestore always is. The app only talks to the chain (read-only, no key required) when specifically demonstrating verification/integrity, e.g. re-deriving a hash and comparing it to what a Solidity `event` log actually recorded.

### Why a relayer instead of the app signing directly
Each role's contract functions must be restricted to an authorized on-chain address. Rule #23 forbids putting a real private key in the Flutter source. Rather than smuggling test keys onto the device, three funded Sepolia wallets — one per role — live only inside Cloud Functions config (never shipped to the client, never committed to git). When an authenticated user performs a role action, the Flutter app calls a Cloud Function; the function re-checks the caller's role/permissions against Firestore, then signs and submits the transaction with that role's wallet. The blockchain therefore records **role-level** accountability ("a Hub actor submitted this"), while Firestore separately records **which specific Hub employee** did it, for the UI. This is the standard "meta-transaction / relayer" pattern and is called out explicitly as a documented simplification for the viva (see §17).

---

## 2. Roles & Permissions

| Capability | Manufacturer | Hub | Customer |
|---|---|---|---|
| Create shipment | ✅ | ❌ | ❌ |
| Verify & ship (packing evidence) | ✅ (own shipments) | ❌ | ❌ |
| Verify at hub / receive | ❌ | ✅ (assigned shipments) | ❌ |
| Report issue | ✅ (own stage) | ✅ (own stage) | ✅ (own stage) |
| Move issue OPEN→UNDER_REVIEW→RESOLVED | only if `issue.originStage == MANUFACTURER` | only if `originStage == HUB` | only if `originStage == CUSTOMER` |
| Confirm delivery | ❌ | ❌ | ✅ (own order) |
| View full shipment timeline | own shipments | assigned shipments | own orders |

Enforced twice: in the Cloud Function (before signing any transaction) and in Firestore Security Rules (before allowing any read/write) — never trusted from client-side checks alone.

---

## 3. Flutter App Architecture

```
lib/
├── main.dart                      # Firebase init, theme, auth-gated root router
├── models/
│   ├── user_model.dart
│   ├── shipment_model.dart
│   ├── shipment_event_model.dart
│   ├── evidence_model.dart
│   └── issue_model.dart
├── screens/
│   ├── auth/         (splash, login, register)
│   ├── manufacturer/ (dashboard, create_shipment, shipment_details, verify_ship, issues)
│   ├── hub/           (dashboard, incoming_shipments, shipment_details, verify_package, report_issue, issues)
│   └── customer/     (home, orders, shipment_details, confirm_delivery, report_issue, issues)
├── services/
│   ├── auth_service.dart          # Firebase Auth + Firestore profile
│   ├── shipment_service.dart      # Firestore reads/writes for shipments & events
│   ├── issue_service.dart         # Firestore reads/writes for issues
│   ├── storage_service.dart       # Firebase Storage upload + SHA-256 hashing
│   └── blockchain_service.dart    # calls Cloud Functions (writes) + web3dart (reads)
├── widgets/
│   ├── shipment_card.dart
│   ├── status_timeline.dart
│   ├── evidence_view.dart
│   └── issue_card.dart
├── theme/
│   └── app_theme.dart             # single source of truth for the blue palette
└── utils/
    └── shipment_id_generator.dart # BV-YYYY-NNNNNN
```

Navigation: one `BottomNavigationBar` per role, chosen at login based on the Firestore-stored role (Manufacturer/Hub: Dashboard, Shipments, Issues, Profile — Customer: Home, Orders, Issues, Profile), wrapped by an `IndexedStack` so tab state survives switching. No nested navigator layers beyond each tab's own push/pop stack for detail screens.

---

## 4. Data Models

**User** (`users/{uid}`)
```
uid, name, email, role: manufacturer|hub|customer, createdAt
```
(No wallet field on the client — the relayer maps role → wallet internally.)

**Shipment** (`shipments/{shipmentId}`)
```
shipmentId            "BV-2026-000123"
productName, productDescription, quantity, orderReference
manufacturerId, manufacturerName
hubId, hubName, destinationHub
customerId, customerName
status                ShipmentStatus enum (see §6)
hasOpenIssue          bool   // derived flag for fast dashboard filtering
onChainId              bytes32 hex string   // keccak256(shipmentId), used on-chain
createdAt, updatedAt
```

**ShipmentEvent** (`shipments/{shipmentId}/events/{eventId}`)
```
eventId, eventType     EventType enum (see §6)
actorUid, actorName, actorRole
timestamp
note                    // optional text note captured with evidence
evidenceId              // -> evidence doc, nullable for pure status events
evidenceHash            // sha256 hex, duplicated here for quick display
txHash                  // Sepolia transaction hash
txStatus                PENDING | CONFIRMED | FAILED
blockExplorerUrl
```

**Evidence** (`shipments/{shipmentId}/evidence/{evidenceId}`)
```
evidenceId, stage        manufacturer | hub | customer
storagePath, downloadUrl
sha256Hash
note
capturedByUid, capturedByName
timestamp
```

**Issue** (`issues/{issueId}`, `issueId` e.g. `ISS-0001`)
```
issueId, shipmentId
originStage              MANUFACTURER | HUB | CUSTOMER   (immutable once set)
manufacturerId, hubId, customerId   // denormalized from the shipment at
                                     // creation time, so role-scoped queries
                                     // and Firestore rules need no join back
                                     // to the shipment doc
reportedByUid, reportedByName
issueType                 Damaged | Tampered | WrongItem | MissingItem | Other
description
evidenceId, evidenceHash
status                     OPEN | UNDER_REVIEW | RESOLVED
resolutionNote, resolvedByUid, resolvedAt
createdAt, updatedAt
```
`issues/{issueId}/statusHistory/{entryId}` mirrors each status transition with its own `txHash`, so the issue's resolution — like the shipment's — has an on-chain audit trail.

---

## 5. Firestore Schema & Security Rules (summary)

```
users/{uid}
shipments/{shipmentId}
shipments/{shipmentId}/events/{eventId}
shipments/{shipmentId}/evidence/{evidenceId}
issues/{issueId}
issues/{issueId}/statusHistory/{entryId}
counters/shipmentCounter        # single doc, transactionally incremented to mint BV-YYYY-NNNNNN
```

Rules approach:
- A user can always read/write their own `users/{uid}` profile (role is set once at registration and never client-editable after).
- Shipment/event/evidence/issue **reads** are scoped to participants: `request.auth.uid in [manufacturerId, hubId, customerId]`.
- Shipment/event/issue **status-changing writes** (status field, txHash, txStatus) are denied to clients entirely — only the Cloud Functions service account (Admin SDK, which bypasses rules) may write them. This is what actually enforces "customer can't submit manufacturer verification," at the data layer, not just the UI.
- Evidence **upload metadata** may be written directly by the client (the actor uploading it), but only for their own stage and only while the shipment is in a state where that stage's action is legal.

Firebase Storage layout & rules mirror this:
```
shipments/{shipmentId}/manufacturer/{evidenceId}.jpg
shipments/{shipmentId}/hub/{evidenceId}.jpg
shipments/{shipmentId}/customer/{evidenceId}.jpg
```
Write access limited to authenticated users who are a participant on that shipment; images capped (compressed client-side before upload, e.g. max ~1600px / ~1MB) per the performance rules in §38 of the brief.

---

## 6. State Machines

### Shipment status (canonical enum — matches the brief's §21 exactly)
```
CREATED → MANUFACTURER_VERIFIED → SHIPPED → RECEIVED_AT_HUB → HUB_VERIFIED
        → OUT_FOR_DELIVERY → DELIVERED → CUSTOMER_CONFIRMED → COMPLETED
```

**Documented simplification:** only **3 actor-triggered transitions actually exist** in the UI/contract; each one internally advances the shipment through 2–3 of the states above in a single blockchain transaction (this is intentional — brief §37 says "avoid unnecessary blockchain transactions"):

| UI action | Actor | Contract fn | States advanced | Events emitted (on-chain log + Firestore) |
|---|---|---|---|---|
| Verify & Ship | Manufacturer | `verifyManufacturer()` | CREATED → MANUFACTURER_VERIFIED → SHIPPED | `MANUFACTURER_VERIFIED`, `SHIPPED` |
| Verify Package (Good/No Issue) | Hub | `verifyAtHub()` | SHIPPED → RECEIVED_AT_HUB → HUB_VERIFIED → OUT_FOR_DELIVERY | `HUB_RECEIVED`, `HUB_VERIFIED` |
| Confirm Delivery (Correct Product) | Customer | `customerConfirm()` | OUT_FOR_DELIVERY → DELIVERED → CUSTOMER_CONFIRMED → COMPLETED | `DELIVERED`, `CUSTOMER_CONFIRMED` |

If Hub selects a problem condition instead of Good/No Issue, `verifyAtHub()` is **not** called — the flow routes to `reportIssue()` instead (see below) and the shipment status simply stays at `SHIPPED` (still correctly "received but not verified", surfaced via the separate issue record — brief §21's preferred approach over a generic ISSUE status). Likewise, if the customer selects anything other than "Correct Product," `customerConfirm()` is not called; the flow routes to `reportIssue()` and status stays at `OUT_FOR_DELIVERY`.

### Issue status (independent of shipment status)
```
OPEN → UNDER_REVIEW → RESOLVED
```
Transitions only via `updateIssueStatus()` / `resolveIssue()`, restricted on-chain and in Firestore rules to the role matching `issue.originStage` — this is what guarantees a Hub-reported issue can never be silently resolved or reassigned by Customer or Manufacturer code paths (brief §16).

---

## 7. Smart Contract Design (`BlockVerify.sol`)

Deployed once to Sepolia. Storage kept minimal on purpose — Solidity `event` logs (not growing arrays) *are* the audit trail; they're append-only, cheap, and independently queryable by anyone via `eth_getLogs`, which is a cleaner fit for "immutable audit trail" than accumulating unbounded arrays in contract storage.

```solidity
enum Role { NONE, MANUFACTURER, HUB, CUSTOMER }
enum ShipmentStatus {
    CREATED, MANUFACTURER_VERIFIED, SHIPPED, RECEIVED_AT_HUB, HUB_VERIFIED,
    OUT_FOR_DELIVERY, DELIVERED, CUSTOMER_CONFIRMED, COMPLETED
}
enum IssueStatus { OPEN, UNDER_REVIEW, RESOLVED }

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

mapping(address => Role) public roleOf;                 // 3 relayer wallets, set by owner at deploy
mapping(bytes32 => Shipment) public shipments;           // key = keccak256(shipmentId string)
mapping(bytes32 => Issue) public issues;                 // key = keccak256(issueId string)

event ShipmentCreated(bytes32 indexed shipmentId, address manufacturer, address hub, address customer, uint256 timestamp);
event ShipmentEventRecorded(bytes32 indexed shipmentId, string eventType, address indexed actor, bytes32 evidenceHash, uint256 timestamp);
event IssueReported(bytes32 indexed issueId, bytes32 indexed shipmentId, Role originStage, bytes32 evidenceHash, uint256 timestamp);
event IssueStatusChanged(bytes32 indexed issueId, IssueStatus newStatus, uint256 timestamp);

modifier onlyRole(Role r) { require(roleOf[msg.sender] == r, "unauthorized role"); _; }

function registerRoleAddress(address addr, Role r) external onlyOwner { ... }

function createShipment(bytes32 shipmentId, address hub, address customer) external onlyRole(Role.MANUFACTURER) { ... }

// Advances CREATED -> MANUFACTURER_VERIFIED -> SHIPPED in one tx, emits both event types
function verifyManufacturer(bytes32 shipmentId, bytes32 evidenceHash) external onlyRole(Role.MANUFACTURER) { ... }

// Advances SHIPPED -> RECEIVED_AT_HUB -> HUB_VERIFIED -> OUT_FOR_DELIVERY in one tx
function verifyAtHub(bytes32 shipmentId, bytes32 evidenceHash) external onlyRole(Role.HUB) { ... }

// Advances OUT_FOR_DELIVERY -> DELIVERED -> CUSTOMER_CONFIRMED -> COMPLETED in one tx
function customerConfirm(bytes32 shipmentId, bytes32 evidenceHash) external onlyRole(Role.CUSTOMER) { ... }

function reportIssue(bytes32 issueId, bytes32 shipmentId, Role originStage, bytes32 evidenceHash)
    external { require(roleOf[msg.sender] == originStage, "role must match origin"); ... }

function updateIssueStatus(bytes32 issueId, IssueStatus newStatus) external { require(roleOf[msg.sender] == issues[issueId].originStage, "not issue owner"); ... }

function resolveIssue(bytes32 issueId) external { require(roleOf[msg.sender] == issues[issueId].originStage, "not issue owner"); ... }

// read-only, no key required, called directly from Flutter via web3dart
function getShipment(bytes32 shipmentId) external view returns (Shipment memory);
function getIssue(bytes32 issueId) external view returns (Issue memory);
```

Every writer function `require`s the shipment/issue exists and that the current `status`/`IssueStatus` is a valid predecessor of the target state (rejects invalid transitions on-chain, not just in the app — brief §23).

---

## 8. Evidence & Hashing Flow

```
Camera (image_picker) → local JPEG
   → compress (target ≤ ~1MB)
   → SHA-256 (package: crypto) computed CLIENT-SIDE on the final bytes
   → upload to Firebase Storage at shipments/{id}/{stage}/{evidenceId}.jpg
   → write evidence doc to Firestore (hash + storage path + metadata)
   → call the matching Cloud Function, passing the hash (not the image)
   → Cloud Function signs verifyManufacturer/verifyAtHub/customerConfirm/reportIssue
     with bytes32 evidenceHash on Sepolia
   → Cloud Function writes txHash + txStatus back onto the Firestore event doc
```

**Evidence Integrity Demo** (brief §35, must be a real computation, not a fake result): given any evidence doc, the app downloads the current image bytes from Storage, recomputes SHA-256 locally, then calls the contract's read-only `getShipment`/event log lookup (via web3dart, no key needed) to fetch the hash that was actually recorded on-chain for that event, and compares the two strings. Equal → "✓ Evidence Integrity Verified"; different → "⚠ Evidence Integrity Mismatch". A dedicated debug/demo screen lets a user re-upload a modified image under the same evidence slot specifically to trigger and show the mismatch case.

---

## 9. Package Requirements

**Flutter (`pubspec.yaml`)**
```yaml
firebase_core:
firebase_auth:
cloud_firestore:
firebase_storage:
cloud_functions:
image_picker:
crypto:
web3dart:
intl:
```
Deliberately excluded: `camera`/`video_player` (photos only for v1), `flutter_dotenv`/`flutter_secure_storage` (no client-side secrets exist in this architecture — the relayer design removes that need entirely), any state-management package beyond Flutter's built-ins (`StreamBuilder`/`setState`/`ChangeNotifier` are sufficient at this scale — no Bloc/Riverpod/Provider needed for a college prototype).

**Cloud Functions (`functions/package.json`, Node.js + TypeScript)**
```
firebase-functions
firebase-admin
ethers   (v6 — signs & submits transactions with the 3 relayer wallets)
```

**Contract dev environment (separate `contracts/` folder, not shipped in the app)**
```
hardhat
@openzeppelin/contracts   (Ownable, for registerRoleAddress access control)
```

---

## 10. Setup Requirements

1. **Firebase project**: enable Authentication (Email/Password), Firestore, Storage, Cloud Functions (Blaze plan required for Functions + outbound network calls to Sepolia RPC).
2. **Android config**: `google-services.json` in `android/app/`, min SDK per current `firebase_auth`/`cloud_firestore` requirements, internet permission (already default), camera permission in `AndroidManifest.xml` for `image_picker`.
3. **Sepolia RPC**: a free Infura or Alchemy project → HTTPS RPC URL.
4. **Wallets**: generate 3 fresh throwaway wallets (e.g., with `ethers.Wallet.createRandom()`), fund each with a small amount of Sepolia test ETH from a public faucet. Their private keys live **only** in Cloud Functions environment config (`firebase functions:secrets:set`), never in git, never in the Flutter app.
5. **Contract deployment**: Hardhat project → compile `BlockVerify.sol` → deploy to Sepolia using one of the 3 wallets (or a separate deployer key) → note the deployed contract address → call `registerRoleAddress()` once per relayer wallet → put the contract address + ABI into both the Cloud Functions config and the Flutter app's read-only web3dart client (address/ABI are public, safe to embed).
6. **Environment separation**: Cloud Functions secrets (RPC URL, 3 private keys, contract address) vs. Flutter build config (Firebase config, contract address + ABI only — no keys).

---

## 11. Documented Simplifications (for the viva)

- Blockchain writes go through a backend relayer holding 3 role-level wallets rather than each individual user holding their own on-chain identity — this keeps private keys out of the mobile app entirely while still giving the contract meaningful, enforceable role-based access control. Per-user attribution is preserved in Firestore alongside each on-chain event.
- Several of the brief's fine-grained states (e.g. `RECEIVED_AT_HUB` + `HUB_VERIFIED` + `OUT_FOR_DELIVERY`) are advanced together inside a single contract call/transaction, because the UI only ever exposes one actor action ("Verify Package") at that point in the flow — this avoids one blockchain transaction per intermediate state while still emitting a distinct event log entry (and Firestore event doc) for each state name, so the full state history remains individually visible.
- The contract stores only current shipment/issue state; the append-only history lives in emitted Solidity events (cheaper, and the idiomatic on-chain audit-trail pattern) plus their mirrored Firestore event docs for fast UI reads.

---

## 12. Confirmed Phase Plan

Phase 3 (data models + Firestore + rules) → Phase 4 (auth) → Phase 5 (Manufacturer) → Phase 6 (Hub) → Phase 7 (Customer) → Phase 8 (evidence/hashing) → Phase 9 (smart contract + Cloud Functions relayer) → Phase 10 (integration) → Phase 11 (testing), one phase at a time, reviewed before moving on — nothing outside `blockverify/` is touched at any point.

**Status:**
- ✅ Phase 3 — models, Firestore/Storage rules, `counters/*` ID generators.
- ✅ Phase 4 — auth service, screens, role-gated router in `main.dart`. Blocked at runtime only on `flutterfire configure` (needs a live Firebase project — see below).
- ✅ Phases 5–8 — Manufacturer/Hub/Customer flows, shared shipment/issue screens, evidence capture + SHA-256 hashing, the evidence-integrity demo screen.
- ✅ Phase 9 — `BlockVerify.sol` (compiled, 14/14 Hardhat tests passing) in `contracts/`, and the 7-function Cloud Functions relayer in `functions/`.
- ⬜ Phase 10 (integration) / Phase 11 (testing) — blocked on: (1) a live Firebase project (`flutterfire configure`, deploy `firestore.rules`/`storage.rules`), (2) `contracts/.env` filled in + `npm run deploy:sepolia` + `npm run register-roles:sepolia`, (3) `functions/.env` filled in with the same 3 wallets + the deployed contract address, (4) pasting that same address into `lib/config/contract_config.dart`, (5) `firebase deploy --only functions`.

## 13. Setup Checklist Quick Reference

- `contracts/.env` — copy from `contracts/.env.example`. Needed to deploy the contract and register the 3 role wallets.
- `functions/.env` — copy from `functions/.env.example`. Needs the **same 3 private keys** as above, plus the deployed contract address and RPC URL. This is the only place those keys live at runtime.
- `lib/config/contract_config.dart` — update `contractAddress` after deployment (public info, safe to commit).
- `lib/firebase_options.dart` — regenerated by `flutterfire configure` once a Firebase project exists; currently a placeholder.
