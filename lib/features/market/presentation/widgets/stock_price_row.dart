import 'dart:async';

import 'package:decimal/decimal.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:mini_trade_lab/core/theme/stock_color_extension.dart';
import 'package:mini_trade_lab/features/market/domain/entities/stock_quote.dart';
import 'package:mini_trade_lab/features/market/domain/repositories/market_repository.dart';

/// Dòng bảng giá tối ưu cho dữ liệu real-time:
/// - Chỉ subscribe đúng 1 mã (`i:<SYMBOL>`) trong vòng đời widget (nhờ `ListView.builder`,
///   mã cuộn khỏi màn hình tự `dispose` -> tự `release` ref-count -> tự `unsubscribe`).
/// - Bọc [RepaintBoundary] để khi ô giá nháy màu nền, Flutter không repaint cả trang.
class StockPriceRow extends StatefulWidget {
  const StockPriceRow({
    super.key,
    required this.initialQuote,
    required this.repository,
    required this.onTap,
  });

  final StockQuote initialQuote;
  final MarketRepository repository;
  final VoidCallback onTap;

  @override
  State<StockPriceRow> createState() => _StockPriceRowState();
}

class _StockPriceRowState extends State<StockPriceRow> {
  static final _priceFmt = NumberFormat('#,##0.00', 'en_US');
  static final _volFmt = NumberFormat('#,##0', 'en_US');

  late StockQuote _quote;
  StreamSubscription<StockQuote>? _sub;
  Color? _flashColor;
  Timer? _flashTimer;
  int _receivedCount = 0;
  int _skippedCount = 0;
  int _rebuiltCount = 0;

  @override
  void initState() {
    super.initState();
    _quote = widget.initialQuote;
    _subscribe(widget.initialQuote.symbol);
  }

  @override
  void didUpdateWidget(covariant StockPriceRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialQuote.symbol != widget.initialQuote.symbol) {
      _unsubscribe(oldWidget.initialQuote.symbol);
      _quote = widget.initialQuote;
      _receivedCount = 0;
      _skippedCount = 0;
      _rebuiltCount = 0;
      _subscribe(widget.initialQuote.symbol);
    }
  }

  void _subscribe(String symbol) {
    _sub = widget.repository.watchQuote(symbol).listen((next) {
      if (!mounted) return;
      _receivedCount++;

      // Nhờ StockQuote extends Equatable, `==` so sánh giá trị toàn bộ props.
      if (next == _quote) {
        _skippedCount++;
        if (kDebugMode) {
          debugPrint(
            '[Equatable][StockPriceRow][${next.symbol}] SKIP rebuild '
            '(trùng toàn bộ props) | skip=$_skippedCount rebuild=$_rebuiltCount total=$_receivedCount '
            '| giá=${next.matchPrice} KL=${next.totalVolume}',
          );
        }
        return;
      }

      _rebuiltCount++;
      if (kDebugMode) {
        final diffs = <String>[];
        if (next.matchPrice != _quote.matchPrice) {
          diffs.add('matchPrice:${_quote.matchPrice}->${next.matchPrice}');
        }
        if (next.changePercent != _quote.changePercent) {
          diffs.add('change%:${_quote.changePercent}->${next.changePercent}');
        }
        if (next.totalVolume != _quote.totalVolume) {
          diffs.add('totalVol:${_quote.totalVolume}->${next.totalVolume}');
        }
        final hiddenDiffs = <String>[];
        if (next.bestBidPrice != _quote.bestBidPrice ||
            next.bestBidVolume != _quote.bestBidVolume) {
          hiddenDiffs.add('bestBid');
        }
        if (next.bestAskPrice != _quote.bestAskPrice ||
            next.bestAskVolume != _quote.bestAskVolume) {
          hiddenDiffs.add('bestAsk');
        }
        final reason = diffs.isNotEmpty
            ? diffs.join(', ')
            : 'chỉ đổi field ẩn trên dòng này (${hiddenDiffs.join(', ')})';
        debugPrint(
          '[Equatable][StockPriceRow][${next.symbol}] REBUILD '
          '($reason) | skip=$_skippedCount rebuild=$_rebuiltCount total=$_receivedCount',
        );
      }

      final prevPrice = _quote.matchPrice;
      final palette = context.stockColors;

      Color? nextFlash;
      if (next.matchPrice > prevPrice) {
        nextFlash = palette.up.withValues(alpha: 0.25);
      } else if (next.matchPrice < prevPrice) {
        nextFlash = palette.down.withValues(alpha: 0.25);
      }

      setState(() {
        _quote = next;
        if (nextFlash != null) {
          _flashColor = nextFlash;
        }
      });

      if (nextFlash != null) {
        _flashTimer?.cancel();
        _flashTimer = Timer(const Duration(milliseconds: 280), () {
          if (!mounted) return;
          setState(() => _flashColor = null);
        });
      }
    });
  }

  void _unsubscribe(String symbol) {
    _sub?.cancel();
    _sub = null;
    widget.repository.releaseQuoteStream(symbol);
  }

  @override
  void dispose() {
    _flashTimer?.cancel();
    _unsubscribe(widget.initialQuote.symbol);
    super.dispose();
  }

  String _formatPriceThousands(Decimal vndPrice) {
    // Hiển thị theo đơn vị nghìn đồng chuẩn bảng giá VN (vd: 48,500 -> 48.50).
    final inThousands = (vndPrice / Decimal.fromInt(1000)).toDouble();
    return _priceFmt.format(inThousands);
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.stockColors;
    final matchColor = _quote.matchColorType.resolve(palette);
    final sign = _quote.change > Decimal.zero ? '+' : '';

    return RepaintBoundary(
      child: InkWell(
        onTap: widget.onTap,
        child: Container(
          height: 56,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: palette.subtleBorder)),
          ),
          child: Row(
            children: [
              // Cột 1: Mã CK + Sàn
              Expanded(
                flex: 3,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _quote.symbol,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                        color: matchColor,
                      ),
                    ),
                    Text(
                      '${_quote.exchange} · TC ${_formatPriceThousands(_quote.refPrice)}',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            fontSize: 11,
                            color: Colors.grey,
                          ),
                    ),
                  ],
                ),
              ),
              // Cột 2: Giá khớp + Hiệu ứng flash nền cô lập
              Expanded(
                flex: 3,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                  decoration: BoxDecoration(
                    color: _flashColor ?? Colors.transparent,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        _formatPriceThousands(_quote.matchPrice),
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                          color: matchColor,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      Text(
                        '$sign${_quote.changePercent}%',
                        style: TextStyle(
                          fontSize: 11,
                          color: matchColor,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              // Cột 3: Khối lượng
              Expanded(
                flex: 3,
                child: Text(
                  _volFmt.format(_quote.totalVolume),
                  textAlign: TextAlign.right,
                  style: const TextStyle(
                    fontSize: 13,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
