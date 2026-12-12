import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

class EvidenceCaptureResult {
  const EvidenceCaptureResult({required this.imageFile, this.note});
  final File imageFile;
  final String? note;
}

/// Reusable camera-capture + note step, used by every stage's "capture
/// evidence" action (Manufacturer packing, Hub inspection, Customer
/// delivery). Photos only for v1 — see ARCHITECTURE.md decisions.
class EvidenceCaptureScreen extends StatefulWidget {
  const EvidenceCaptureScreen({
    super.key,
    required this.title,
    required this.instructions,
    this.notePlaceholder = 'Add a note (optional)',
  });

  final String title;
  final String instructions;
  final String notePlaceholder;

  @override
  State<EvidenceCaptureScreen> createState() => _EvidenceCaptureScreenState();
}

class _EvidenceCaptureScreenState extends State<EvidenceCaptureScreen> {
  final _picker = ImagePicker();
  final _noteController = TextEditingController();
  File? _imageFile;
  bool _isPicking = false;

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _pick(ImageSource source) async {
    setState(() => _isPicking = true);
    try {
      final picked = await _picker.pickImage(
        source: source,
        maxWidth: 1600,
        imageQuality: 70,
      );
      if (picked != null && mounted) {
        setState(() => _imageFile = File(picked.path));
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not access the camera. Please check app permissions.')),
      );
    } finally {
      if (mounted) setState(() => _isPicking = false);
    }
  }

  void _confirm() {
    if (_imageFile == null) return;
    Navigator.of(context).pop(
      EvidenceCaptureResult(
        imageFile: _imageFile!,
        note: _noteController.text.trim().isEmpty ? null : _noteController.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(widget.instructions, style: const TextStyle(color: Colors.black54)),
            const SizedBox(height: 16),
            AspectRatio(
              aspectRatio: 4 / 3,
              child: Container(
                decoration: BoxDecoration(
                  color: const Color(0xFFF0F1F3),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.black12),
                ),
                clipBehavior: Clip.antiAlias,
                child: _imageFile == null
                    ? const Center(
                        child: Icon(Icons.camera_alt_outlined, size: 48, color: Colors.black26),
                      )
                    : Image.file(_imageFile!, fit: BoxFit.cover),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _isPicking ? null : () => _pick(ImageSource.camera),
                    icon: const Icon(Icons.camera_alt_outlined),
                    label: const Text('Camera'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _isPicking ? null : () => _pick(ImageSource.gallery),
                    icon: const Icon(Icons.photo_library_outlined),
                    label: const Text('Gallery'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            TextField(
              controller: _noteController,
              maxLines: 3,
              decoration: InputDecoration(labelText: widget.notePlaceholder),
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: _imageFile == null ? null : _confirm,
              child: const Text('Continue'),
            ),
          ],
        ),
      ),
    );
  }
}
