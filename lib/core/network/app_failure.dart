/// Hệ phân cấp lỗi chuẩn của tầng Domain / Data (Dart 3 sealed class).
///
/// UI chỉ cần pattern matching `switch (failure)` mà không lo bỏ sót nhánh lỗi.
sealed class AppFailure implements Exception {
  const AppFailure(this.message);

  final String message;

  @override
  String toString() => '$runtimeType: $message';
}

/// Lỗi mất mạng / hết thời gian chờ.
final class NetworkFailure extends AppFailure {
  const NetworkFailure([super.message = 'Mất kết nối mạng. Vui lòng thử lại.']);
}

/// Lỗi nghiệp vụ trả về từ TradeAPI khi `s != "OK"` hoặc `errcode != 0`.
final class ApiBusinessFailure extends AppFailure {
  const ApiBusinessFailure({required this.code, required String message})
      : super(message);

  final String code;
}

/// Phiên đăng nhập hết hạn (HTTP 401) hoặc đăng nhập trên thiết bị khác.
final class UnauthorizedFailure extends AppFailure {
  const UnauthorizedFailure([
    super.message = 'Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại.',
  ]);
}

/// Lỗi dữ liệu đầu vào (bước giá, biên độ trần/sàn, lô chẵn, vượt sức mua...).
final class ValidationFailure extends AppFailure {
  const ValidationFailure(super.message);
}
