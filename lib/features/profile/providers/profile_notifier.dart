import 'dart:async';
import 'package:flutter/foundation.dart';
import '../../../core/services/api_service.dart';
import '../repositories/profile_repository.dart';
import '../../../core/providers/load_status.dart';

class ProfileNotifier extends ChangeNotifier {
  final ProfileRepository? _repository;

  String _userId = '';
  String name = '';
  String phoneNumber = '';
  String email = '';
  String address = '';
  String workAddress = '';
  String parentsAddress = '';
  String? profileImagePath;

  LoadStatus _status = LoadStatus.uninitialized;
  bool _disposed = false;
  Future<void>? _inFlightSync;

  ProfileNotifier([this._repository, UserProfile? initial]) {
    if (initial != null) {
      _applyProfile(initial);
      _status = LoadStatus.ready;
    }
  }

  LoadStatus get status => _status;

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  void _applyProfile(UserProfile p) {
    _userId = p.id;
    name = p.name;
    phoneNumber = p.phoneNumber;
    email = p.email;
    address = p.address;
    workAddress = p.workAddress;
    parentsAddress = p.parentsAddress;
    profileImagePath = p.profileImagePath;
  }

  UserProfile _toProfile() {
    return UserProfile(
      id: _userId,
      name: name,
      phoneNumber: phoneNumber,
      email: email,
      address: address,
      workAddress: workAddress,
      parentsAddress: parentsAddress,
      profileImagePath: profileImagePath,
      updatedAt: DateTime.now().toUtc(),
    );
  }

  void _schedulePersist() {
    if (_repository != null && _userId.isNotEmpty) {
      _repository.schedulePersist(_toProfile());
    }
  }

  void initialize({
    required String name,
    required String phoneNumber,
    required String email,
    required String address,
    required String workAddress,
    required String parentsAddress,
    String? profileImagePath,
  }) {
    this.name = name;
    this.phoneNumber = phoneNumber;
    this.email = email;
    this.address = address;
    this.workAddress = workAddress;
    this.parentsAddress = parentsAddress;
    this.profileImagePath = profileImagePath;
  }

  void update({
    required String name,
    required String phoneNumber,
    required String email,
    required String address,
    required String workAddress,
    required String parentsAddress,
    String? profileImagePath,
  }) {
    initialize(
      name: name,
      phoneNumber: phoneNumber,
      email: email,
      address: address,
      workAddress: workAddress,
      parentsAddress: parentsAddress,
      profileImagePath: profileImagePath,
    );
    _schedulePersist();
    _safeNotify();

    if (ApiService.token != null) {
      final custId = _userId.isNotEmpty ? _userId : ApiService.currentCustomerId;
      ApiService.updateCustomerProfile(custId, fullName: name, email: email)
          .then((response) {
        if (response is Map<String, dynamic>) {
          final data = response['data'] is Map<String, dynamic>
              ? response['data'] as Map<String, dynamic>
              : response;
          ApiService.setCachedCustomerProfile(data);
          _applyRemoteMap(data);
          _schedulePersist();
          _safeNotify();
        }
      }).catchError((_) {
        // Keep the locally edited values visible if the network request fails.
        // The user can retry by saving again.
        _schedulePersist();
      });
    }
  }

  void setName(String val) {
    name = val;
    _schedulePersist();
    _safeNotify();
  }

  void setPhone(String val) {
    phoneNumber = val;
    _schedulePersist();
    _safeNotify();
  }

  void setEmail(String val) {
    email = val;
    _schedulePersist();
    _safeNotify();
  }

  void setAddress(String val) {
    address = val;
    _schedulePersist();
    _safeNotify();
  }

  void updateAddress(String label, String value) {
    if (label == 'Home') address = value;
    if (label == 'Work / Office') workAddress = value;
    if (label == 'Parents’ Home') parentsAddress = value;
    _schedulePersist();
    _safeNotify();
  }

  Future<void> init({bool forceRemote = false}) async {
    if (_repository == null || _userId.isEmpty) {
      _status = LoadStatus.ready;
      _safeNotify();
      return;
    }
    _status = LoadStatus.hydrating;
    _safeNotify();

    final profile = await _repository.hydrate(_userId);
    if (profile != null) {
      _applyProfile(profile);
    }

    // If OTP verification already populated ApiService.cachedCustomerProfile,
    // apply it directly and avoid a redundant /profile round-trip on login.
    final cachedRemote = ApiService.cachedCustomerProfile;
    if (!forceRemote && cachedRemote != null) {
      _applyRemoteMap(cachedRemote);
      _status = LoadStatus.ready;
      _safeNotify();
      return;
    }

    await _syncRemoteProfile();
    _status = LoadStatus.ready;
    _safeNotify();
  }

  void _applyRemoteMap(Map<String, dynamic> remote) {
    final remoteName = remote['fullName'] as String?;
    final remoteEmail = remote['email'] as String?;
    final remotePhone = remote['mobileNumber'] as String?;
    if (remoteName != null && remoteName.isNotEmpty) name = remoteName;
    if (remoteEmail != null && remoteEmail.isNotEmpty) email = remoteEmail;
    if (remotePhone != null && remotePhone.isNotEmpty) phoneNumber = remotePhone;
    if (remote['addresses'] is List && (remote['addresses'] as List).isNotEmpty) {
      final first = (remote['addresses'] as List).first as Map<String, dynamic>?;
      if (first != null && (address.isEmpty || address == 'Set delivery location')) {
        final line1 = first['addressLine1'] ?? '';
        final city = first['city'] ?? '';
        address = [line1, city].where((s) => s.toString().isNotEmpty).join(', ');
      }
    }
    _schedulePersist();
  }

  Future<void> _syncRemoteProfile() {
    if (ApiService.token == null || _userId.isEmpty) return Future.value();
    if (_inFlightSync != null) return _inFlightSync!;

    final future = () async {
      try {
        final remote = await ApiService.getCustomerProfile(_userId);
        if (remote != null) {
          _applyRemoteMap(remote);
        }
      } catch (_) {}
    }();
    _inFlightSync = future;
    future.whenComplete(() {
      if (identical(_inFlightSync, future)) {
        _inFlightSync = null;
      }
    });
    return future;
  }

  void bindUser(String? userId) {
    final nextId = userId ?? '';
    if (_userId == nextId) return;
    _userId = nextId;
    name = '';
    phoneNumber = '';
    email = '';
    address = '';
    workAddress = '';
    parentsAddress = '';
    profileImagePath = null;
    _status = LoadStatus.uninitialized;

    scheduleMicrotask(() async {
      if (_disposed) return;
      await init();
    });
  }

  Future<void> refresh() async {
    await init(forceRemote: true);
  }

  void reset() {
    name = '';
    phoneNumber = '';
    email = '';
    address = '';
    workAddress = '';
    parentsAddress = '';
    profileImagePath = null;
    _userId = '';
    _status = LoadStatus.ready;
    _safeNotify();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
