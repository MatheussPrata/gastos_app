/// API Endpoints constants
class ApiEndpoints {
  static const String baseUrl = 'https://pratadev.duckdns.org/api';

  // Auth endpoints
  static const String authRegister = '/auth/register';
  static const String authLogin = '/auth/login';
  static const String authRefresh = '/auth/refresh';
  static const String authLogout = '/auth/logout';
  static const String authForgotPassword = '/auth/forgot-password';
  static const String authResetPassword = '/auth/reset-password';
  static const String authMe = '/auth/me';

  // Health endpoints
  static const String health = '/health';
  static const String ready = '/ready';
  static const String live = '/live';

  // Sync endpoints
  /// POST envia os dados pendentes; GET restaura os dados do utilizador.
  static const String sync = '/sync';
  static const String syncDeletions = '/sync/deletions';
  static const String syncStatus = '/sync/status';
  static const String syncPartner = '/sync/partner';

  // Partner connections (sharing between two devices/accounts)
  static const String connections = '/connections';

  // Shared / personal savings vaults ("Cofres")
  static const String vaults = '/vaults';
}

// Storage keys
class StorageKeys {
  static const String accessToken = 'access_token';
  static const String refreshToken = 'refresh_token';
  static const String userId = 'user_id';
  static const String userEmail = 'user_email';
  static const String username = 'username';
  static const String themeMode = 'theme_mode';
  static const String locale = 'locale';
  static const String currency = 'currency';
  static const String firstLaunch = 'first_launch';
  static const String biometricEnabled = 'biometric_enabled';
  static const String isGuestMode = 'is_guest_mode';
}
