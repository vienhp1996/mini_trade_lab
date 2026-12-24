import 'package:decimal/decimal.dart';
import 'package:equatable/equatable.dart';

/// Chiều đặt lệnh (Mua / Bán).
enum OrderSide { buy, sell }

/// Một mức giá trong Sổ lệnh 10 bước (`o10:<SYMBOL>`).
class OrderBookLevel extends Equatable {
  const OrderBookLevel({
    required this.level,
    required this.buyPrice,
    required this.buyQty,
    required this.cumulativeBuyVolume,
    required this.sellPrice,
    required this.sellQty,
    required this.cumulativeSellVolume,
  });

  final int level;
  final Decimal buyPrice;
  final int buyQty;
  final int cumulativeBuyVolume;
  final Decimal sellPrice;
  final int sellQty;
  final int cumulativeSellVolume;

  @override
  List<Object?> get props => [
        level,
        buyPrice,
        buyQty,
        cumulativeBuyVolume,
        sellPrice,
        sellQty,
        cumulativeSellVolume,
      ];
}

/// Kết quả Bước 1 (`POST /trade/accounts/{acctno}/precheckOrder`).
class PrecheckOrderResult extends Equatable {
  const PrecheckOrderResult({
    required this.transactionId,
    required this.tokenId,
    required this.authType,
    required this.verified,
    this.warningCode,
  });

  final String transactionId;
  final String tokenId;
  final String authType;
  final bool verified;
  final String? warningCode;

  @override
  List<Object?> get props => [
        transactionId,
        tokenId,
        authType,
        verified,
        warningCode,
      ];
}

/// Payload đầu vào để đặt lệnh (`NewOrderRequest`).
class PlaceOrderCommand extends Equatable {
  const PlaceOrderCommand({
    required this.symbol,
    required this.exchange,
    required this.side,
    required this.price,
    required this.quantity,
  });

  final String symbol;
  final String exchange;
  final OrderSide side;
  final Decimal price;
  final int quantity;

  @override
  List<Object?> get props => [symbol, exchange, side, price, quantity];
}

/// Bản ghi lệnh trong Sổ lệnh ngày (cập nhật qua topic `OD`).
class OrderRecord extends Equatable {
  const OrderRecord({
    required this.orderId,
    required this.symbol,
    required this.side,
    required this.price,
    required this.quantity,
    required this.status,
    required this.createdAt,
  });

  final String orderId;
  final String symbol;
  final OrderSide side;
  final Decimal price;
  final int quantity;
  final String status;
  final DateTime createdAt;

  OrderRecord copyWith({String? status}) => OrderRecord(
        orderId: orderId,
        symbol: symbol,
        side: side,
        price: price,
        quantity: quantity,
        status: status ?? this.status,
        createdAt: createdAt,
      );

  @override
  List<Object?> get props => [
        orderId,
        symbol,
        side,
        price,
        quantity,
        status,
        createdAt,
      ];
}
