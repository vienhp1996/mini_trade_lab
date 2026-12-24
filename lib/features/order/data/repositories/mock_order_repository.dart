import 'dart:async';

import 'package:decimal/decimal.dart';
import 'package:mini_trade_lab/core/network/api_envelope.dart';
import 'package:mini_trade_lab/core/socket/mock_sails_socket_client.dart';
import 'package:mini_trade_lab/core/socket/socket_topic_manager.dart';
import 'package:mini_trade_lab/features/order/domain/entities/order_entities.dart';
import 'package:mini_trade_lab/features/order/domain/repositories/order_repository.dart';

/// Mock Repository mô phỏng đúng quy trình Đặt lệnh 2 bước của TradeAPI:
/// 1. `precheckOrder` -> trả `{transactionId, tokenid, authtype, verified}`.
/// 2. `createOrder` -> kiểm tra PIN mẫu `123456` (nếu sai trả `s: "ERROR"`, `ec: "OTP_INVALID"`).
/// 3. Sau 1.5s, tự đẩy sự kiện socket `OD` để cập nhật lệnh từ `Chờ khớp` sang `Khớp lệnh`.
class MockOrderRepository implements OrderRepository {
  MockOrderRepository({
    required this._socketClient,
    required this._topicManager,
  });

  static const demoPin = '123456';

  final TradeSocketClient _socketClient;
  final SocketTopicManager _topicManager;
  bool _sessionVerified = false;
  int _orderSeq = 1000;

  @override
  Stream<List<OrderBookLevel>> watchOrderBook(String symbol) {
    return _topicManager.acquire('o10:$symbol').map((raw) {
      final levels = raw['Levels'];
      if (levels is! List) return const <OrderBookLevel>[];
      return levels.whereType<Map<String, dynamic>>().map((item) {
        return OrderBookLevel(
          level: (item['Top'] as num?)?.toInt() ?? 0,
          buyPrice: Decimal.parse((item['BP'] ?? 0).toString()),
          buyQty: (item['BQ'] as num?)?.toInt() ?? 0,
          cumulativeBuyVolume:
              (item['CumulativeBuyVolume'] as num?)?.toInt() ?? 0,
          sellPrice: Decimal.parse((item['SP'] ?? 0).toString()),
          sellQty: (item['SQ'] as num?)?.toInt() ?? 0,
          cumulativeSellVolume:
              (item['CumulativeSellVolume'] as num?)?.toInt() ?? 0,
        );
      }).toList(growable: false);
    });
  }

  @override
  void releaseOrderBook(String symbol) {
    _topicManager.release('o10:$symbol');
  }

  @override
  Stream<OrderRecord> watchOrderUpdates() {
    return _topicManager.acquire('OD', throttle: false).map((raw) {
      return OrderRecord(
        orderId: (raw['orderID'] ?? '').toString(),
        symbol: (raw['symbol'] ?? '').toString(),
        side: raw['side'] == 'S' ? OrderSide.sell : OrderSide.buy,
        price: Decimal.parse((raw['price'] ?? 0).toString()),
        quantity: (raw['orderQty'] as num?)?.toInt() ?? 0,
        status: (raw['statusDesc'] ?? 'Chờ khớp').toString(),
        createdAt: DateTime.now(),
      );
    });
  }

  @override
  void releaseOrderUpdates() {
    _topicManager.release('OD');
  }

  @override
  Future<PrecheckOrderResult> precheckOrder(PlaceOrderCommand command) async {
    await Future<void>.delayed(const Duration(milliseconds: 350));

    final mockRaw = <String, dynamic>{
      's': 'OK',
      'ec': '0',
      'em': '',
      'd': {
        'transactionId': 'TX-${DateTime.now().millisecondsSinceEpoch}',
        'tokenid': 'TK-${_orderSeq + 1}',
        'authtype': 'SMART_OTP',
        'verified': _sessionVerified,
      },
    };

    final envelope = ApiEnvelope<PrecheckOrderResult>.fromJson(
      mockRaw,
      (raw) {
        final map = raw! as Map<String, dynamic>;
        return PrecheckOrderResult(
          transactionId: map['transactionId'].toString(),
          tokenId: map['tokenid'].toString(),
          authType: map['authtype'].toString(),
          verified: map['verified'] == true,
        );
      },
    );
    return envelope.unwrap();
  }

  @override
  Future<OrderRecord> createOrder({
    required PlaceOrderCommand command,
    required String transactionId,
    required String tokenId,
    required String otpCode,
    required bool isSaveVerify,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 450));

    if (!_sessionVerified && otpCode.trim() != demoPin) {
      final errorRaw = <String, dynamic>{
        's': 'ERROR',
        'ec': 'OTP_INVALID',
        'em': 'Mã PIN/SmartOTP không đúng (dùng mã mẫu: $demoPin).',
        'd': null,
      };
      ApiEnvelope<void>.fromJson(errorRaw, (_) {}).unwrap();
    }

    if (isSaveVerify) {
      _sessionVerified = true;
    }

    final orderId = 'ORD${++_orderSeq}';
    final created = OrderRecord(
      orderId: orderId,
      symbol: command.symbol,
      side: command.side,
      price: command.price,
      quantity: command.quantity,
      status: 'Chờ khớp',
      createdAt: DateTime.now(),
    );

    // Giả lập sàn khớp lệnh sau 1.5s và đẩy sự kiện về qua topic `OD`.
    Timer(const Duration(milliseconds: 1500), () {
      _socketClient.pushOrderEvent({
        'orderID': orderId,
        'symbol': command.symbol,
        'side': command.side == OrderSide.sell ? 'S' : 'B',
        'price': command.price.toString(),
        'orderQty': command.quantity,
        'statusDesc': 'Khớp lệnh',
      });
    });

    return created;
  }
}
