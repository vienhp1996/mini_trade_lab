import 'package:decimal/decimal.dart';
import 'package:mini_trade_lab/core/network/app_failure.dart';
import 'package:mini_trade_lab/features/order/domain/entities/order_entities.dart';

/// Kết quả tính toán tài chính chính xác bằng [Decimal].
class OrderCostSummary {
  const OrderCostSummary({
    required this.orderValue,
    required this.estimatedFee,
    required this.totalRequired,
  });

  final Decimal orderValue;
  final Decimal estimatedFee;
  final Decimal totalRequired;
}

/// Bộ quy tắc nghiệp vụ đặt lệnh chứng khoán Việt Nam dùng [Decimal] (tuyệt đối không dùng `double`).
class OrderValidator {
  OrderValidator({Decimal? feeRate})
      : feeRate = feeRate ?? Decimal.parse('0.0015'); // 0.15%

  final Decimal feeRate;

  /// Trả về bước giá (tick size, đơn vị VND) theo quy định sàn HOSE / HNX / UPCOM.
  Decimal tickSizeFor({
    required String exchange,
    required Decimal price,
  }) {
    if (exchange.toUpperCase() == 'HOSE') {
      if (price < Decimal.fromInt(10000)) return Decimal.fromInt(10);
      if (price < Decimal.fromInt(50000)) return Decimal.fromInt(50);
      return Decimal.fromInt(100);
    }
    return Decimal.fromInt(100);
  }

  /// Tính tổng giá trị lệnh, phí tạm tính và số tiền cần có bằng [Decimal].
  OrderCostSummary calculateCost({
    required Decimal price,
    required int quantity,
  }) {
    final orderValue = price * Decimal.fromInt(quantity);
    final estimatedFee = (orderValue * feeRate).round();
    return OrderCostSummary(
      orderValue: orderValue,
      estimatedFee: estimatedFee,
      totalRequired: orderValue + estimatedFee,
    );
  }

  /// Kiểm tra hợp lệ toàn bộ tham số lệnh. Ném [ValidationFailure] nếu sai quy tắc.
  OrderCostSummary validate({
    required PlaceOrderCommand command,
    required Decimal floorPrice,
    required Decimal ceilingPrice,
    required Decimal buyingPower,
  }) {
    if (command.quantity <= 0) {
      throw const ValidationFailure('Khối lượng đặt phải lớn hơn 0.');
    }
    if (command.quantity % 100 != 0) {
      throw const ValidationFailure(
        'Khối lượng lô chẵn phải là bội số của 100 cổ phiếu.',
      );
    }
    if (command.price < floorPrice || command.price > ceilingPrice) {
      throw ValidationFailure(
        'Giá đặt phải nằm trong biên độ sàn ($floorPrice) đến trần ($ceilingPrice).',
      );
    }

    final step = tickSizeFor(exchange: command.exchange, price: command.price);
    if (command.price % step != Decimal.zero) {
      throw ValidationFailure(
        'Giá đặt không hợp lệ bước giá $step VND của sàn ${command.exchange}.',
      );
    }

    final cost = calculateCost(
      price: command.price,
      quantity: command.quantity,
    );
    if (command.side == OrderSide.buy && cost.totalRequired > buyingPower) {
      throw const ValidationFailure('Giá trị lệnh + phí vượt quá sức mua khả dụng.');
    }
    return cost;
  }
}
