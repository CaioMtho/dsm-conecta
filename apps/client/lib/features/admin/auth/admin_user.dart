enum AdminRole {
  editor('editor', 'Editor'),
  coordenador('coordenador', 'Coordenador');

  final String apiValue;
  final String label;

  const AdminRole(this.apiValue, this.label);

  static AdminRole fromApi(String raw) {
    return switch (raw.trim().toLowerCase()) {
      'coordenador' => AdminRole.coordenador,
      'editor' => AdminRole.editor,
      _ => throw FormatException('Papel administrativo desconhecido: $raw'),
    };
  }
}

class AdminUser {
  final String id;
  final String email;
  final String name;
  final AdminRole role;
  final bool isActive;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  const AdminUser({
    required this.id,
    required this.email,
    required this.name,
    required this.role,
    required this.isActive,
    this.createdAt,
    this.updatedAt,
  });

  bool get isCoordinator => role == AdminRole.coordenador;

  factory AdminUser.fromJson(Map<String, dynamic> json) {
    return AdminUser(
      id: json['id'].toString(),
      email: json['email'] as String,
      name: json['name'] as String,
      role: AdminRole.fromApi(json['role'] as String),
      isActive: json['is_active'] as bool? ?? true,
      createdAt: _parseDateTime(json['created_at']),
      updatedAt: _parseDateTime(json['updated_at']),
    );
  }

  static DateTime? _parseDateTime(Object? raw) {
    if (raw is String && raw.isNotEmpty) {
      return DateTime.tryParse(raw);
    }
    return null;
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is AdminUser &&
            other.id == id &&
            other.email == email &&
            other.name == name &&
            other.role == role &&
            other.isActive == isActive &&
            other.createdAt == createdAt &&
            other.updatedAt == updatedAt);
  }

  @override
  int get hashCode =>
      Object.hash(id, email, name, role, isActive, createdAt, updatedAt);
}

class AuthTokenResponse {
  final String accessToken;
  final String tokenType;
  final int expiresIn;
  final AdminUser user;

  const AuthTokenResponse({
    required this.accessToken,
    required this.tokenType,
    required this.expiresIn,
    required this.user,
  });

  factory AuthTokenResponse.fromJson(Map<String, dynamic> json) {
    return AuthTokenResponse(
      accessToken: json['access_token'] as String,
      tokenType: json['token_type'] as String? ?? 'bearer',
      expiresIn: (json['expires_in'] as num).toInt(),
      user: AdminUser.fromJson(
        Map<String, dynamic>.from(json['user'] as Map),
      ),
    );
  }
}
