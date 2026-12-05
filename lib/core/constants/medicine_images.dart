/// Maps medicine identifiers/names to local asset paths or `https://...` URLs.
abstract final class MedicineImages {
  /// Keys are lowercase normalized medicine codes, IDs, or names.
  /// Ordered / matched longest-first at runtime so specific strengths (e.g. "losar 50") win over base names.
  static const Map<String, String> byKey = {
    'corex dx syrup': 'assets/images/medicines/corex_dx_syrup.png',
    'corex dx': 'assets/images/medicines/corex_dx_syrup.png',
    'clonotril 0 5': 'assets/images/medicines/clonotril_0_5.png',
    'clonotril': 'assets/images/medicines/clonotril_0_5.png',
    'alprax 0 5': 'assets/images/medicines/alprax_0_5.png',
    'alprax': 'assets/images/medicines/alprax_0_5.png',
    'monocef 1g': 'assets/images/medicines/monocef_1g.png',
    'monocef': 'assets/images/medicines/monocef_1g.png',
    'moxikind cv 625': 'assets/images/medicines/moxikind_cv_625.jpg',
    'moxikind cv': 'assets/images/medicines/moxikind_cv_625.jpg',
    'moxikind': 'assets/images/medicines/moxikind_cv_625.jpg',
    'candid cream': 'assets/images/medicines/candid_cream.jpg',
    'candid': 'assets/images/medicines/candid_cream.jpg',
    'betadine ointment': 'assets/images/medicines/betadine_ointment.png',
    'betadine': 'assets/images/medicines/betadine_ointment.png',
    'nasivion adult': 'assets/images/medicines/nasivion_adult.jpg',
    'nasivion': 'assets/images/medicines/nasivion_adult.jpg',
    'alex syrup': 'assets/images/medicines/alex_syrup.jpg',
    'alex': 'assets/images/medicines/alex_syrup.jpg',
    'ascoril ls': 'assets/images/medicines/ascoril_ls.png',
    'ascoril': 'assets/images/medicines/ascoril_ls.png',
    'digene gel': 'assets/images/medicines/digene_gel.png',
    'digene': 'assets/images/medicines/digene_gel.png',
    'neurobion forte': 'assets/images/medicines/neurobion_forte.png',
    'neurobion': 'assets/images/medicines/neurobion_forte.png',
    'rosuvas 10': 'assets/images/medicines/rosuvas_10.jpg',
    'rosuvas': 'assets/images/medicines/rosuvas_10.jpg',
    'concor 5': 'assets/images/medicines/concor_5.jpg',
    'concor': 'assets/images/medicines/concor_5.jpg',
    'losar 50': 'assets/images/medicines/losar_50.jpg',
    'losar': 'assets/images/medicines/losar_50.jpg',
    'glimy m 1': 'assets/images/medicines/glimy_m1.jpg',
    'glimy m1': 'assets/images/medicines/glimy_m1.jpg',
    'glimy': 'assets/images/medicines/glimy_m1.jpg',
    'glimisave m2': 'assets/images/medicines/glimisave_m2.jpg',
    'glimisave': 'assets/images/medicines/glimisave_m2.jpg',
    'ecosprin av 75': 'assets/images/medicines/ecosprin_av_75.jpg',
    'ecosprin av': 'assets/images/medicines/ecosprin_av_75.jpg',
    'zerodol p': 'assets/images/medicines/zerodol_p.jpg',
    'azee 250': 'assets/images/medicines/azee_250.jpg',
    'clavam 625': 'assets/images/medicines/clavam_625.jpg',
    'rablet 20': 'assets/images/medicines/rablet_20.jpg',
    'calpol 500': 'assets/images/medicines/calpol_500.png',
    'azithral 500': 'assets/images/medicines/azithral_500.png',
    'augmentin 625 duo': 'assets/images/medicines/augmentin_625_duo.jpg',
    'augmentin 625': 'assets/images/medicines/augmentin_625_duo.jpg',
    'dolo 650': 'assets/images/medicines/dolo_650.jpg',
    'volini gel': 'assets/images/medicines/volini_gel.jpg',
    'volini': 'assets/images/medicines/volini_gel.jpg',
    'pan 40': 'assets/images/medicines/pan_40.jpg',
    'd rise 60k': 'assets/images/medicines/d_rise_60k.png',
    'd rise': 'assets/images/medicines/d_rise_60k.png',
  };

  static final List<MapEntry<String, String>> _sortedEntries = () {
    final list = byKey.entries.toList()
      ..sort((a, b) => b.key.length.compareTo(a.key.length));
    return list;
  }();

  static String _normalize(String input) {
    return input
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
        .trim();
  }

  /// Resolves the best image path/URL for a medicine.
  /// Backend-provided [backendUrl] takes priority over the local lookup map.
  static String? resolve({
    String? backendUrl,
    String? medicineCode,
    String? id,
    String? name,
  }) {
    final trimmedBackend = backendUrl?.trim();
    if (trimmedBackend != null && trimmedBackend.isNotEmpty) {
      return trimmedBackend;
    }

    for (final candidate in [medicineCode, id]) {
      final key = candidate?.trim().toLowerCase();
      if (key != null && key.isNotEmpty && byKey.containsKey(key)) {
        return byKey[key];
      }
    }

    if (name != null && name.trim().isNotEmpty) {
      final normName = _normalize(name);
      if (byKey.containsKey(normName)) {
        return byKey[normName];
      }
      // Word-boundary match (longest key first) so "Corex DX Syrup 100ml" matches "corex dx syrup",
      // while unrelated names like "Cephalexin" won't falsely match "alex".
      for (final entry in _sortedEntries) {
        final pattern = RegExp(r'\b' + RegExp.escape(entry.key) + r'\b');
        if (pattern.hasMatch(normName)) {
          return entry.value;
        }
      }
    }

    return null;
  }
}
