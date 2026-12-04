import 'package:dartz/dartz.dart';

T unwrapRight<T>(Either<dynamic, T> result) {
  return result.fold(
    (failure) => throw StateError('Expected Right, got Left: $failure'),
    (value) => value,
  );
}

dynamic unwrapLeft<T>(Either<T, dynamic> result) {
  return result.fold(
    (failure) => failure,
    (value) => throw StateError('Expected Left, got Right: $value'),
  );
}
