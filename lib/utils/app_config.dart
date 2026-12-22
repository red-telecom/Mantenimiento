import 'package:flutter/foundation.dart';

/// Application configuration constants
class AppConfig {
  AppConfig._();

  /// The base URL for the application
  /// This is used for generating invitation links, etc.
  static String get appUrl {
    // En la web, los enlaces usan el dominio que sirve la aplicación.
    if (kIsWeb) {
      return Uri.base.origin;
    }
    if (kDebugMode) {
      return 'http://localhost:8080';
    }
    return 'https://mantenimientored.es';
  }

  /// Generate an invitation URL for the given token
  static String getInvitationUrl(String token) {
    return '$appUrl/invite/$token';
  }
}
