class UserFacingException implements Exception {
  final String message;
  final Object? cause;

  const UserFacingException(this.message, {this.cause});

  @override
  String toString() => message;
}

class UserFacingError {
  static String uiMessage(Object? error, {required String action}) {
    if (_usesOperationWording(action)) {
      if (error is UserFacingException) {
        return error.message;
      }

      if (error != null && _isConnectivityOrRefreshError(error)) {
        return 'No se puede continuar sin conexión. Vuelve a conectarte e inténtalo de nuevo.';
      }

      return 'Ha habido un problema al $action. Inténtalo de nuevo.';
    }

    if (error is UserFacingException) {
      return error.message;
    }

    if (error != null && _isConnectivityOrRefreshError(error)) {
      return 'No se ha podido $action sin conexión. Vuelve a conectarte e inténtalo de nuevo.';
    }

    return 'No se ha podido $action en este momento. Inténtalo de nuevo.';
  }

  static String operationMessage(Object error, String operation) {
    if (_isConnectivityOrRefreshError(error)) {
      return 'No se puede continuar sin conexión. Vuelve a conectarte e inténtalo de nuevo.';
    }

    return 'Ha habido un problema al $operation. Inténtalo de nuevo.';
  }

  static String projectLoadMessage(Object error) {
    if (_isConnectivityOrRefreshError(error)) {
      return 'No se ha podido cargar este proyecto sin conexión. Vuelve a conectarte e inténtalo de nuevo.';
    }

    return 'No se ha podido cargar este proyecto en este momento. Inténtalo de nuevo.';
  }

  static bool _isConnectivityOrRefreshError(Object error) {
    final message = error.toString().toLowerCase();

    return message.contains('authretryablefetchexception') ||
        message.contains('failed to fetch') ||
        message.contains('clientexception') ||
        message.contains('socketexception') ||
        message.contains('failed host lookup') ||
        message.contains('network is unreachable') ||
        message.contains('connection reset by peer') ||
        message.contains('connection closed') ||
        message.contains('connection refused') ||
        message.contains('/auth/v1/token?grant_type=refresh_token');
  }

  static bool _usesOperationWording(String action) {
    final normalized = action.trim().toLowerCase();
    if (normalized.isEmpty) return false;

    final firstWord = normalized.split(RegExp(r'\s+')).first;
    return firstWord.endsWith('ing');
  }
}
