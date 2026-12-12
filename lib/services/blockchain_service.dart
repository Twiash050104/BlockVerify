import 'dart:typed_data';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:http/http.dart' as http;
import 'package:wallet/wallet.dart' show EthereumAddress;
import 'package:web3dart/web3dart.dart';

import '../config/contract_config.dart';
import '../models/enums.dart';

class BlockchainException implements Exception {
  BlockchainException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Decoded view of the on-chain Shipment struct, for the evidence-integrity
/// / "what does the chain actually say" demo screens.
class OnChainShipment {
  const OnChainShipment({
    required this.manufacturer,
    required this.hub,
    required this.customer,
    required this.status,
    required this.exists,
  });

  final String manufacturer;
  final String hub;
  final String customer;
  final ShipmentStatus status;
  final bool exists;
}

/// The safe, non-sensitive public verification summary returned by the
/// unauthenticated getPublicShipmentStatus Cloud Function (product features
/// "Public Shipment Verification" and "Verification Record").
class PublicShipmentStatus {
  const PublicShipmentStatus({
    required this.shipmentId,
    required this.productName,
    required this.quantity,
    required this.finalStatus,
    required this.manufacturerVerified,
    required this.hubVerified,
    required this.deliveryConfirmed,
    required this.evidenceIntegrity,
    required this.evidenceCount,
    required this.blockchainAuditVerified,
    required this.blockchainEventCount,
    required this.hasOpenIssue,
    required this.network,
    required this.contractAddress,
    required this.latestConfirmedTxHash,
  });

  final String shipmentId;
  final String? productName;
  final int? quantity;
  final ShipmentStatus finalStatus;
  final bool manufacturerVerified;
  final bool hubVerified;
  final bool deliveryConfirmed;

  /// null when there's no evidence yet to check.
  final bool? evidenceIntegrity;
  final int evidenceCount;
  final bool blockchainAuditVerified;
  final int blockchainEventCount;
  final bool hasOpenIssue;
  final String network;
  final String? contractAddress;

  /// The real Ethereum transaction hash behind the shipment's current
  /// status, if any — used to detect a scanned QR label that no longer
  /// matches this shipment's on-chain checkpoint (see QrFingerprint).
  final String? latestConfirmedTxHash;

  factory PublicShipmentStatus.fromMap(Map<Object?, Object?> data) {
    return PublicShipmentStatus(
      shipmentId: data['shipmentId'] as String,
      productName: data['productName'] as String?,
      quantity: (data['quantity'] as num?)?.toInt(),
      finalStatus: ShipmentStatusX.fromStorage(data['finalStatus'] as String),
      manufacturerVerified: data['manufacturerVerified'] as bool,
      hubVerified: data['hubVerified'] as bool,
      deliveryConfirmed: data['deliveryConfirmed'] as bool,
      evidenceIntegrity: data['evidenceIntegrity'] as bool?,
      evidenceCount: (data['evidenceCount'] as num).toInt(),
      blockchainAuditVerified: data['blockchainAuditVerified'] as bool,
      blockchainEventCount: (data['blockchainEventCount'] as num).toInt(),
      hasOpenIssue: data['hasOpenIssue'] as bool,
      network: data['network'] as String,
      contractAddress: data['contractAddress'] as String?,
      latestConfirmedTxHash: data['latestConfirmedTxHash'] as String?,
    );
  }
}

/// BlockchainService is the single gateway to everything on-chain.
///
/// Writes go through Cloud Functions, which hold the three role relayer
/// wallets — the app never signs a transaction itself (ARCHITECTURE.md
/// section 1). Reads (view functions, event logs) go straight to a public
/// Sepolia RPC endpoint via web3dart, since they need no signing key and
/// are safe to call directly from the client.
class BlockchainService {
  BlockchainService({FirebaseFunctions? functions}) : _functions = functions ?? FirebaseFunctions.instance;

  final FirebaseFunctions _functions;

  Web3Client? _readClient;
  DeployedContract? _contract;

  // ---------------------------------------------------------------------
  // Writes (via the Cloud Functions relayer) — Phase 9
  // ---------------------------------------------------------------------

