import 'package:flutter/foundation.dart';
import '../../../core/services/api_service.dart';
import '../models/auth_session.dart';
import '../repositories/auth_repository.dart';

enum AuthStatus {
  unknown,
  authenticated,
  unauthenticated,
  sessionExpired,
}

class AuthProvider extends ChangeNotifier {
  final AuthRepository _repo;
  final Future<void> Function(String userId)? onWipeUser;

  AuthStatus _status = AuthStatus.unknown;
  AuthSession? _session;
  bool _disposed = false;

  AuthProvider(
    this._repo, {
    this.onWipeUser,
    AuthSession? initial,
    AuthStatus initialStatus = AuthStatus.unknown,
  })  : _session = initial,
        _status = initial != null ? AuthStatus.authenticated : initialStatus;

  AuthStatus get status => _status;
  AuthSession? get session => _session;
  String? get userId => _session?.userId;
  bool get isAuthenticated => _status == AuthStatus.authenticated;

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

  Future<void> restore() async {
    final res = await _repo.restoreSession();
    switch (res.status) {
      case RestoreResultStatus.authenticated:
        _session = res.session;
        _status = AuthStatus.authenticated;
        break;
      case RestoreResultStatus.sessionExpired:
        _session = null;
        _status = AuthStatus.sessionExpired;
        break;
      case RestoreResultStatus.unauthenticated:
        _session = null;
        _status = AuthStatus.unauthenticated;
        break;
    }
    _safeNotify();
  }

  Future<void> onOtpSuccess(AuthSession newSession) async {
    final oldUserId = _session?.userId;
    if (oldUserId != null && oldUserId != newSession.userId) {
      // Different user logging in -> wipe previous user data
      await onWipeUser?.call(oldUserId);
    }
    ApiService.setToken(newSession.accessToken);
    if (newSession.userId.isNotEmpty && newSession.userId != 'u_customer') {
      ApiService.setCustomerId(newSession.userId);
    }
    await _repo.saveSession(newSession);
    _session = newSession;
    _status = AuthStatus.authenticated;
    _safeNotify();
  }

  /// Temporary local guest login (no backend token)
  Future<void> loginAsGuest() async {
    final oldUserId = _session?.userId;
    if (oldUserId != null && oldUserId != 'u_guest') {
      await onWipeUser?.call(oldUserId);
    }
    ApiService.setToken(null);
    ApiService.setCustomerId(null);
    ApiService.setCachedCustomerProfile(null);
    final guestSession = AuthSession(
      accessToken: '',
      refreshToken: '',
      accessExpiresAt: DateTime.now().toUtc().add(const Duration(days: 7)),
      userId: 'u_guest',
    );
    await _repo.saveSession(guestSession);
    _session = guestSession;
    _status = AuthStatus.authenticated;
    _safeNotify();
  }

  Future<void> logout() async {
    final uid = _session?.userId;
    ApiService.setToken(null);
    ApiService.setCustomerId(null);
    if (uid != null) {
      await onWipeUser?.call(uid);
    }
    await _repo.clearSession();
    _session = null;
    _status = AuthStatus.unauthenticated;
    _safeNotify();
  }

  /// Passive session expiry
  void onSessionExpired() {
    _session = null;
    _status = AuthStatus.sessionExpired;
    _safeNotify();
  }
}
