import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/evidence_model.dart';
import '../theme/app_theme.dart';

/// Read-only display of one piece of captured evidence. The actual
/// hash-comparison demo (brief section 35) lives in its own screen,
/// reachable via [onVerifyIntegrity], so this widget stays a simple card.
class EvidenceView extends StatelessWidget {
  const EvidenceView({super.key, required this.evidence, this.onVerifyIntegrity});

  final EvidenceModel evidence;
  final VoidCallback? onVerifyIntegrity;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      margin: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: 16 / 9,
            child: Image.network(
              evidence.downloadUrl,
              fit: BoxFit.cover,
              errorBuilder: (context, error, stackTrace) => const ColoredBox(
                color: Color(0xFFF0F1F3),
                child: Center(child: Icon(Icons.image_not_supported_outlined, color: Colors.black38)),
              ),
              loadingBuilder: (context, child, progress) {
                if (progress == null) return child;
                return const ColoredBox(
                  color: Color(0xFFF0F1F3),
                  child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
                );
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (evidence.note != null && evidence.note!.isNotEmpty) ...[
                  Text(evidence.note!, style: const TextStyle(fontSize: 13)),
                  const SizedBox(height: 6),
                ],
                Text(
                  '${evidence.capturedByName} · ${DateFormat.yMMMd().add_jm().format(evidence.timestamp)}',
                  style: const TextStyle(fontSize: 12, color: Colors.black54),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    const Icon(Icons.tag, size: 14, color: Colors.black38),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        _shortHash(evidence.sha256Hash),
                        style: const TextStyle(fontSize: 11, color: Colors.black45, fontFamily: 'monospace'),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                if (onVerifyIntegrity != null) ...[
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: onVerifyIntegrity,
                      icon: const Icon(Icons.verified_outlined, size: 16, color: AppColors.primaryBlue),
                      label: const Text('Verify Integrity'),
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.primaryBlue,
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _shortHash(String hash) {
    if (hash.length <= 16) return hash;
    return '${hash.substring(0, 10)}…${hash.substring(hash.length - 6)}';
  }
}
