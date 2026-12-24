import 'package:mini_trade_lab/features/market/domain/entities/stock_quote.dart';

/// Giao diện tầng Domain cho dữ liệu Thị trường & Bảng giá.
abstract interface class MarketRepository {
  /// Tải danh sách snapshot ban đầu (parse JSON trên Isolate riêng).
  Future<List<StockQuote>> fetchInitialQuotes({int count = 60});

  /// Đăng ký nhận stream realtime cho 1 mã cổ phiếu (`i:<SYMBOL>`).
  ///
  /// Phải gọi [releaseQuoteStream] khi không còn dùng để trả ref-count về 0.
  Stream<StockQuote> watchQuote(String symbol);

  /// Giải phóng 1 lượt tham chiếu của `i:<SYMBOL>`.
  void releaseQuoteStream(String symbol);
}
