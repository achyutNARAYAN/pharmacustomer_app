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
    this.isAvailable = true,
    this.stockQuantity,
    this.isActive = true,
  });

  bool get isInjectable =>
      isInjectableDosageForm(dosageForm) || isInjectableDosageForm(name);

  /// Canonical price in integer paise for exact filtering and sorting.
  int get effectivePricePaise {
    if (mrpPaise != null && mrpPaise! > 0) return mrpPaise!;
    final cleaned = price.replaceAll('₹', '').replaceAll(',', '').trim();
    final parsed = double.tryParse(cleaned);
    if (parsed == null || parsed <= 0) return 0;
    return (parsed * 100).round();
  }

  factory Medicine.fromJson(Map<String, dynamic> json) {
    final mrpPaiseVal = (json['mrpPaise'] as num?)?.toInt() ?? 0;
    final priceRupees = (mrpPaiseVal > 0)
        ? (mrpPaiseVal / 100).toStringAsFixed(2)
        : (json['price']?.toString() ?? '0.00');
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

    return Medicine(
      id: parsedIdStr,
      medicineCode: parsedCode,
      name: parsedName,
      description: desc,
      price: priceRupees,
      mrp: priceRupees,
      discount: json['discount']?.toString() ?? 'Best Price',
      badge: isRx ? formatScheduleLabel(scheduleVal) : 'OTC',
      requiresPrescription: isRx,
      tag: json['packSize']?.toString() ?? json['tag']?.toString() ?? '1 Unit',
      category: json['category']?.toString(),
      subCategory: json['subCategory']?.toString(),
      brand: brandVal,
      genericName: generic,
      composition: json['composition']?.toString(),
      dosageForm: json['dosageForm']?.toString(),
      manufacturer: json['manufacturer']?.toString(),
      mrpPaise: mrpPaiseVal,
      schedule: scheduleVal,
      imageUrl: MedicineImages.resolve(
        backendUrl: backendImg,
        medicineCode: parsedCode,
        id: parsedIdStr,
        name: parsedName,
      ),
      isAvailable: effectiveAvailable,
      stockQuantity: parsedStockQty,
      isActive: parsedIsActive,
    );
  }
}

