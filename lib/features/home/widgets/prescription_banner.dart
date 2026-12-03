import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../core/theme.dart';
import '../../prescriptions/prescription_upload_sheet.dart';

/// Full-width teal banner prompting the user to upload a prescription.
class PrescriptionBanner extends StatelessWidget {
  final ValueChanged<PlatformFile>? onUploadSelected;

  const PrescriptionBanner({super.key, this.onUploadSelected});

  Future<void> _openUpload(BuildContext context) async {
    final file = await showPrescriptionUploadSheet(context);
    if (file != null) onUploadSelected?.call(file);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.primary,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          const _AnimatedDoctorBadge(),
          const SizedBox(width: 14),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Order with\nPrescription',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
                SizedBox(height: 4),
                Text(
                  'Pharmacist review required before dispensing',
                  style: TextStyle(color: Colors.white70, fontSize: 11),
                ),
              ],
            ),
          ),
          ElevatedButton.icon(
            onPressed: () => _openUpload(context),
            icon: const Icon(
              Icons.upload_file,
              size: 16,
              color: AppTheme.primary,
            ),
            label: const Text(
              'Upload prescription',
              style: TextStyle(
                color: AppTheme.primary,
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.white,
              elevation: 0,
              minimumSize: const Size(0, 36),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AnimatedDoctorBadge extends StatefulWidget {
  const _AnimatedDoctorBadge();

  @override
  State<_AnimatedDoctorBadge> createState() => _AnimatedDoctorBadgeState();
}

class _AnimatedDoctorBadgeState extends State<_AnimatedDoctorBadge>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _pulse;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat(reverse: true);
    _pulse = Tween<double>(begin: 0.94, end: 1.06).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ScaleTransition(
      scale: _pulse,
      child: Container(
        width: 54,
        height: 54,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.white.withValues(alpha: 0.22),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.45),
            width: 1.5,
          ),
        ),
        child: const Center(
          child: Icon(
            Icons.medical_services_rounded,
            color: Colors.white,
            size: 28,
          ),
        ),
      ),
    );
  }
}