  /// E-commerce order placement — creates the Order doc and its fulfilling
  /// Shipment together (functions/index.js `placeOrder`, which internally
  /// reuses the exact same on-chain createShipment() path this manual
  /// createShipment() call below uses). Returns the new order/shipment IDs
  /// so the UI can navigate straight to the order confirmation.
  Future<({String orderId, String shipmentId})> placeOrder({
    required String productId,
    required int quantity,
  }) async {
    try {
      final result = await _functions.httpsCallable('placeOrder').call({
        'productId': productId,
        'quantity': quantity,
      });
      final data = Map<Object?, Object?>.from(result.data as Map);
      return (orderId: data['orderId'] as String, shipmentId: data['shipmentId'] as String);
    } on FirebaseFunctionsException catch (e) {
      throw BlockchainException(_messageForFunctionsCode(e));
    } catch (_) {
      throw BlockchainException('Could not place the order. Please try again.');
    }
  }

  Future<void> createShipment({
    required String shipmentId,
    required String productName,
    required String productDescription,
    required int quantity,
    required String orderReference,
    required String hubId,
    required String customerId,
    required String destinationHub,
  }) => _call('createShipment', {
    'shipmentId': shipmentId,
    'productName': productName,
    'productDescription': productDescription,
    'quantity': quantity,
    'orderReference': orderReference,
    'hubId': hubId,
    'customerId': customerId,
    'destinationHub': destinationHub,
  });

  Future<void> verifyManufacturer({
    required String shipmentId,
    required String evidenceId,
    String? note,
  }) => _call('verifyManufacturer', {
    'shipmentId': shipmentId,
    'evidenceId': evidenceId,
    'note': note,
  });

  Future<void> verifyAtHub({
    required String shipmentId,
    required String evidenceId,
    String? note,
  }) => _call('verifyAtHub', {
    'shipmentId': shipmentId,
    'evidenceId': evidenceId,
    'note': note,
  });

  Future<void> customerConfirm({
    required String shipmentId,
    required String evidenceId,
    String? note,
  }) => _call('customerConfirm', {
    'shipmentId': shipmentId,
    'evidenceId': evidenceId,
    'note': note,
  });

  Future<void> reportIssue({
    required String issueId,
    required String shipmentId,
    required IssueType issueType,
    required String description,
    String? evidenceId,
  }) => _call('reportIssue', {
    'issueId': issueId,
    'shipmentId': shipmentId,
    'issueType': issueType.storageValue,
    'description': description,
    'evidenceId': evidenceId,
  });

  Future<void> updateIssueStatus({required String issueId}) =>
      _call('updateIssueStatus', {'issueId': issueId});

  Future<void> resolveIssue({required String issueId, String? resolutionNote}) => _call('resolveIssue', {
    'issueId': issueId,
    'resolutionNote': resolutionNote,
  });

  /// Public, no-login-required verification lookup (product features
  /// "Public Shipment Verification" and "Verification Record"). Safe to
  /// call whether or not the caller is signed in.
  Future<PublicShipmentStatus> getPublicShipmentStatus(String shipmentId) async {
    try {
      final result = await _functions.httpsCallable('getPublicShipmentStatus').call({'shipmentId': shipmentId});
      return PublicShipmentStatus.fromMap(Map<Object?, Object?>.from(result.data as Map));
    } on FirebaseFunctionsException catch (e) {
      throw BlockchainException(e.code == 'not-found' ? 'No shipment found with that ID.' : _messageForFunctionsCode(e));
    } catch (_) {
      throw BlockchainException('Could not look up that shipment. Please try again.');
    }
  }

  Future<void> _call(String name, Map<String, dynamic> params) async {
    try {
      await _functions.httpsCallable(name).call(params);
    } on FirebaseFunctionsException catch (e) {
      throw BlockchainException(_messageForFunctionsCode(e));
    } catch (_) {
      throw BlockchainException('Blockchain action failed. Please try again.');
    }
  }

