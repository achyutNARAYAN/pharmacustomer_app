import '../constants/medicine_images.dart';

/// Converts raw backend drug-schedule codes (e.g. `SCHEDULE_H`) into
/// human-readable UI labels so API enums never leak to customers.
String formatScheduleLabel(String? raw) {
  final normalized = (raw ?? '').trim().toUpperCase().replaceAll(' ', '_');
  return switch (normalized) {
    'SCHEDULE_H' => 'Rx · Schedule H',
    'SCHEDULE_H1' => 'Rx · Schedule H1',
    'SCHEDULE_X' => 'Rx · Schedule X',
    'SCHEDULE_G' => 'Rx · Schedule G',
    'OTC' || '' => 'Rx',
    _ => 'Rx',
  };
}

/// Returns true when a medicine dosage form or name indicates an injectable.
bool isInjectableDosageForm(String? value) {
  final lower = (value ?? '').trim().toLowerCase();
  if (lower.isEmpty) return false;
  return lower.contains('inject') ||
      lower.contains('vial') ||
      lower.contains('ampoule') ||
      lower.contains('infusion');
}

class Medicine {
  final String? id;
  final String? medicineCode;
  final String name;
  final String description;
  final String price;
  final String mrp;
  final String discount;
  final String badge;
  final bool requiresPrescription;
  final String? deliveryNote;
  final String? tag; // e.g. "Strip of 15"
  final String? category;
  final String? subCategory;
  final String? brand;
  final String? genericName;
  final String? composition;
  final String? dosageForm;
  final String? manufacturer;
  final int? mrpPaise;
  final String? schedule;
  final String? imageUrl;
  final List<String> images;
  final List<String?> imageAlts;
  final String? uses;
  final String? sideEffects;
  final String? storage;
  final String? expiry;
  final String? soldBy;
  final List<Medicine> substitutes;
  final bool isAvailable;
  final int? stockQuantity;
  final bool isActive;

  const Medicine({
    this.id,
    this.medicineCode,
    required this.name,
    required this.description,
    required this.price,
    required this.mrp,
    required this.discount,
    required this.badge,
    required this.requiresPrescription,
    this.deliveryNote,
    this.tag,
    this.category,
    this.subCategory,
    this.brand,
    this.genericName,
    this.composition,
    this.dosageForm,
    this.manufacturer,
    this.mrpPaise,
    this.schedule,
    this.imageUrl,
    this.images = const [],
    this.imageAlts = const [],
    this.uses,
    this.sideEffects,
    this.storage,
    this.expiry,
    this.soldBy,
    this.substitutes = const [],
    this.isAvailable = true,
    this.stockQuantity,
    this.isActive = true,
  });

  /// Returns up to 8 ordered product images, falling back to [imageUrl] when
  /// the backend has not yet migrated to the `images` array contract.
  List<String> get resolvedImages {
    final valid = images
        .map((u) => u.trim())
        .where((u) => u.isNotEmpty)
        .take(8)
        .toList();
    if (valid.isNotEmpty) return valid;
    final single = imageUrl?.trim();
    if (single != null && single.isNotEmpty) return [single];
    return const [];
  }

  /// True when numeric MRP is strictly higher than the selling price.
  bool get hasDiscount {
    final s = double.tryParse(price.replaceAll('₹', '').replaceAll(',', '').trim()) ?? 0;
    final m = double.tryParse(mrp.replaceAll('₹', '').replaceAll(',', '').trim()) ?? 0;
    return m > s && s > 0;
  }

  /// Rounded percentage discount off MRP when strictly greater than selling price.
  int? get discountPercent {
    final s = effectivePricePaise;
    final mParsed = double.tryParse(mrp.replaceAll('₹', '').replaceAll(',', '').trim());
    final m = (mParsed != null && mParsed > 0)
        ? (mParsed * 100).round()
        : (mrpPaise ?? 0);
    if (m <= s || s <= 0) return null;
    final pct = (((m - s) / m) * 100).round();
    return pct >= 1 ? pct : null;
  }

  /// Compact rupee display omitting `.00` for whole-rupee prices (e.g. `₹18`).
  static String formatCompactRupees(String raw) {
    final cleaned = raw.replaceAll('₹', '').replaceAll(',', '').trim();
    final parsed = double.tryParse(cleaned);
    if (parsed == null) {
      return raw.startsWith('₹') ? raw : '₹$raw';
    }
    if ((parsed - parsed.roundToDouble()).abs() < 0.005) {
      return '₹${parsed.round()}';
    }
    return '₹${parsed.toStringAsFixed(2)}';
  }

  String get formattedPriceCompact => formatCompactRupees(price);
  String get formattedMrpCompact => formatCompactRupees(mrp);

  bool get isInjectable =>
      isInjectableDosageForm(dosageForm) || isInjectableDosageForm(name);

  /// Canonical price in integer paise for exact filtering and sorting.
  int get effectivePricePaise {
    final parsed = double.tryParse(
      price.replaceAll('₹', '').replaceAll(',', '').trim(),
    );
    if (parsed != null && parsed > 0) return (parsed * 100).round();
    if (mrpPaise != null && mrpPaise! > 0) return mrpPaise!;
    return 0;
  }

