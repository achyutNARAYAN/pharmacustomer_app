import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';

import '../../core/errors/failures.dart';
import '../../core/services/api_service.dart';
import '../../core/theme.dart';
import '../../core/widgets/app_toast.dart';
import '../auth/providers/auth_provider.dart';
import 'prescription_upload_sheet.dart';
import 'providers/prescription_provider.dart';
import 'repositories/prescription_repository.dart';

// ── Constants ────────────────────────────────────────────────────────────────

const _kBg = Color(0xFFF0FBFF);
const _kSurface = Colors.white;
const _kThumbnailW = 68.0;
const _kThumbnailH = 88.0;

// ── Review screen ────────────────────────────────────────────────────────────

class PrescriptionReview extends StatefulWidget {
  final PlatformFile file;
  final String patientName;
  final String? patientId;
  final List<String> allergies;

  const PrescriptionReview({
    super.key,
    required this.file,
    required this.patientName,
    this.patientId,
    this.allergies = const [],
  });

  @override
  State<PrescriptionReview> createState() => _PrescriptionReviewState();
}

class _PrescriptionReviewState extends State<PrescriptionReview> {
  static const int _maxFileSizeBytes = 10 * 1024 * 1024; // 10 MB
  static const int _maxPreviewPdfPages = 15;

  late final List<PlatformFile> _files = [widget.file];
  late final List<Future<List<Uint8List>>?> _pdfPagesFutures = [
    _loadPdfPages(widget.file),
  ];
  int _selectedPage = 0;
  int _selectedPdfPage = 0;
  final PageController _pdfPageController = PageController();
  bool _isSubmitting = false;

  bool get _isImage => const [
    '.png',
    '.jpg',
    '.jpeg',
    '.webp',
  ].any(_files[_selectedPage].name.toLowerCase().endsWith);

  @override
  void dispose() {
    _pdfPageController.dispose();
    super.dispose();
  }

