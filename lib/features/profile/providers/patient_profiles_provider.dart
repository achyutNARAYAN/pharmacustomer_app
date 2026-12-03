import 'package:flutter/foundation.dart';

import '../models/patient_profile.dart';
import '../repositories/patient_repository.dart';

class PatientProfilesProvider extends ChangeNotifier {
  PatientProfilesProvider(this.repository) {
    final initial = repository.cachedProfiles;
    if (initial.isNotEmpty) {
      profiles = initial;
      loading = false;
    }
  }
  final PatientRepository repository;
  String? _userId;
  List<PatientProfile> profiles = const [];
  bool loading = true;
  String? error;
  bool _disposed = false;

  void bindUser(String? userId) {
    if (_userId == userId) return;
    _userId = userId;
    if (userId == null || userId.isEmpty) {
      profiles = const [];
      loading = false;
      error = null;
      _safeNotify();
      return;
    }
    final cached = repository.cachedProfiles;
    if (cached.isNotEmpty) {
      profiles = cached;
      loading = false;
      _safeNotify();
    }
    refresh();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  Future<void> refresh() async {
    if (profiles.isEmpty) {
      loading = true;
      _safeNotify();
    }
    error = null;
    try {
      profiles = await repository.getProfiles();
    } catch (_) {
      error = 'We couldn’t load patient profiles.';
    }
    loading = false;
    _safeNotify();
  }

  Future<void> save(PatientProfile profile, {bool add = false}) async {
    final previous = List<PatientProfile>.from(profiles);
    error = null;
    if (add) {
      profiles = [...profiles, profile];
    } else {
      profiles = [
        for (final p in profiles)
          if (p.id == profile.id) profile else p,
      ];
    }
    _safeNotify();

    try {
      if (add) {
        await repository.addProfile(profile);
      } else {
        await repository.updateProfile(profile);
      }
      await refresh();
    } catch (e) {
      profiles = previous;
      error = 'Could not save patient profile.';
      _safeNotify();
      rethrow;
    }
  }

  Future<void> delete(String id) async {
    final previous = List<PatientProfile>.from(profiles);
    error = null;
    profiles = profiles.where((p) => p.id != id).toList();
    _safeNotify();

    try {
      await repository.deleteProfile(id);
      await refresh();
    } catch (e) {
      profiles = previous;
      error = 'Could not delete patient profile.';
      _safeNotify();
      rethrow;
    }
  }

  Future<void> setDefault(PatientProfile profile) async {
    final previous = List<PatientProfile>.from(profiles);
    error = null;
    profiles = [
      for (final p in profiles) p.copyWith(isDefault: p.id == profile.id),
    ];
    _safeNotify();

    try {
      await Future.wait(
        previous.map(
          (patient) => repository.updateProfile(
            patient.copyWith(isDefault: patient.id == profile.id),
          ),
        ),
      );
      await refresh();
    } catch (e) {
      profiles = previous;
      error = 'Could not update default profile.';
      _safeNotify();
      rethrow;
    }
  }
}