  String _messageForFunctionsCode(FirebaseFunctionsException e) {
    switch (e.code) {
      case 'permission-denied':
        return "You're not authorized to perform this action.";
      case 'failed-precondition':
        return e.message ?? 'This action is not valid for the current shipment state.';
      case 'unavailable':
      case 'deadline-exceeded':
        return 'The blockchain network did not respond in time. Please try again.';
      case 'resource-exhausted':
        // The relayer wallet for this role has run out of Sepolia test ETH
        // — see submitTransaction in functions/lib/contract.js. The
        // Cloud Function's message already explains this clearly; surface
        // it as-is rather than a generic fallback the user can't act on.
        return e.message ?? "This action's relayer wallet is out of test funds. Please contact the project maintainer.";
      case 'aborted':
        // The transaction was mined but reverted on-chain.
        return e.message ?? 'The blockchain transaction reverted. No changes were recorded — please try again.';
      case 'unauthenticated':
        return 'Your session has expired. Please sign in again.';
      default:
        return 'Blockchain action failed. Please try again.';
    }
  }

  // ---------------------------------------------------------------------
  // Reads (direct, read-only, no signing key) — used by verification /
  // evidence-integrity screens.
  // ---------------------------------------------------------------------

  Future<DeployedContract> _loadContract() async {
    if (_contract != null) return _contract!;
    final abiJson = await rootBundle.loadString(ContractConfig.abiAssetPath);
    _contract = DeployedContract(
      ContractAbi.fromJson(abiJson, 'BlockVerify'),
      EthereumAddress.fromHex(ContractConfig.contractAddress),
    );
    return _contract!;
  }

  Web3Client _client() {
    return _readClient ??= Web3Client(ContractConfig.sepoliaRpcUrl, http.Client());
  }

  /// Reads the shipment's current on-chain state directly from the
  /// contract's `getShipment` view function.
  Future<OnChainShipment> getShipment(String onChainId) async {
    final contract = await _loadContract();
    final client = _client();
    final function = contract.function('getShipment');

    final result = await client.call(
      contract: contract,
      function: function,
      params: [_hexToBytes32(onChainId)],
    );

    final fields = result.first as List<dynamic>;
    return OnChainShipment(
      manufacturer: (fields[0] as EthereumAddress).with0x,
      hub: (fields[1] as EthereumAddress).with0x,
      customer: (fields[2] as EthereumAddress).with0x,
      status: ShipmentStatus.values[(fields[3] as BigInt).toInt()],
      exists: fields[6] as bool,
    );
  }

  /// Finds the ShipmentEventRecorded log for [eventType] on this shipment
  /// and returns the evidenceHash that was actually written on-chain, or
  /// null if no such event exists yet. This is the real on-chain read the
  /// evidence-integrity demo compares a freshly-recomputed hash against
  /// (brief section 35 — must be a real computation, not a canned result).
  Future<String?> getRecordedEvidenceHash({
    required String onChainId,
    required EventType eventType,
  }) async {
    final contract = await _loadContract();
    final client = _client();
    final event = contract.event('ShipmentEventRecorded');

    final logs = await client.getLogs(
      FilterOptions(
        address: contract.address,
        fromBlock: const BlockNum.genesis(),
        topics: [
          [bytesToHex(event.signature, include0x: true, padToEvenLength: true)],
          [bytesToHex(_hexToBytes32(onChainId), include0x: true, padToEvenLength: true)],
        ],
      ),
    );

    for (final log in logs) {
      final decoded = event.decodeResults(log.topics!, log.data!);
      // Declared order: shipmentId, eventType, actor, evidenceHash, timestamp.
      final decodedEventType = decoded[1] as String;
      if (decodedEventType == eventType.storageValue) {
        final hashBytes = decoded[3] as Uint8List;
        return bytesToHex(hashBytes, include0x: false);
      }
    }
    return null;
  }

  Uint8List _hexToBytes32(String hex) {
    final cleaned = hex.startsWith('0x') ? hex.substring(2) : hex;
    return Uint8List.fromList(List.generate(32, (i) {
      final byteHex = cleaned.substring(i * 2, i * 2 + 2);
      return int.parse(byteHex, radix: 16);
    }));
  }
}
