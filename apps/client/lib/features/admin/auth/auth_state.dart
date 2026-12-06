import 'admin_user.dart';

enum AuthStatus {
  initial,
  restoring,
  unauthenticated,
  authenticating,
  authenticated,
}

class AuthState {
  static const Object _sentinel = Object();

  final AuthStatus status;
  final AdminUser? user;
  final String? token;
  final String? errorMessage;
  final bool sessionExpired;

  const AuthState({
    required this.status,
    this.user,
    this.token,
    this.errorMessage,
    this.sessionExpired = false,
  });

  const AuthState.initial() : this(status: AuthStatus.initial);

  const AuthState.unauthenticated({
    String? errorMessage,
    bool sessionExpired = false,
  }) : this(
          status: AuthStatus.unauthenticated,
          errorMessage: errorMessage,
          sessionExpired: sessionExpired,
        );

  const AuthState.authenticated({
    required AdminUser user,
    required String token,
  }) : this(
          status: AuthStatus.authenticated,
          user: user,
          token: token,
        );

  bool get isAuthenticated =>
      status == AuthStatus.authenticated && user != null && token != null;

  bool get isCoordinator => isAuthenticated && (user?.isCoordinator ?? false);

  bool get isBusy =>
      status == AuthStatus.authenticating || status == AuthStatus.restoring;

  AuthState copyWith({
    AuthStatus? status,
    Object? user = _sentinel,
    Object? token = _sentinel,
    Object? errorMessage = _sentinel,
    bool? sessionExpired,
  }) {
    return AuthState(
      status: status ?? this.status,
      user: identical(user, _sentinel) ? this.user : user as AdminUser?,
      token: identical(token, _sentinel) ? this.token : token as String?,
      errorMessage: identical(errorMessage, _sentinel)
          ? this.errorMessage
          : errorMessage as String?,
      sessionExpired: sessionExpired ?? this.sessionExpired,
    );
  }
}
