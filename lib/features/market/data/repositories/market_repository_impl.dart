import 'dart:convert';
import 'dart:isolate';

import 'package:mini_trade_lab/core/network/api_envelope.dart';
import 'package:mini_trade_lab/core/socket/mock_sails_socket_client.dart';
import 'package:mini_trade_lab/core/socket/socket_topic_manager.dart';
import 'package:mini_trade_lab/features/market/data/models/instrument_price_dto.dart';
import 'package:mini_trade_lab/features/market/domain/entities/stock_quote.dart';
import 'package:mini_trade_lab/features/market/domain/repositories/market_repository.dart';

/// Cài đặt [MarketRepository] kết hợp [Isolate.run] cho snapshot lớn và
/// [SocketTopicManager] cho dữ liệu realtime từng mã.
class MarketRepositoryImpl implements MarketRepository {
  MarketRepositoryImpl({
    required this._socketClient,
    required this._topicManager,
  });

  final TradeSocketClient _socketClient;
  final SocketTopicManager _topicManager;

  @override
  Future<List<StockQuote>> fetchInitialQuotes({int count = 60}) async {
    final rawJson = _socketClient.buildInitialSnapshotJson(count: count);
    // Đẩy việc decode + mapping JSON khối lượng lớn sang Isolate riêng để tránh jank UI.
    return Isolate.run(() => _parseQuotesOnIsolate(rawJson));
  }

  @override
  Stream<StockQuote> watchQuote(String symbol) {
    return _topicManager
        .acquire('i:$symbol')
        .map((raw) => InstrumentPriceDto.fromJson(raw).toEntity());
  }

  @override
  void releaseQuoteStream(String symbol) {
    _topicManager.release('i:$symbol');
  }

  static List<StockQuote> _parseQuotesOnIsolate(String rawJson) {
    final decoded = jsonDecode(rawJson) as Map<String, dynamic>;
    final envelope = ApiEnvelope<List<dynamic>>.fromJson(
      decoded,
      (raw) => raw is List ? raw : const [],
    );
    final items = envelope.unwrap();
    return items
        .whereType<Map<String, dynamic>>()
        .map((e) => InstrumentPriceDto.fromJson(e).toEntity())
        .toList(growable: false);
  }
}
