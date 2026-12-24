/// Typed paths for bundled 3D illustrations and spot artwork.
abstract final class AppAssets {
  static const String shieldPlusPills =
      'assets/images/illustrations/shield_plus_pills.webp';
  static const String rxShieldDoc =
      'assets/images/illustrations/rx_shield_doc.webp';
  static const String heroScooterRider =
      'assets/images/illustrations/hero_scooter_rider.webp';
  static const String rxClipboard =
      'assets/images/illustrations/rx_clipboard.webp';
  static const String doctorThumbsUp =
      'assets/images/illustrations/doctor_thumbs_up.webp';
  static const String bottleShieldHero =
      'assets/images/illustrations/bottle_shield_hero.webp';
}

/// Visual buckets for medicine categories mapped dynamically from backend strings.
enum CategoryVisualKind {
  antibiotics,
  painFever,
  vitamins,
  allergyRespiratory,
  gastro,
  cardiac,
  diabetes,
  derma,
  mentalNeuro,
  allMedicines,
  general,
}
