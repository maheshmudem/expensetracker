import 'package:expensetracker/core/error/failure.dart';
import 'package:expensetracker/core/logging/app_logger.dart';
import 'package:sqlite3/common.dart' show SqliteException;

/// Outcome of a command: either a value or a [Failure].
sealed class Result<T> {
  const Result();

  /// Whether the command succeeded.
  bool get isOk => this is Ok<T>;

  /// The value, or `null` on failure.
  T? get valueOrNull => switch (this) {
    Ok<T>(:final value) => value,
    Err<T>() => null,
  };

  /// The failure, or `null` on success.
  Failure? get failureOrNull => switch (this) {
    Ok<T>() => null,
    Err<T>(:final failure) => failure,
  };
}

/// Successful [Result].
final class Ok<T> extends Result<T> {
  /// Wraps [value].
  const Ok(this.value);

  /// The produced value.
  final T value;
}

/// Failed [Result].
final class Err<T> extends Result<T> {
  /// Wraps [failure].
  const Err(this.failure);

  /// What went wrong.
  final Failure failure;
}

/// Runs [action] and converts every thrown error into an [Err].
///
/// SQLite constraint violations become [ConflictFailure] or
/// [ValidationFailure]; anything unknown becomes [UnexpectedFailure].
Future<Result<T>> guard<T>(Future<T> Function() action) async {
  try {
    return Ok(await action());
  } on Failure catch (failure) {
    return Err(failure);
  } on SqliteException catch (error) {
    return Err(_mapSqlite(error));
  } on Object catch (error, stackTrace) {
    final sqlite = _unwrapSqlite(error);
    if (sqlite != null) return Err(_mapSqlite(sqlite));
    AppLogger.error('Unexpected error: ${error.runtimeType}', stackTrace);
    return const Err(UnexpectedFailure());
  }
}

/// Drift wraps errors from its background isolate; dig out the cause.
SqliteException? _unwrapSqlite(Object error) {
  try {
    // DriftRemoteException exposes `remoteCause`.
    // ignore: avoid_dynamic_calls
    final cause = (error as dynamic).remoteCause;
    return cause is SqliteException ? cause : null;
  } on Object {
    return null;
  }
}

Failure _mapSqlite(SqliteException error) {
  final text = error.message;
  if (text.contains('category_kind_mismatch')) {
    return const ValidationFailure(
      'This category cannot be used for this type of transaction.',
      field: 'category',
    );
  }
  if (text.contains('UNIQUE')) {
    return const ConflictFailure('An item with this name already exists.');
  }
  if (text.contains('FOREIGN KEY')) {
    return const ConflictFailure(
      'This item is still in use and cannot be removed.',
    );
  }
  if (text.contains('CHECK')) {
    return const ValidationFailure('Some of the values are not valid.');
  }
  AppLogger.error('SQLite error code ${error.extendedResultCode}');
  return const UnexpectedFailure();
}
