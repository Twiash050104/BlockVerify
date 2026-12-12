# BlockVerify: Fraud Detection Using Blockchain for E-Commerce Supply Chain

Reference material for the project report / research paper. Written to be adapted into whatever template your college requires (IEEE, standard report, etc.) — the content and structure are complete; only formatting needs to change.

---

## 1. Introduction

E-commerce supply chains typically involve at least three independent parties handling a single product before it reaches the buyer: the **manufacturer** who produces and packs it, a **logistics hub** that receives, inspects, and forwards it, and the **customer** who ultimately receives it. At every handoff between these parties, the product's condition can change — through mishandling, tampering, or deliberate substitution — and today's systems have no reliable way to prove _when_ and _at which stage_ that happened. When a customer receives a damaged or incorrect product, the manufacturer can claim it left their facility in good condition, the logistics provider can claim it was already damaged on arrival, and the platform is left mediating a dispute with no verifiable evidence trail.

**BlockVerify** is a prototype Android application that addresses this gap by combining three complementary technologies:

1. **Photographic evidence capture** at each handoff point, so a visual record of the product's condition exists at every stage.
2. **Cryptographic hashing (SHA-256)** of that evidence, producing a unique fixed-length fingerprint of the exact image captured.
3. **A blockchain smart contract** that permanently records those fingerprints alongside the actor, timestamp, and event type — creating an audit trail that, once written, cannot be silently altered or deleted by any single party, including the platform operator itself.

The result is a system where every verification claim ("the manufacturer confirmed the package was sealed," "the hub confirmed it arrived undamaged") is backed by a timestamped, tamper-evident record, and where any later dispute can be resolved by re-hashing the stored evidence and comparing it against what was actually committed to the blockchain at the time.

It is important to state plainly what this system does **not** claim to do: it does not use artificial intelligence, machine learning, IoT sensors, or any form of automated damage detection. It does not physically prevent a package from being damaged, and it does not prevent a dishonest actor from submitting a photo of an undamaged package while knowing the real one is not. What it _does_ provide is **traceability, accountability, and evidence integrity** — if the submitted evidence is later found to differ from what was recorded, that discrepancy becomes provable and attributable to a specific actor and a specific moment in time. This is a meaningful, realistic contribution to fraud detection: it does not eliminate fraud, but it removes the ability to _silently rewrite history_ after the fact, and it identifies exactly which stage's evidence is suspect when a dispute arises.

---

## 2. Problem Statement

In a conventional e-commerce supply chain:

- Product condition records (if kept at all) live in a single centralized database controlled by one party, which can be edited without any external trace.
- There is no cryptographic linkage between the evidence a party claims to have captured and what is actually stored — a photo can be replaced after the fact with no way to detect it.
- Responsibility for a defect is not clearly attributable to a specific stage, since records can be altered retroactively by whoever controls the database.
- Customers have no way to independently verify that the "verified" status shown to them corresponds to a real, unaltered piece of evidence.

## 3. Existing Systems and Their Limitations

Most existing e-commerce and logistics platforms track shipment status (e.g., "packed," "shipped," "delivered") in a conventional relational or NoSQL database. This provides operational tracking but:

- Offers no cryptographic guarantee that a status update corresponds to genuine evidence.
- Allows any party with database access (including the platform operator) to retroactively alter historical records without detection.
- Provides no independently verifiable mechanism for a customer or auditor to confirm that evidence has not been tampered with after capture.

## 4. Proposed System

BlockVerify proposes a hybrid architecture that keeps ordinary application data (user accounts, shipment metadata, images) in a conventional fast database, while using a blockchain **exclusively** as an immutable audit layer for verification _events_ — not as a replacement database. This hybrid design is deliberate: blockchain transactions are orders of magnitude slower and more expensive than database writes, so using blockchain for every read/write operation would make the application impractically slow. Instead:

