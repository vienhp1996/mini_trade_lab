import 'package:mini_trade_lab/core/network/app_failure.dart';

/// Tầng bọc (Anti-Corruption Layer) cho response envelope chuẩn TradeAPI:
/// ```json
/// { "s": "OK", "ec": "0", "em": "", "d": { ... } }
/// ```
class ApiEnvelope<T> {
  const ApiEnvelope({
    required this.status,
    required this.errorCode,
    required this.errorMessage,
    required this.data,
  });

  final String status;
  final String errorCode;
  final String errorMessage;
  final T? data;

  bool get isOk => status.toUpperCase() == 'OK' && (errorCode == '0' || errorCode.isEmpty);

  /// Giải mã JSON envelope và ánh xạ trường `d` qua [fromData].
  factory ApiEnvelope.fromJson(
    Map<String, dynamic> json,
    T Function(Object? raw) fromData,
  ) {
    final status = (json['s'] ?? '').toString();
    final errorCode = (json['ec'] ?? '').toString();
    final errorMessage = (json['em'] ?? '').toString();
    final hasData = json.containsKey('d') && json['d'] != null;

    return ApiEnvelope<T>(
      status: status,
      errorCode: errorCode,
      errorMessage: errorMessage,
      data: hasData ? fromData(json['d']) : null,
    );
  }

  /// Trả về dữ liệu đã bóc tách nếu thành công, ngược lại ném [ApiBusinessFailure].
  T unwrap() {
    if (!isOk) {
      throw ApiBusinessFailure(
        code: errorCode.isEmpty ? 'UNKNOWN' : errorCode,
        message: errorMessage.isEmpty ? 'Giao dịch không thành công.' : errorMessage,
      );
    }
    final value = data;
    if (value == null) {
      throw const ApiBusinessFailure(
        code: 'EMPTY_DATA',
        message: 'Máy chủ không trả về dữ liệu.',
      );
    }
    return value;
  }
}
