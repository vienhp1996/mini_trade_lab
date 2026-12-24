import 'package:mini_trade_lab/features/order/domain/entities/order_entities.dart';

/// Hợp đồng tầng Domain cho nghiệp vụ Sổ lệnh & Đặt lệnh 2 bước.
abstract interface class OrderRepository {
  /// Lắng nghe Sổ lệnh 10 bước giá (`o10:<SYMBOL>`).
  Stream<List<OrderBookLevel>> watchOrderBook(String symbol);

  void releaseOrderBook(String symbol);

  /// Lắng nghe sự kiện cập nhật trạng thái lệnh (`OD`).
  Stream<OrderRecord> watchOrderUpdates();

  void releaseOrderUpdates();

  /// Bước 1: Kiểm tra trước đặt lệnh & khởi tạo phiên xác thực 2FA.
  Future<PrecheckOrderResult> precheckOrder(PlaceOrderCommand command);

  /// Bước 2: Gửi lệnh kèm thông tin xác thực PIN/SmartOTP.
  Future<OrderRecord> createOrder({
    required PlaceOrderCommand command,
    required String transactionId,
    required String tokenId,
    required String otpCode,
    required bool isSaveVerify,
  });
}