- **Firebase** (Google's application backend platform) handles everything that needs to be fast: authentication, storing shipment records, storing images, and serving real-time UI updates.
- **An Ethereum-compatible blockchain** handles only the small number of _significant_ events per shipment (roughly 3–6 per shipment lifecycle): manufacturer verification, hub verification, customer confirmation, and any issue reports/resolutions. Each such event permanently records the actor, the event type, the timestamp, and a SHA-256 hash of the associated evidence.

This mirrors how real-world audit systems are designed: day-to-day operations run on fast, mutable infrastructure, while a separate, deliberately-slower, tamper-evident ledger records only the moments that matter for accountability.

## 5. Objectives

1. Implement strict role-based access control across three distinct actor types (Manufacturer, Hub, Customer).
2. Provide a complete, traceable record of a shipment's journey from creation to delivery.
3. Allow each stage to capture photographic evidence of the product's condition.
4. Cryptographically fingerprint that evidence using SHA-256 and anchor the fingerprint on a public blockchain.
5. Preserve the origin of any reported issue (which stage reported it) so responsibility cannot be silently reassigned.
6. Demonstrate, with a real (not simulated) computation, how a tampered piece of evidence can be detected by comparing a freshly computed hash against the one recorded on-chain.

---

## 6. System Architecture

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

The architecture separates concerns into two planes:

- **The application plane** (Firebase) answers "what does the system currently know?" — fast reads and writes for everything a user sees on screen.
- **The audit plane** (the blockchain) answers "what was formally submitted and cannot be silently rewritten?" — a much smaller, slower, but tamper-evident record of only the events that matter for dispute resolution.

A **relayer service** (implemented as Firebase Cloud Functions) sits between the two planes. Rather than each individual user holding their own blockchain wallet and private key (which would be impractical to secure on a mobile device), three fixed wallets — one representing each role — are held server-side. When an authenticated user performs an action, the Cloud Function independently re-verifies their role against Firestore, then signs and submits the blockchain transaction on their behalf using the wallet for that role. This means the blockchain records _role-level_ accountability ("a Hub actor submitted this verification"), while Firestore separately records _which individual_ Hub employee performed the action — the two records together give both cryptographic accountability and human-readable attribution.

---

## 7. Technology Stack

| Layer                                      | Technology                                                                | Purpose                                                                    |
| ------------------------------------------ | ------------------------------------------------------------------------- | -------------------------------------------------------------------------- |
| Mobile client                              | **Flutter / Dart**                                                        | Cross-platform (built and tested for Android) UI and application logic     |
| Authentication                             | **Firebase Authentication** (Email/Password)                              | User identity and session management                                       |
| Application database                       | **Cloud Firestore** (NoSQL document database)                             | Shipments, users, evidence metadata, issues                                |
| File storage                               | **Firebase Storage**                                                      | Captured evidence images (JPEG)                                            |
| Backend relayer                            | **Firebase Cloud Functions** (Node.js, 2nd generation)                    | Signs and submits blockchain transactions on behalf of authenticated users |
| Blockchain interaction (backend)           | **ethers.js v6**                                                          | Constructs, signs, and submits Ethereum transactions from Cloud Functions  |
| Blockchain interaction (client, read-only) | **web3dart**                                                              | Reads on-chain state directly from the app with no private key required    |
| Smart contract language                    | **Solidity ^0.8.24**                                                      | Defines the on-chain data structures and access-controlled functions       |
| Smart contract framework                   | **Hardhat**                                                               | Local compilation, automated testing, and deployment of the smart contract |
| Access-control library                     | **OpenZeppelin Contracts (`Ownable`)**                                    | Restricts administrative contract functions to the deploying account       |
| Blockchain network                         | **Ethereum Sepolia testnet**                                              | A public, free-to-use Ethereum test network (no real monetary value)       |
| Cryptographic hashing                      | **SHA-256** (`crypto` Dart package)                                       | Fingerprints evidence images                                               |
| On-chain identifier hashing                | **Keccak-256** (Ethereum's native hash function, via `ethers`/`web3dart`) | Converts human-readable shipment/issue IDs into fixed-size on-chain keys   |
| Camera / media capture                     | **image_picker** (Flutter plugin)                                         | Captures photographic evidence from the device camera                      |

---

## 8. Algorithms and Cryptographic Techniques Used

This project deliberately does **not** use any machine learning, artificial intelligence, or statistical prediction algorithm. The techniques used are cryptographic and architectural, not predictive:

### 8.1 SHA-256 (Secure Hash Algorithm, 256-bit)

SHA-256 is a cryptographic hash function that takes an input of any size (in this case, the raw bytes of a captured JPEG image) and deterministically produces a fixed-length, 256-bit (64-character hexadecimal) output called a _hash_ or _digest_. It has three properties that make it suitable for this project's fraud-detection mechanism:

1. **Deterministic** — the same input always produces the same hash, so the same evidence photo will always hash to the same value.
2. **One-way** — it is computationally infeasible to reconstruct the original image from its hash.
3. **Avalanche effect** — changing even a single pixel (a single bit) of the image produces a completely different, unrelated-looking hash. This is the property that makes tampering detectable: if an evidence image is replaced or edited after capture, its hash will change unpredictably and will no longer match the hash that was originally recorded on the blockchain.

**How it is used in BlockVerify:** immediately after an actor captures a photo, the app computes SHA-256 over the exact bytes of that image _before_ uploading it. This hash — not the image itself — is what gets sent to the blockchain. Later, to verify the evidence is unaltered, the app downloads the currently stored image, recomputes SHA-256 over it, and compares the result against the hash that was recorded on-chain at the time. A match proves the stored evidence is byte-for-byte identical to what was originally submitted; a mismatch proves it has been altered since.

### 8.2 Keccak-256

Keccak-256 is the cryptographic hash function natively used throughout the Ethereum protocol (distinct from, though related to, the NIST-standardized SHA-3). BlockVerify uses it in one specific place: converting a human-readable identifier (e.g., the shipment ID `"BV-2026-000123"`) into a fixed 32-byte value suitable for use as a lookup key in the smart contract's on-chain storage (`mapping(bytes32 => Shipment)`). This is purely a data-representation technique — it has no fraud-detection role — but is documented here because it appears in the codebase and is architecturally distinct from SHA-256.

### 8.3 Role-Based Access Control (RBAC)

Every write operation in the system — both in the Firestore security rules and in the smart contract's function modifiers — is gated by the caller's role. A user authenticated as "Customer" is structurally incapable of calling the function that records a manufacturer's verification, both because the client-side UI does not expose that action and because the smart contract's `onlyRole(Role.MANUFACTURER)` modifier and Firestore's security rules independently reject the attempt even if a malicious client tried to call it directly. This is a well-established access-control model (not a novel algorithm), applied consistently across all three layers of the system: UI, database rules, and smart contract.

### 8.4 Blockchain Consensus — Proof of Stake

The underlying Ethereum network (including its Sepolia test network) uses **Proof of Stake (PoS)** consensus. In PoS, network participants ("validators") lock up (stake) cryptocurrency as collateral and are selected, in proportion to their stake, to propose and attest to new blocks. Validators who approve invalid transactions risk having their stake partially destroyed ("slashed"), which economically incentivizes honest behavior. This is what gives the blockchain layer its immutability guarantee: once a transaction (in this case, a `ShipmentEventRecorded` event) is included in a block and that block is confirmed by the network, altering it would require controlling a majority of the network's total stake — practically infeasible for a public network the size of Ethereum. BlockVerify does not implement consensus itself; it relies on the Sepolia network's existing validator set to provide this guarantee, which is precisely the benefit of building on an established public blockchain rather than a private, single-operator ledger.

---

## 9. User Roles and Responsibilities

| Role             | Responsibilities                                                                                                                                     |
| ---------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Manufacturer** | Creates shipments, packs and photographs the product, submits packing verification (which also marks it shipped), reports manufacturer-stage issues  |
| **Hub**          | Receives shipments, inspects and photographs the package, submits hub verification (or reports a hub-stage issue if damaged/tampered/wrong/missing)  |
| **Customer**     | Views the full shipment history and evidence, confirms final delivery with a photo, reports customer-stage issues if the product is wrong or damaged |

## 10. Shipment Lifecycle (State Machine)

```
CREATED → MANUFACTURER_VERIFIED → SHIPPED → RECEIVED_AT_HUB → HUB_VERIFIED
        → OUT_FOR_DELIVERY → DELIVERED → CUSTOMER_CONFIRMED → COMPLETED
```

For engineering efficiency (avoiding one blockchain transaction per micro-state, which brief §37 explicitly asks to minimize), each actor's single UI action advances several of these states at once within one blockchain transaction:

| Actor action                           | States advanced                                               | Blockchain events emitted          |
| -------------------------------------- | ------------------------------------------------------------- | ---------------------------------- |
| Manufacturer: "Verify & Ship"          | CREATED → MANUFACTURER_VERIFIED → SHIPPED                     | `MANUFACTURER_VERIFIED`, `SHIPPED` |
| Hub: "Verify Package" (Good)           | SHIPPED → RECEIVED_AT_HUB → HUB_VERIFIED → OUT_FOR_DELIVERY   | `HUB_RECEIVED`, `HUB_VERIFIED`     |
| Customer: "Confirm Delivery" (Correct) | OUT_FOR_DELIVERY → DELIVERED → CUSTOMER_CONFIRMED → COMPLETED | `DELIVERED`, `CUSTOMER_CONFIRMED`  |

Issue status is tracked **independently** of shipment status (`OPEN → UNDER_REVIEW → RESOLVED`), so a reported problem does not corrupt or overload the shipment's own lifecycle state — this was a deliberate design decision to keep the two concerns (normal progress vs. exception handling) cleanly separated.

## 11. End-to-End Data Flow — Evidence Capture and Verification

```
1. Actor opens device camera and photographs the package        (Flutter, image_picker)
2. App computes SHA-256 hash of the exact image bytes            (Dart `crypto` package)
3. Image uploaded to Firebase Storage                            (Firebase Storage)
4. Evidence metadata (hash, uploader, timestamp) written          (Cloud Firestore)
   to Firestore
5. App calls a Cloud Function, passing the hash (never the        (Firebase Cloud Functions,
   image itself) and the actor's claimed action                   HTTPS Callable)
6. Cloud Function re-verifies the caller's role against            (Firebase Admin SDK)
   Firestore before proceeding
7. Cloud Function signs and submits a transaction to the           (ethers.js → Sepolia)
   smart contract using the relayer wallet for that role
8. Smart contract validates the requested state transition is      (Solidity, on-chain)
   legal, updates its stored state, and emits an event log
   containing the actor, event type, timestamp, and evidence hash
9. Cloud Function mirrors the confirmed transaction hash back       (Cloud Firestore)
   into Firestore so the UI can display "Blockchain Transaction:
   Confirmed" with a link to the public block explorer
```

## 12. Evidence Integrity Verification (the core fraud-detection mechanism)

```
Stored Evidence (Firebase Storage)
        ↓
   Recompute SHA-256
        ↓
   Compare against ──────── Hash recorded on-chain
        ↓                    (read directly from the smart
   ┌────┴────┐                contract's event log, no
   │         │                private key required)
 EQUAL    DIFFERENT
   ↓         ↓
✓ Verified  ⚠ Mismatch —
            evidence has been
            altered since it
            was originally
            submitted
```

This comparison is implemented as a genuine computation in the app (not a hard-coded or simulated result): the app downloads the current bytes of the stored evidence file, hashes them locally, and separately queries the blockchain's event logs (via `eth_getLogs`, a standard read-only Ethereum RPC method) to retrieve the hash that was actually committed at verification time. Because reading blockchain state costs no gas and requires no private key, this check can be performed by anyone — including, in principle, an external auditor — without needing any special permission.

---

## 13. Database and Smart Contract Design (summary)

**Firestore collections:** `users`, `shipments` (with `events` and `evidence` subcollections), `issues` (with a `statusHistory` subcollection).

**Smart contract (`BlockVerify.sol`) key structures:**

```solidity
enum Role { NONE, MANUFACTURER, HUB, CUSTOMER }
enum ShipmentStatus { CREATED, MANUFACTURER_VERIFIED, SHIPPED, RECEIVED_AT_HUB,
                       HUB_VERIFIED, OUT_FOR_DELIVERY, DELIVERED,
                       CUSTOMER_CONFIRMED, COMPLETED }
enum IssueStatus { OPEN, UNDER_REVIEW, RESOLVED }

struct Shipment { address manufacturer; address hub; address customer;
                  ShipmentStatus status; uint256 createdAt; uint256 lastUpdated; }

struct Issue { bytes32 shipmentId; Role originStage; IssueStatus status; uint256 createdAt; }
```

The contract deliberately stores only _current_ state in its own storage (for gas efficiency) and relies on emitted Solidity `event` logs — `ShipmentEventRecorded`, `IssueReported`, `IssueStatusChanged` — as the actual append-only audit trail. This is the standard, gas-efficient pattern for "audit log" use cases on Ethereum, since event logs are permanently retrievable but far cheaper to write than growing on-chain arrays.

---

## 14. Security Considerations

- **Role enforcement is layered three ways**: the Flutter UI only exposes actions valid for the signed-in role; Firestore Security Rules independently reject unauthorized reads/writes at the database level; and the smart contract's `onlyRole` modifiers reject unauthorized transactions at the blockchain level. A malicious actor would have to defeat all three independently.
- **No private key ever reaches the mobile app.** The three blockchain signing keys exist only inside the Cloud Functions' server-side environment configuration, never in the Flutter client or in version control.
- **Evidence is immutable once uploaded** — Firestore rules permit creating an evidence document but never updating or deleting one, which is what gives the SHA-256 comparison its meaning (if evidence could be freely edited, comparing hashes would prove nothing).
- **Issue origin cannot be reassigned.** The stage that reported an issue is derived from the reporting user's own authenticated role at the moment of the Cloud Function call — never a value the client can set directly — so a hub-reported issue can never later masquerade as customer-reported.

## 15. Advantages

- Provides a cryptographically verifiable audit trail without requiring every application operation to touch the (slow, costly) blockchain layer.
- Makes tampering with historical evidence detectable rather than merely discouraged.
- Clear separation of role responsibilities prevents any single actor from unilaterally rewriting another stage's verification.
- Uses only free, publicly available infrastructure (a testnet and Firebase's free/low-cost tiers), keeping the prototype reproducible for academic evaluation without financial cost.

## 16. Limitations

- The system proves that _submitted_ evidence has not been altered after the fact — it cannot prevent a dishonest actor from submitting a photo that does not truthfully represent the package's actual condition at the time of capture. Cryptography secures the record; it does not verify the physical world.
- Runs on the Sepolia **test** network, not Ethereum mainnet — this is appropriate for an academic prototype (no real transaction costs, no financial risk) but would require additional production-hardening (mainnet deployment, real gas cost management, a properly audited contract) before real-world commercial use.
- The three-wallet relayer model grants role-level (not fully individual-level) on-chain accountability, a deliberate simplification appropriate for a prototype (see architecture notes) but one a production system might replace with per-user wallets or a more sophisticated meta-transaction scheme.

## 17. Future Scope

- Extending the smart contract to support multiple manufacturers/hubs with distinct, individually-attributable on-chain identities rather than one shared wallet per role.
- Integrating a decentralized file storage layer (e.g., IPFS) so evidence images themselves — not just their hashes — could be stored in a way resistant to a single provider's outage or unilateral deletion.
- Extending the evidence-integrity check into an automated periodic audit rather than an on-demand manual check.
- Formal third-party security audit of the smart contract prior to any real-world (mainnet) deployment.

## 18. Conclusion

BlockVerify demonstrates that a practical, understandable blend of conventional cloud infrastructure and public blockchain technology can meaningfully improve traceability and accountability in a multi-party e-commerce supply chain, without requiring the entire application to be rebuilt on-chain. By using SHA-256 to fingerprint evidence and an Ethereum smart contract to permanently and publicly record those fingerprints alongside role-verified actor and timestamp information, the system makes it possible to detect — after the fact, and without trusting any single party — whether evidence presented at one point in time is the same evidence that exists now. This is a modest but genuine and honestly-scoped contribution to supply-chain fraud detection.
