/// Errors that may cross a layer boundary. Data-layer exceptions are converted
/// to these in repositories; presentation never sees `Exception` from `data`.
sealed class Failure implements Exception {
  const Failure(this.message);

  final String message;

  @override
  String toString() => message;
}

final class NetworkFailure extends Failure {
  const NetworkFailure([super.message = 'Нет связи с сервером. Проверьте интернет.']);
}

final class TimeoutFailure extends Failure {
  const TimeoutFailure([super.message = 'Сервер не ответил вовремя. Повторите попытку.']);
}

final class UnauthorizedFailure extends Failure {
  const UnauthorizedFailure([super.message = 'Нужно войти в аккаунт.']);
}

final class RateLimitedFailure extends Failure {
  const RateLimitedFailure(super.message, {this.retryAfter});

  final Duration? retryAfter;
}

final class ServerFailure extends Failure {
  const ServerFailure(this.status, this.code, super.message);

  final int status;
  final String code;
}

final class ValidationFailure extends Failure {
  const ValidationFailure(super.message);
}

final class ModelMissingFailure extends Failure {
  const ModelMissingFailure(this.cropId)
      : super('Для этой культуры нет локальной модели. Откройте онлайн-режим.');

  final String cropId;
}

final class UnknownFailure extends Failure {
  const UnknownFailure([super.message = 'Не удалось выполнить действие. Повторите попытку.']);
}

/// The photo was stored in the offline queue because the API was unreachable.
final class QueuedFailure extends Failure {
  const QueuedFailure(this.pending)
      : super('Нет сети. Снимок сохранён в очередь и отправится автоматически, когда появится связь.');

  final int pending;
}