  // ── Build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: _kBg,
    appBar: _appBar(),
    body: Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            children: [
              _documentPreviewCard(),
              const SizedBox(height: 20),
              _pageStripSection(),
            ],
          ),
        ),
        _submitBar(),
      ],
    ),
  );

  // ── AppBar ─────────────────────────────────────────────────────────────────

  PreferredSizeWidget _appBar() => AppBar(
    leading: IconButton(
      onPressed: () => Navigator.pop(context),
      icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
    ),
    title: Column(
      children: [
        const Text('Review Prescription'),
        Text(
          'Page ${_selectedPage + 1} of ${_files.length}',
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.normal,
            color: AppTheme.mutedText,
          ),
        ),
      ],
    ),
    centerTitle: true,
    actions: [
      TextButton.icon(
        onPressed: () => Navigator.pop(context),
        icon: const Icon(
          Icons.delete_outline_rounded,
          size: 16,
          color: AppTheme.error,
        ),
        label: const Text(
          'Discard',
          style: TextStyle(fontSize: 12, color: AppTheme.error),
        ),
      ),
      const SizedBox(width: 4),
    ],
  );


  // ── Document preview ───────────────────────────────────────────────────────

  Widget _documentPreviewCard() => Container(
    decoration: BoxDecoration(
      color: _kSurface,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: AppTheme.outlineBorder),
      boxShadow: [
        BoxShadow(
          color: AppTheme.primary.withValues(alpha: .06),
          blurRadius: 16,
          offset: const Offset(0, 4),
        ),
      ],
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Header bar
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 0),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: AppTheme.primaryContainer,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.description_rounded,
                  color: AppTheme.primary,
                  size: 16,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _files[_selectedPage].name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.text,
                      ),
                    ),
                    Text(
                      'File ${_selectedPage + 1} of ${_files.length} • ${_formatBytes(_files[_selectedPage].size)}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppTheme.mutedText,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: AppTheme.successBg,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Text(
                  '✓  Uploaded',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.successText,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        // Divider
        const Divider(height: 1),
        // Preview
        ClipRRect(
          borderRadius: const BorderRadius.vertical(
            bottom: Radius.circular(20),
          ),
          child: _previewSection(),
        ),
      ],
    ),
  );

  // ── Page strip ─────────────────────────────────────────────────────────────

  Widget _pageStripSection() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          const Text(
            'Uploaded Pages',
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 15,
              color: AppTheme.text,
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: AppTheme.primaryContainer,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              '${_files.length}',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppTheme.primary,
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: 12),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < _files.length; i++) ...[
              _pageThumbnail(i),
              const SizedBox(width: 10),
            ],
            _addPageButton(),
          ],
        ),
      ),
    ],
  );

  Widget _pageThumbnail(int i) {
    final selected = _selectedPage == i;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        GestureDetector(
          onTap: () => _selectFile(i),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            width: _kThumbnailW,
            height: _kThumbnailH,
            decoration: BoxDecoration(
              color: selected ? AppTheme.primaryContainer : _kSurface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: selected ? AppTheme.primary : AppTheme.outlineBorder,
                width: selected ? 2 : 1,
              ),
              boxShadow: selected
                  ? [
                      BoxShadow(
                        color: AppTheme.primary.withValues(alpha: .18),
                        blurRadius: 8,
                        offset: const Offset(0, 3),
                      ),
                    ]
                  : null,
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.insert_drive_file_rounded,
                  color: selected ? AppTheme.primary : AppTheme.mutedText,
                  size: 26,
                ),
                const SizedBox(height: 5),
                Text(
                  'Pg ${i + 1}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: selected ? AppTheme.primary : AppTheme.mutedText,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (_files.length > 1)
          Positioned(
            top: -7,
            right: -7,
            child: GestureDetector(
              onTap: () => _removePage(i),
              child: Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  color: AppTheme.error,
                  shape: BoxShape.circle,
                  border: Border.all(color: _kSurface, width: 1.5),
                  boxShadow: [
                    BoxShadow(
                      color: AppTheme.error.withValues(alpha: .3),
                      blurRadius: 4,
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.close_rounded,
                  size: 12,
                  color: Colors.white,
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _addPageButton() => GestureDetector(
    onTap: _addPage,
    child: Container(
      width: _kThumbnailW,
      height: _kThumbnailH,
      decoration: BoxDecoration(
        color: _kSurface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: AppTheme.primary,
          style: BorderStyle.solid,
          width: 1.5,
        ),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: const [
          Icon(Icons.add_rounded, color: AppTheme.primary, size: 26),
          SizedBox(height: 4),
          Text(
            'Add Page',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppTheme.primary,
            ),
          ),
        ],
      ),
    ),
  );

  // ── Submit bar ─────────────────────────────────────────────────────────────

  Widget _submitBar() => SafeArea(
    top: false,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      child: SizedBox(
        width: double.infinity,
        height: 50,
        child: ElevatedButton.icon(
          onPressed: _isSubmitting ? null : _submit,
          icon: _isSubmitting
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Icon(Icons.send_rounded, size: 18),
          label: Text(
            _isSubmitting
                ? 'Submitting to Pharmacist…'
                : 'Submit for Pharmacist Review',
          ),
        ),
      ),
    ),
  );

  // ── Helpers ────────────────────────────────────────────────────────────────

  String _formatBytes(int bytes) {
    if (bytes >= 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    if (bytes >= 1024) {
      return '${(bytes / 1024).toStringAsFixed(0)} KB';
    }
    return '$bytes B';
  }

  void _selectFile(int index) {
    if (index == _selectedPage) return;
    setState(() {
      _selectedPage = index;
      _selectedPdfPage = 0;
    });
    if (_pdfPageController.hasClients) {
      _pdfPageController.jumpToPage(0);
    }
  }

  Widget _previewSection() {
    final file = _files[_selectedPage];
    if (_isImage) {
      if (file.bytes != null) {
        return AspectRatio(
          aspectRatio: .78,
          child: Image.memory(
            file.bytes!,
            fit: BoxFit.contain,
            errorBuilder: (_, _, _) => _placeholder(),
          ),
        );
      }
      if (!kIsWeb && file.path != null) {
        return AspectRatio(
          aspectRatio: .78,
          child: Image.file(
            File(file.path!),
            fit: BoxFit.contain,
            errorBuilder: (_, _, _) => _placeholder(),
          ),
        );
      }
    }

    if (_pdfPagesFutures[_selectedPage] case final pagesFuture?) {
      return FutureBuilder<List<Uint8List>>(
        future: pagesFuture,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return AspectRatio(
              aspectRatio: .78,
              child: _previewMessage(
                'Could not render this PDF.\nYou can still submit it for pharmacist review.',
              ),
            );
          }
          if (!snapshot.hasData) {
            return const AspectRatio(
              aspectRatio: .78,
              child: Center(
                child: CircularProgressIndicator(
                  color: AppTheme.primary,
                  strokeWidth: 2,
                ),
              ),
            );
          }
          final pages = snapshot.data!;
          if (pages.isEmpty) {
            return AspectRatio(
              aspectRatio: .78,
              child: _previewMessage(
                'Could not render this PDF.\nYou can still submit it for pharmacist review.',
              ),
            );
          }
          if (pages.length == 1) {
            return AspectRatio(
              aspectRatio: .78,
              child: Image.memory(pages.first, fit: BoxFit.contain),
            );
          }

          final currentPdfPage = _selectedPdfPage.clamp(0, pages.length - 1);
          return Column(
            children: [
              AspectRatio(
                aspectRatio: .78,
                child: PageView.builder(
                  controller: _pdfPageController,
                  itemCount: pages.length,
                  onPageChanged: (pageIndex) {
                    setState(() => _selectedPdfPage = pageIndex);
                  },
                  itemBuilder: (_, pageIndex) => Image.memory(
                    pages[pageIndex],
                    fit: BoxFit.contain,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: const BoxDecoration(
                  color: Color(0xFFF6FBFD),
                  border: Border(top: BorderSide(color: AppTheme.outlineBorder)),
                ),
                child: Row(
                  children: [
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: 'Previous PDF page',
                      onPressed: currentPdfPage > 0
                          ? () => _pdfPageController.previousPage(
                                duration: const Duration(milliseconds: 220),
                                curve: Curves.easeOut,
                              )
                          : null,
                      icon: const Icon(Icons.chevron_left_rounded),
                    ),
                    Expanded(
                      child: Column(
                        children: [
                          Text(
                            'PDF Page ${currentPdfPage + 1} of ${pages.length}',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.primaryDark,
                            ),
                          ),
                          const SizedBox(height: 2),
                          const Text(
                            'Swipe left/right • All pages submitted together',
                            style: TextStyle(
                              fontSize: 12,
                              color: AppTheme.mutedText,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: 'Next PDF page',
                      onPressed: currentPdfPage < pages.length - 1
                          ? () => _pdfPageController.nextPage(
                                duration: const Duration(milliseconds: 220),
                                curve: Curves.easeOut,
                              )
                          : null,
                      icon: const Icon(Icons.chevron_right_rounded),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      );
    }

    return AspectRatio(aspectRatio: .78, child: _placeholder());
  }

  Future<List<Uint8List>>? _loadPdfPages(PlatformFile file) {
    if (!file.name.toLowerCase().endsWith('.pdf')) {
      return null;
    }
    return () async {
      Uint8List? bytes = file.bytes;
      if (bytes == null && !kIsWeb && file.path != null) {
        bytes = await File(file.path!).readAsBytes();
      }
      if (bytes == null) return <Uint8List>[];

      final pages = <Uint8List>[];
      await for (final raster in Printing.raster(bytes, dpi: 150)) {
        pages.add(await raster.toPng());
        if (pages.length >= _maxPreviewPdfPages) break;
      }
      return pages;
    }();
  }

  Widget _previewMessage(String message) => Container(
    color: _kBg,
    alignment: Alignment.center,
    padding: const EdgeInsets.all(24),
    child: Text(
      message,
      textAlign: TextAlign.center,
      style: const TextStyle(color: AppTheme.mutedText, height: 1.5),
    ),
  );

  Widget _placeholder() => Container(
    color: AppTheme.primaryContainer,
    alignment: Alignment.center,
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: const [
        Icon(Icons.description_rounded, size: 52, color: AppTheme.primary),
        SizedBox(height: 12),
        Text(
          'Document Preview',
          style: TextStyle(
            fontWeight: FontWeight.w600,
            color: AppTheme.primary,
            fontSize: 13,
          ),
        ),
        SizedBox(height: 4),
        Text(
          'Preview not available for this file type',
          style: TextStyle(fontSize: 12, color: AppTheme.mutedText),
        ),
      ],
    ),
  );

  Future<void> _addPage() async {
    final file = await showPrescriptionUploadSheet(context);
    if (!mounted || file == null) return;
    setState(() {
      _files.add(file);
      _pdfPagesFutures.add(_loadPdfPages(file));
      _selectedPage = _files.length - 1;
      _selectedPdfPage = 0;
    });
    if (_pdfPageController.hasClients) {
      _pdfPageController.jumpToPage(0);
    }
  }

  void _removePage(int i) {
    setState(() {
      _files.removeAt(i);
      _pdfPagesFutures.removeAt(i);
      if (_selectedPage >= _files.length) _selectedPage = _files.length - 1;
      _selectedPdfPage = 0;
    });
    if (_pdfPageController.hasClients) {
      _pdfPageController.jumpToPage(0);
    }
  }

  Future<void> _submit() async {
    if (_files.isEmpty || _isSubmitting) return;

    final primaryFile = _files[_selectedPage.clamp(0, _files.length - 1)];
    if (primaryFile.size > _maxFileSizeBytes) {
      AppToast.error(context, 'Prescription file must be 10 MB or smaller.');
      return;
    }

    setState(() => _isSubmitting = true);

    final isPdf = primaryFile.extension?.toLowerCase() == 'pdf' ||
        primaryFile.name.toLowerCase().endsWith('.pdf');
    final patientName = widget.patientName.trim().isNotEmpty
        ? widget.patientName.trim()
        : 'Customer';

    String rxId = 'rx_${DateTime.now().millisecondsSinceEpoch}';

    try {
      if (ApiService.token != null) {
        final effectiveCustomerId = ApiService.currentCustomerId ??
            context.read<AuthProvider?>()?.userId;

        final res = await ApiService.uploadPrescription(
          customerId: effectiveCustomerId,
          patientName: patientName,
          prescriptionDate: DateTime.now(),
          documentUrl: primaryFile.path ?? 'https://res.cloudinary.com/demo/sample_rx.pdf',
          fileSize: primaryFile.size,
          mimeType: isPdf ? 'application/pdf' : 'image/jpeg',
        );

        if (res != null) {
          final doc = res['prescription'] ?? res['data'] ?? res;
          if (doc is Map) {
            final serverId = doc['prescriptionId'] ?? doc['_id'] ?? doc['id'] ?? doc['rxId'];
            if (serverId != null && serverId.toString().trim().isNotEmpty) {
              rxId = serverId.toString().trim();
            }
          }
          if (rxId.startsWith('rx_')) {
            final topId = res['prescriptionId'] ?? res['_id'] ?? res['id'] ?? res['rxId'];
            if (topId != null && topId.toString().trim().isNotEmpty) {
              rxId = topId.toString().trim();
            }
          }
        }
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSubmitting = false);
      final message = e is Failure
          ? e.message
          : e.toString().replaceAll('Exception: ', '').replaceAll('ValidationFailure: ', '');
      AppToast.error(context, 'Upload failed: $message');
      return;
    }

    if (!mounted) return;

    // Create canonical domain model
    final newPrescription = Prescription(
      id: rxId,
      source: 'upload',
      status: PrescriptionStatus.underReview,
      fileName: primaryFile.name,
      mime: isPdf ? 'application/pdf' : 'image/jpeg',
      sizeBytes: primaryFile.size,
      remoteUrl: primaryFile.path,
      patientName: patientName,
      patientId: widget.patientId,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );

    // Atomically register in PrescriptionProvider
    final rxProvider = context.read<PrescriptionProvider?>();
    rxProvider?.addPrescription(newPrescription);

    setState(() => _isSubmitting = false);

    // Navigate to acknowledgement screen
    await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => PrescriptionSubmitted(
          files: _files,
          prescriptionId: rxId,
        ),
      ),
    );

    if (!mounted) return;
    Navigator.pop<Prescription>(context, newPrescription);
  }
}

// ── Submitted screen ─────────────────────────────────────────────────────────

class PrescriptionSubmitted extends StatelessWidget {
  final List<PlatformFile> files;
  final String? prescriptionId;

  const PrescriptionSubmitted({
    super.key,
    required this.files,
    this.prescriptionId,
  });

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: _kBg,
    body: SafeArea(
      child: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 32, 20, 24),
              children: [
                // Success icon
                Center(
                  child: Container(
                    width: 88,
                    height: 88,
                    decoration: const BoxDecoration(
                      color: Color(0xFFE2F7F6),
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: Container(
                      width: 48,
                      height: 48,
                      decoration: const BoxDecoration(
                        color: AppTheme.primary,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.check_rounded,
                        color: Colors.white,
                        size: 28,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                const Text(
                  'Prescription Submitted',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.text,
                    letterSpacing: -0.4,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Our licensed pharmacists are reviewing your prescription.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    color: AppTheme.mutedText,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 16),
                // ETA badge
                Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.infoBg,
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(
                        color: AppTheme.infoText.withValues(alpha: .2),
                      ),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.schedule_rounded,
                          size: 14,
                          color: AppTheme.infoText,
                        ),
                        SizedBox(width: 6),
                        Text(
                          'Average review time: 30–45 minutes',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppTheme.infoText,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (prescriptionId != null && prescriptionId!.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: AppTheme.outlineBorder),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.tag_rounded,
                            size: 13,
                            color: AppTheme.primary,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'Rx Ref: $prescriptionId',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.primaryDark,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 24),
                // Tracker card
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: _kSurface,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: AppTheme.outlineBorder),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: .04),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: const [
                      Text(
                        'Verification Tracker',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                          color: AppTheme.text,
                        ),
                      ),
                      SizedBox(height: 16),
                      _TrackerStep(
                        icon: Icons.check_rounded,
                        title: 'Prescription Uploaded',
                        done: true,
                      ),
                      _TrackerStep(
                        icon: Icons.biotech_rounded,
                        title: 'Under Pharmacist Review',
                        active: true,
                      ),
                      _TrackerStep(
                        icon: Icons.shopping_bag_rounded,
                        title: 'Medicines Added to Cart',
                      ),
                      _TrackerStep(
                        icon: Icons.credit_card_rounded,
                        title: 'Order Ready for Payment',
                        isLast: true,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          // Bottom actions
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              child: Column(
                children: [
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton.icon(
                      onPressed: () => Navigator.pop(context, true),
                      icon: const Icon(Icons.assignment_outlined, size: 18),
                      label: const Text('Track Pharmacist Review'),
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: OutlinedButton.icon(
                      onPressed: () => Navigator.pop(context, true),
                      icon: const Icon(Icons.storefront_outlined, size: 18),
                      label: const Text('Browse Products While You Wait'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

// ── Tracker step ─────────────────────────────────────────────────────────────

class _TrackerStep extends StatelessWidget {
  final IconData icon;
  final String title;
  final bool done;
  final bool active;
  final bool isLast;

  const _TrackerStep({
    required this.icon,
    required this.title,
    this.done = false,
    this.active = false,
    this.isLast = false,
  });

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      // Icon + connector line
      Column(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: done
                  ? AppTheme.successBg
                  : active
                  ? AppTheme.primaryContainer
                  : AppTheme.mutedBg,
              border: Border.all(
                color: done
                    ? AppTheme.successText
                    : active
                    ? AppTheme.primary
                    : AppTheme.outlineBorder,
                width: active ? 2 : 1,
              ),
            ),
            child: Icon(
              icon,
              size: 16,
              color: done
                  ? AppTheme.successText
                  : active
                  ? AppTheme.primary
                  : AppTheme.textDisabled,
            ),
          ),
          if (!isLast)
            Container(
              width: 1.5,
              height: 22,
              color: done
                  ? AppTheme.successText.withValues(alpha: .3)
                  : AppTheme.outlineBorder,
            ),
        ],
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Padding(
          padding: const EdgeInsets.only(top: 7),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: done || active
                          ? FontWeight.w600
                          : FontWeight.normal,
                      color: done || active
                          ? AppTheme.text
                          : AppTheme.textDisabled,
                    ),
                  ),
                  if (active)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: AppTheme.primaryContainer,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Text(
                        'In Progress',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.primary,
                          letterSpacing: 0.3,
                        ),
                      ),
                    ),
                ],
              ),
              if (!isLast) const SizedBox(height: 22),
            ],
          ),
        ),
      ),
    ],
  );
}
