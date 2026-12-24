import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/constants/app_assets.dart';
import '../../core/theme.dart';
import '../../core/widgets/app_toast.dart';
import '../../core/widgets/circle_action_button.dart';

Future<PlatformFile?> showPrescriptionUploadSheet(
  BuildContext context, {
  bool fromCart = false,
}) =>
    showModalBottomSheet<PlatformFile?>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _PrescriptionUploadSheet(fromCart: fromCart),
    );

class _PrescriptionUploadSheet extends StatefulWidget {
  final bool fromCart;
  const _PrescriptionUploadSheet({required this.fromCart});

  @override
  State<_PrescriptionUploadSheet> createState() =>
      _PrescriptionUploadSheetState();
}

class _PrescriptionUploadSheetState extends State<_PrescriptionUploadSheet> {
  static const int _maxFileSizeBytes = 10 * 1024 * 1024; // 10 MB
  bool _picking = false;

  Future<void> _pick({bool pdf = false, bool camera = false}) async {
    setState(() => _picking = true);
    try {
      if (camera) {
        final image = await ImagePicker().pickImage(source: ImageSource.camera);
        if (!mounted) return;
        if (image != null) {
          final size = await image.length();
          if (!mounted) return;
          final file = PlatformFile(
            name: image.name,
            path: image.path,
            size: size,
          );
          if (file.size > _maxFileSizeBytes) {
            AppToast.error(context, 'Choose a file smaller than 10 MB.');
          } else {
            Navigator.pop(context, file);
          }
        }
        return;
      }
      final result = await FilePicker.platform.pickFiles(
        type: pdf ? FileType.custom : FileType.image,
        allowedExtensions: pdf ? ['pdf'] : null,
        allowMultiple: false,
        withData: true,
      );
      if (!mounted) return;
      final file = result?.files.firstOrNull;
      if (file != null) {
        if (file.size > _maxFileSizeBytes) {
          AppToast.error(context, 'Choose a file smaller than 10 MB.');
        } else {
          Navigator.pop(context, file);
        }
      }
    } catch (_) {
      if (mounted) {
        AppToast.error(context, 'Could not open the selected file.');
      }
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  @override
  Widget build(BuildContext context) => DraggableScrollableSheet(
    initialChildSize: .88,
    minChildSize: .65,
    maxChildSize: .96,
    expand: false,
    builder: (context, controller) => Material(
      color: Colors.white,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      child: ListView(
        controller: controller,
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 22),
        children: [
          Center(
            child: Container(
              width: 42,
              height: 4,
              decoration: BoxDecoration(
                color: const Color(0xFFD7E3E5),
                borderRadius: BorderRadius.circular(8),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: const Color(0xFFE3F5F8),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Image.asset(
                  AppAssets.rxClipboard,
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => const Icon(
                    Icons.receipt_long_rounded,
                    color: AppTheme.primary,
                    size: 24,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  'Upload Prescription',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.text,
                    letterSpacing: -0.3,
                  ),
                ),
              ),
              CircleActionButton(
                icon: Icons.close_rounded,
                tooltip: 'Close',
                size: 34,
                iconSize: 18,
                backgroundColor: const Color(0xFFF1F5F9),
                onTap: () => Navigator.pop(context),
              ),
            ],
          ),
          Text(
            widget.fromCart
                ? "We'll verify it within 30–45 minutes; your order ships after approval."
                : 'Our certified pharmacists will review and add medicines to your cart in 30–45 minutes.',
            style: const TextStyle(
              fontSize: 13,
              color: AppTheme.textSecondary,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 20),
          const Text(
            'SELECT METHOD',
            style: TextStyle(
              fontSize: 12,
              color: AppTheme.textSecondary,
              letterSpacing: .6,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 12),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _method(
                    Icons.camera_alt_outlined,
                    'Take Photo',
                    'Use camera',
                    () => _pick(camera: true),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _method(
                    Icons.photo_library_outlined,
                    'Upload Gallery',
                    'PNG, JPG supported',
                    () => _pick(),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _method(
                    Icons.description_outlined,
                    'Upload PDF',
                    'Multi-page · Max 10 MB',
                    () => _pick(pdf: true),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          _guidelines(),
          if (_picking) ...[
            const SizedBox(height: 16),
            const LinearProgressIndicator(
              color: AppTheme.primary,
              backgroundColor: AppTheme.surfaceLow,
            ),
          ],
        ],
      ),
    ),
  );

  Widget _method(
    IconData icon,
    String title,
    String subtitle,
    VoidCallback onTap,
  ) => InkWell(
    onTap: _picking ? null : onTap,
    borderRadius: BorderRadius.circular(16),
    child: Container(
      constraints: const BoxConstraints(minHeight: 132),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFFF0FBFD),
        border: Border.all(color: const Color(0xFFD1EAF0)),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          CircleAvatar(
            backgroundColor: Colors.white,
            foregroundColor: AppTheme.primary,
            child: Icon(icon),
          ),
          const SizedBox(height: 9),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 12,
              color: AppTheme.text,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary),
          ),
        ],
      ),
    ),
  );

  Widget _guidelines() => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: const Color(0xFFF0FBFD),
      border: Border.all(color: const Color(0xFFD9EDF2)),
      borderRadius: BorderRadius.circular(16),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Row(
          children: [
            Icon(Icons.rule_outlined, color: AppTheme.primary, size: 19),
            SizedBox(width: 8),
            Text(
              'Prescription Guidelines',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _guidelineBlock('✓  Do include:', const Color(0xFF126A6D), [
          'Doctor’s name & qualification',
          'Clinic or hospital letterhead',
          'Patient name & consult date',
          'Doctor’s stamp / signature',
        ]),
        const SizedBox(height: 10),
        _guidelineBlock('ⓧ  Avoid:', const Color(0xFF9F4747), [
          'Blurry or shadowy captures',
          'Cropped dates or doctor details',
          'Partial medicine dosage lists',
          'Expired / outdated prescriptions',
        ]),
      ],
    ),
  );

  Widget _guidelineBlock(String title, Color color, List<String> items) =>
      Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: TextStyle(
                fontSize: 12,
                color: color,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            ...items.map(
              (item) => Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Text(
                  '•  $item',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppTheme.textSecondary,
                  ),
                ),
              ),
            ),
          ],
        ),
      );
}