  static String? _nonEmptyString(dynamic value) {
    final s = value?.toString().trim();
    return (s != null && s.isNotEmpty) ? s : null;
  }

  factory Medicine.fromJson(Map<String, dynamic> json) {
    final mrpPaiseVal = (json['mrpPaise'] as num?)?.toInt() ?? 0;
    final sellingPaiseVal = (json['sellingPricePaise'] as num?)?.toInt() ??
        (json['platformPricePaise'] as num?)?.toInt() ??
        (json['pricePaise'] as num?)?.toInt() ??
        mrpPaiseVal;
    final priceRupees = (sellingPaiseVal > 0)
        ? (sellingPaiseVal / 100).toStringAsFixed(2)
        : (json['price']?.toString() ?? '0.00');
    final mrpRupees = (mrpPaiseVal > 0)
        ? (mrpPaiseVal / 100).toStringAsFixed(2)
        : (json['mrp']?.toString() ?? priceRupees);
    final isRx = json['isPrescriptionRequired'] as bool? ?? false;
    final scheduleVal = json['schedule'] as String? ?? (isRx ? 'SCHEDULE_H' : 'OTC');
    final generic = json['genericName']?.toString();
    final brandVal = json['brand']?.toString();
    final descParts = [
      if (generic != null && generic.isNotEmpty) generic,
      if (brandVal != null && brandVal.isNotEmpty) brandVal,
    ];
    final desc = descParts.isNotEmpty
        ? descParts.join(' • ')
        : (json['description']?.toString() ?? '');

    final rawId = json['_id'] ?? json['id'] ?? json['medicineId'];
    final parsedId = (rawId is Map)
        ? (rawId[r'$oid'] ?? rawId['_id'] ?? rawId['id'])
        : rawId;

    final parsedCode = json['medicineCode']?.toString();
    final parsedName = json['name']?.toString() ?? '';
    final parsedIdStr = parsedId?.toString();
    final backendImg = json['imageUrl']?.toString() ??
        json['image']?.toString() ??
        json['thumbnail']?.toString();
    final rawImages = json['images'];
    final parsedImages = <String>[
      if (rawImages is List)
        for (final entry in rawImages)
          if (entry != null && entry.toString().trim().isNotEmpty)
            entry.toString().trim(),
    ].take(8).toList();
    final rawAlts = json['image_alts'] ?? json['imageAlts'];
    final parsedAlts = <String?>[
      if (rawAlts is List)
        for (final entry in rawAlts) _nonEmptyString(entry),
    ];
    final rawSubs = json['substitutes'];
    final parsedSubs = <Medicine>[
      if (rawSubs is List)
        for (final entry in rawSubs)
          if (entry is Map<String, dynamic>) Medicine.fromJson(entry),
    ];

    final resolvedSingleImage = MedicineImages.resolve(
      backendUrl: backendImg ?? (parsedImages.isNotEmpty ? parsedImages.first : null),
      medicineCode: parsedCode,
      id: parsedIdStr,
      name: parsedName,
    );

    final parsedIsActive =
        json['isActive'] is bool ? json['isActive'] as bool : true;
    final parsedStockQty = (json['stockQuantity'] as num?)?.toInt() ??
        (json['stock'] as num?)?.toInt();
    final parsedInStock =
        json['inStock'] is bool ? json['inStock'] as bool : null;
    final parsedIsAvailable =
        json['isAvailable'] is bool ? json['isAvailable'] as bool : null;
    final effectiveAvailable = parsedIsActive &&
        (parsedIsAvailable ?? true) &&
        (parsedInStock ?? true) &&
        (parsedStockQty == null || parsedStockQty > 0);

    final rawPack = json['packSize']?.toString().trim() ??
        json['tag']?.toString().trim() ??
        '';

    return Medicine(
      id: parsedIdStr,
      medicineCode: parsedCode,
      name: parsedName,
      description: desc,
      price: priceRupees,
      mrp: mrpRupees,
      discount: json['discount']?.toString() ?? 'Best Price',
      badge: isRx ? formatScheduleLabel(scheduleVal) : 'OTC',
      requiresPrescription: isRx,
      tag: rawPack,
      category: json['category']?.toString(),
      subCategory: json['subCategory']?.toString(),
      brand: brandVal,
      genericName: generic,
      composition: json['composition']?.toString(),
      dosageForm: json['dosageForm']?.toString(),
      manufacturer: json['manufacturer']?.toString(),
      mrpPaise: mrpPaiseVal,
      schedule: scheduleVal,
      imageUrl: resolvedSingleImage,
      images: parsedImages,
      imageAlts: parsedAlts,
      uses: _nonEmptyString(json['uses'] ?? json['indication']),
      sideEffects: _nonEmptyString(json['sideEffects'] ?? json['side_effects']),
      storage: _nonEmptyString(json['storage'] ?? json['storageInstructions']),
      expiry: _nonEmptyString(json['expiry'] ?? json['expiryDate']),
      soldBy: _nonEmptyString(json['soldBy'] ?? json['sold_by'] ?? json['sellerName']),
      substitutes: parsedSubs,
      isAvailable: effectiveAvailable,
      stockQuantity: parsedStockQty,
      isActive: parsedIsActive,
    );
  }
}

