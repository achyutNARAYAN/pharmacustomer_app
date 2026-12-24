import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../core/theme.dart';
import '../../../core/widgets/doctor_mascot.dart';
import '../../prescriptions/prescription_upload_sheet.dart';

/// Deep teal gradient banner prompting users to upload a prescription.
class PrescriptionBanner extends StatelessWidget {
  static const double _wideLayoutMinWidth = 310.0;

  final ValueChanged<PlatformFile>? onUploadSelected;

  const PrescriptionBanner({super.key, this.onUploadSelected});

  Future<void> _openUpload(BuildContext context) async {
    final file = await showPrescriptionUploadSheet(context);
    if (file != null) onUploadSelected?.call(file);
  }

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final wideThreshold =
        _wideLayoutMinWidth + (textScale > 1.0 ? (textScale - 1.0) * 140.0 : 0.0);

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppTheme.heroTealStart, AppTheme.heroTealEnd],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: AppTheme.primaryDark.withValues(alpha: 0.24),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Stack(
        children: [
          // Subtle ambient circle accents
          Positioned(
            top: -26,
            right: -18,
            child: Container(
              width: 110,
              height: 110,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.06),
              ),
            ),
          ),
          Positioned(
            bottom: -32,
            left: 52,
            child: Container(
              width: 84,
              height: 84,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.05),
              ),
            ),
          ),
          LayoutBuilder(
            builder: (context, constraints) {
              final isCompact = constraints.maxWidth < wideThreshold;
              const textContent = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Order with Prescription',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 15.5,
                      height: 1.15,
                      letterSpacing: -0.2,
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'Upload prescription before dispensing',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Color(0xFFD6F3F6),
                      fontSize: 12,
                      height: 1.25,
                    ),
                  ),
                ],
              );

              final uploadBtn = _UploadPrescriptionButton(
                onPressed: () => _openUpload(context),
                fullWidth: isCompact,
              );

              if (isCompact) {
                return Padding(
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Row(
                        children: [
                          DoctorMascot(size: 64),
                          SizedBox(width: 10),
                          Expanded(child: textContent),
                        ],
                      ),
                      const SizedBox(height: 12),
                      uploadBtn,
                    ],
                  ),
                );
              }

              return Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 14, 0),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(top: 2),
                      child: DoctorMascot(size: 82),
                    ),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(bottom: 8),
                        child: textContent,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: uploadBtn,
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _UploadPrescriptionButton extends StatelessWidget {
  final VoidCallback onPressed;
  final bool fullWidth;

  const _UploadPrescriptionButton({
    required this.onPressed,
    required this.fullWidth,
  });

  @override
  Widget build(BuildContext context) {
    return ElevatedButton.icon(
      onPressed: onPressed,
      icon: const Icon(
        Icons.cloud_upload_outlined,
        size: 16,
        color: AppTheme.primaryDark,
      ),
      label: const Text(
        'Upload',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: AppTheme.primaryDark,
          fontSize: 13,
          fontWeight: FontWeight.w800,
        ),
      ),
      style: ElevatedButton.styleFrom(
        backgroundColor: Colors.white,
        foregroundColor: AppTheme.primaryDark,
        elevation: 0,
        minimumSize: Size(fullWidth ? double.infinity : 0, 40),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
        ),
      ),
    );
  }
}
