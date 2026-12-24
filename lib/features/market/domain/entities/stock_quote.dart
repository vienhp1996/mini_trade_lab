import 'package:decimal/decimal.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter/material.dart';
import 'package:mini_trade_lab/core/theme/stock_color_extension.dart';

/// Nhóm màu giá chứng khoán theo quy chuẩn Việt Nam.
enum PriceColorType { ceiling, floor, reference, up, down }

/// Domain Entity đại diện cho 1 mã chứng khoán trên Bảng giá.
///
/// Toàn bộ giá trị tiền / giá dùng [Decimal] thay vì `double` để tránh sai số dấu phẩy động.
class StockQuote extends Equatable {
  const StockQuote({
    required this.symbol,
    required this.exchange,
    required this.refPrice,
    required this.ceilingPrice,
    required this.floorPrice,
    required this.matchPrice,
    required this.change,
    required this.changePercent,
    required this.totalVolume,
    required this.bestBidPrice,
    required this.bestBidVolume,
    required this.bestAskPrice,
    required this.bestAskVolume,
  });

  final String symbol;
  final String exchange;
  final Decimal refPrice;
  final Decimal ceilingPrice;
  final Decimal floorPrice;
  final Decimal matchPrice;
  final Decimal change;
  final Decimal changePercent;
  final int totalVolume;
  final Decimal bestBidPrice;
  final int bestBidVolume;
  final Decimal bestAskPrice;
  final int bestAskVolume;

  /// Xác định loại màu dựa trên [price] so với Trần / Sàn / Tham chiếu.
  PriceColorType colorTypeFor(Decimal price) {
    if (price >= ceilingPrice) return PriceColorType.ceiling;
    if (price <= floorPrice) return PriceColorType.floor;
    if (price == refPrice) return PriceColorType.reference;
    return price > refPrice ? PriceColorType.up : PriceColorType.down;
  }

  PriceColorType get matchColorType => colorTypeFor(matchPrice);

  @override
  List<Object?> get props => [
        symbol,
        exchange,
        refPrice,
        ceilingPrice,
        floorPrice,
        matchPrice,
        change,
        changePercent,
        totalVolume,
        bestBidPrice,
        bestBidVolume,
        bestAskPrice,
        bestAskVolume,
      ];
}

extension PriceColorTypeX on PriceColorType {
  Color resolve(StockColorExtension palette) => switch (this) {
        PriceColorType.ceiling => palette.ceiling,
        PriceColorType.floor => palette.floor,
        PriceColorType.reference => palette.reference,
        PriceColorType.up => palette.up,
        PriceColorType.down => palette.down,
      };
}
