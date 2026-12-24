import 'package:decimal/decimal.dart';
import 'package:mini_trade_lab/features/market/domain/entities/stock_quote.dart';

/// Anti-Corruption DTO hứng các key viết tắt từ `InstrumentPriceMessage` của Datafeed
/// (`Id`, `EX`, `RE`, `CL`, `FL`, `CP`, `CH`, `CHP`, `CV`, `B1`, `BV1`, `S1`, `SV1`).
///
/// Nhờ lớp này, tầng Domain và UI hoàn toàn không bị phụ thuộc vào tên field viết tắt của Core cũ.
class InstrumentPriceDto {
  const InstrumentPriceDto({
    required this.id,
    required this.ex,
    required this.re,
    required this.cl,
    required this.fl,
    required this.cp,
    required this.ch,
    required this.chp,
    required this.cv,
    required this.b1,
    required this.bv1,
    required this.s1,
    required this.sv1,
  });

  final String id;
  final String ex;
  final Decimal re;
  final Decimal cl;
  final Decimal fl;
  final Decimal cp;
  final Decimal ch;
  final Decimal chp;
  final int cv;
  final Decimal b1;
  final int bv1;
  final Decimal s1;
  final int sv1;

  factory InstrumentPriceDto.fromJson(Map<String, dynamic> json) {
    return InstrumentPriceDto(
      id: (json['Id'] ?? '').toString(),
      ex: (json['EX'] ?? 'HOSE').toString(),
      re: _parseDecimal(json['RE']),
      cl: _parseDecimal(json['CL']),
      fl: _parseDecimal(json['FL']),
      cp: _parseDecimal(json['CP']),
      ch: _parseDecimal(json['CH']),
      chp: _parseDecimal(json['CHP']),
      cv: _parseInt(json['CV']),
      b1: _parseDecimal(json['B1']),
      bv1: _parseInt(json['BV1']),
      s1: _parseDecimal(json['S1']),
      sv1: _parseInt(json['SV1']),
    );
  }

  /// Chuyển đổi sang Domain Entity sạch để đẩy lên BLoC / UI.
  StockQuote toEntity() => StockQuote(
        symbol: id,
        exchange: ex,
        refPrice: re,
        ceilingPrice: cl,
        floorPrice: fl,
        matchPrice: cp,
        change: ch,
        changePercent: chp,
        totalVolume: cv,
        bestBidPrice: b1,
        bestBidVolume: bv1,
        bestAskPrice: s1,
        bestAskVolume: sv1,
      );

  static Decimal _parseDecimal(Object? value) {
    if (value == null) return Decimal.zero;
    return Decimal.tryParse(value.toString()) ?? Decimal.zero;
  }

  static int _parseInt(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }
}
