sealed class ApiException implements Exception {
  final int? statusCode;
  final String code;
  final String message;
  final Object? details;

  const ApiException({
    this.statusCode,
    required this.code,
    required this.message,
    this.details,
  });

  @override
  String toString() => 'ApiException($statusCode, $code): $message';
}

final class NetworkOfflineException extends ApiException {
  const NetworkOfflineException({
    super.code = 'network_offline',
    super.message = 'Sem conexão com o servidor. Verifique sua rede e tente novamente.',
    super.details,
  });
}

final class UnauthorizedException extends ApiException {
  const UnauthorizedException({
    super.statusCode = 401,
    super.code = 'token_invalid',
    super.message = 'Autenticação necessária.',
    super.details,
  });
}

final class ForbiddenException extends ApiException {
  const ForbiddenException({
    super.statusCode = 403,
    super.code = 'insufficient_permissions',
    super.message = 'Acesso negado.',
    super.details,
  });
}

final class NotFoundException extends ApiException {
  const NotFoundException({
    super.statusCode = 404,
    super.code = 'resource_not_found',
    super.message = 'Recurso não encontrado.',
    super.details,
  });
}

final class ConflictException extends ApiException {
  const ConflictException({
    super.statusCode = 409,
    super.code = 'conflict',
    super.message = 'Conflito ao processar a requisição.',
    super.details,
  });
}

final class ValidationException extends ApiException {
  const ValidationException({
    super.statusCode = 422,
    super.code = 'validation_error',
    super.message = 'Erro de validação nos dados enviados.',
    super.details,
  });
}

final class ServerException extends ApiException {
  const ServerException({
    super.statusCode = 500,
    super.code = 'internal_server_error',
    super.message = 'Erro interno do servidor.',
    super.details,
  });
}
