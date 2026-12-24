import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/cupertino.dart';

/// Trạng thái kết nối của Socket Client.
enum SocketConnectionState { disconnected, connecting, connected, reconnecting }

/// Hợp đồng giao tiếp Socket để dễ thay thế bằng Sails.js Socket.IO thật sau này.
abstract interface class TradeSocketClient {
  Stream<SocketConnectionState> get connectionStateStream;
  SocketConnectionState get currentState;

  /// Stream sự kiện thô theo envelope `{ "t": "<topic>", "a": "<action>", "d": <payload> }`.
  Stream<Map<String, dynamic>> get rawEventStream;

  void connect();
  void disconnect();

  /// Mô phỏng emit `"get"` của Sails.js (`/client/send` với `op: subscribe | unsubscribe`).
  void emitSailsGet({required String op, required List<String> args});

  /// Mô phỏng rớt mạng tạm thời rồi tự reconnect.
  Future<void> simulateDisconnect({Duration duration});

  /// Mô phỏng server gửi sự kiện đăng nhập trên thiết bị khác (`logout:`).
  void simulateSignInElsewhere();

  /// Điều chỉnh tần suất bắn tick giả lập (ví dụ 25 -> 50 tick/giây để stress-test DevTools).
  void setTicksPerSecond(int ticksPerSecond);

  int get ticksPerSecond;

  /// Đẩy sự kiện cập nhật sổ lệnh `OD` (dùng bởi MockOrderRepository).
  void pushOrderEvent(Map<String, dynamic> orderPayload);

  /// Tạo JSON snapshot ban đầu của danh sách mã (có thể sinh 1.000 mã để luyện Isolate.run).
  String buildInitialSnapshotJson({int count});

  void dispose();
}

/// Dữ liệu gốc nội bộ cho từng mã giả lập.
class _SeedInstrument {
  _SeedInstrument({
    required this.symbol,
    required this.exchange,
    required this.refPrice,
    required this.ceilingPrice,
    required this.floorPrice,
    required this.currentPrice,
    required this.totalVolume,
  });

  final String symbol;
  final String exchange;
  final int refPrice;
  final int ceilingPrice;
  final int floorPrice;
  int currentPrice;
  int totalVolume;
}

/// Mock Sails.js Socket.IO Client bắn dữ liệu bảng giá + sổ lệnh 10 bước sát thực tế.
///
/// Payload sử dụng đúng các key viết tắt của Datafeed thật:
/// - `InstrumentPriceMessage`: `Id`, `EX`, `RE`, `CL`, `FL`, `CP`, `CH`, `CHP`, `CV`, `B1..B3`, `S1..S3`
/// - `OrderBookMessage`: `Symbol`, `Levels` (10 bước mua/bán)
class MockSailsSocketClient implements TradeSocketClient {
  MockSailsSocketClient({int initialTicksPerSecond = 25})
    : _ticksPerSecond = initialTicksPerSecond {
    _seedInstruments();
  }

  final _random = Random(42);
  final _connectionController =
      StreamController<SocketConnectionState>.broadcast();
  final _eventController = StreamController<Map<String, dynamic>>.broadcast();

  final Map<String, _SeedInstrument> _instruments = {};
  final Map<String, Map<String, dynamic>> _lastInstrumentPayloads = {};
  final Set<String> _serverSubscribedTopics = {};

  SocketConnectionState _state = SocketConnectionState.disconnected;
  Timer? _tickTimer;
  Timer? _reconnectTimer;
  int _ticksPerSecond;

  @override
  Stream<SocketConnectionState> get connectionStateStream =>
      _connectionController.stream;

  @override
  SocketConnectionState get currentState => _state;

  @override
  Stream<Map<String, dynamic>> get rawEventStream => _eventController.stream;

  @override
  int get ticksPerSecond => _ticksPerSecond;

  /// Danh sách symbol hiện có trong mock server (phục vụ màn Bảng giá).
  List<String> get availableSymbols =>
      _instruments.keys.toList(growable: false);

  void _setState(SocketConnectionState next) {
    _state = next;
    debugPrint('next: ${next.toString()}');
    if (!_connectionController.isClosed) {
      _connectionController.add(next);
    }
  }

  @override
  void connect() {
    if (_state == SocketConnectionState.connected) return;
    _setState(SocketConnectionState.connecting);
    _setState(SocketConnectionState.connected);
    _restartTickTimer();
  }

  @override
  void disconnect() {
    _tickTimer?.cancel();
    _reconnectTimer?.cancel();
    _serverSubscribedTopics.clear();
    _setState(SocketConnectionState.disconnected);
  }

  @override
  void emitSailsGet({required String op, required List<String> args}) {
    if (_state != SocketConnectionState.connected) return;
    if (op == 'subscribe') {
      _serverSubscribedTopics.addAll(args);
      // Bắn ngay 1 snapshot đầu tiên cho các topic vừa subscribe.
      for (final topic in args) {
        _emitImmediateSnapshot(topic);
      }
    } else if (op == 'unsubscribe') {
      _serverSubscribedTopics.removeAll(args);
    }
  }

  @override
  Future<void> simulateDisconnect({
    Duration duration = const Duration(seconds: 3),
  }) async {
    _tickTimer?.cancel();
    _reconnectTimer?.cancel();
    // Giả lập phía server giải phóng toàn bộ room của phiên cũ khi rớt mạng.
    _serverSubscribedTopics.clear();
    _setState(SocketConnectionState.reconnecting);

    final completer = Completer<void>();
    _reconnectTimer = Timer(duration, () {
      if (_connectionController.isClosed) {
        completer.complete();
        return;
      }
      _setState(SocketConnectionState.connected);
      _restartTickTimer();
      completer.complete();
    });
    return completer.future;
  }

  @override
  void simulateSignInElsewhere() {
    if (_eventController.isClosed) return;
    _eventController.add({
      't': 'logout',
      'a': 'force',
      'd': {
        'MSGTYPE': 'SIGN_IN_ELSEWHERE',
        'message_vi': 'Tài khoản của bạn đã đăng nhập trên một thiết bị khác.',
      },
    });
  }

  @override
  void setTicksPerSecond(int ticksPerSecond) {
    _ticksPerSecond = ticksPerSecond.clamp(1, 100);
    if (_state == SocketConnectionState.connected) {
      _restartTickTimer();
    }
  }

  @override
  void pushOrderEvent(Map<String, dynamic> orderPayload) {
    if (_eventController.isClosed) return;
    if (!_serverSubscribedTopics.contains('OD')) return;
    _eventController.add({'t': 'OD', 'a': 'update', 'd': orderPayload});
  }

  @override
  String buildInitialSnapshotJson({int count = 60}) {
    debugPrint('count: ${count.toString()}');
    final list = <Map<String, dynamic>>[];
    final base = _instruments.values.toList(growable: false);
    for (var i = 0; i < count; i++) {
      final item = base[i % base.length];
      final symbol = i < base.length
          ? item.symbol
          : '${item.symbol}${i ~/ base.length}';
      list.add(_buildInstrumentPayload(item, overrideSymbol: symbol));
    }
    return jsonEncode({'s': 'OK', 'ec': '0', 'em': '', 'd': list});
  }

  void _restartTickTimer() {
    _tickTimer?.cancel();
    final intervalMs = (1000 / _ticksPerSecond).round().clamp(10, 1000);
    _tickTimer = Timer.periodic(Duration(milliseconds: intervalMs), (_) {
      if (_state != SocketConnectionState.connected) return;
      if (_serverSubscribedTopics.isEmpty) return;
      _emitRandomSubscribedTick();
    });
  }

  void _emitImmediateSnapshot(String topic) {
    if (_eventController.isClosed) return;
    if (topic.startsWith('i:')) {
      final symbol = topic.substring(2);
      final inst = _instruments[symbol];
      if (inst != null) {
        final payload = _buildInstrumentPayload(inst);
        _lastInstrumentPayloads[symbol] = payload;
        _eventController.add({'t': topic, 'a': 'snapshot', 'd': payload});
      }
    } else if (topic.startsWith('o10:')) {
      final symbol = topic.substring(4);
      final inst = _instruments[symbol];
      if (inst != null) {
        _eventController.add({
          't': topic,
          'a': 'snapshot',
          'd': _buildOrderBookPayload(inst),
        });
      }
    }
  }

  void _emitRandomSubscribedTick() {
    final marketTopics = _serverSubscribedTopics
        .where((t) => t.startsWith('i:') || t.startsWith('o10:'))
        .toList(growable: false);
    if (marketTopics.isEmpty) return;

    final topic = marketTopics[_random.nextInt(marketTopics.length)];
    if (topic.startsWith('i:')) {
      final symbol = topic.substring(2);
      final inst = _instruments[symbol];
      if (inst == null) return;

      // Giả lập ~30% tick trùng dữ liệu cũ (heartbeat / snapshot lặp từ datafeed thật)
      // để dễ quan sát Equatable chặn rebuild thừa trên log console.
      final previous = _lastInstrumentPayloads[symbol];
      if (previous != null && _random.nextDouble() < 0.3) {
        _eventController.add({
          't': topic,
          'a': 'tick',
          'd': Map<String, dynamic>.from(previous),
        });
        return;
      }

      _mutateInstrumentPrice(inst);
      final payload = _buildInstrumentPayload(inst);
      _lastInstrumentPayloads[symbol] = payload;
      _eventController.add({'t': topic, 'a': 'tick', 'd': payload});
    } else if (topic.startsWith('o10:')) {
      final inst = _instruments[topic.substring(4)];
      if (inst == null) return;
      _mutateInstrumentPrice(inst);
      _eventController.add({
        't': topic,
        'a': 'tick',
        'd': _buildOrderBookPayload(inst),
      });
    }
  }

  void _mutateInstrumentPrice(_SeedInstrument inst) {
    final step = _tickSize(inst.exchange, inst.currentPrice);
    final deltaSteps = _random.nextInt(5) - 2; // -2 .. +2 bước giá
    final nextPrice = (inst.currentPrice + deltaSteps * step).clamp(
      inst.floorPrice,
      inst.ceilingPrice,
    );
    inst.currentPrice = nextPrice;
    inst.totalVolume += (_random.nextInt(30) + 1) * 100;
  }

  Map<String, dynamic> _buildInstrumentPayload(
    _SeedInstrument inst, {
    String? overrideSymbol,
  }) {
    final step = _tickSize(inst.exchange, inst.currentPrice);
    final change = inst.currentPrice - inst.refPrice;
    final changePct = inst.refPrice == 0
        ? 0.0
        : double.parse(((change / inst.refPrice) * 100).toStringAsFixed(2));
    return {
      'Id': overrideSymbol ?? inst.symbol,
      'EX': inst.exchange,
      'RE': inst.refPrice,
      'CL': inst.ceilingPrice,
      'FL': inst.floorPrice,
      'CP': inst.currentPrice,
      'CH': change,
      'CHP': changePct,
      'CV': inst.totalVolume,
      'B1': (inst.currentPrice - step).clamp(
        inst.floorPrice,
        inst.ceilingPrice,
      ),
      'BV1': (_random.nextInt(150) + 10) * 100,
      'B2': (inst.currentPrice - step * 2).clamp(
        inst.floorPrice,
        inst.ceilingPrice,
      ),
      'BV2': (_random.nextInt(150) + 10) * 100,
      'B3': (inst.currentPrice - step * 3).clamp(
        inst.floorPrice,
        inst.ceilingPrice,
      ),
      'BV3': (_random.nextInt(150) + 10) * 100,
      'S1': (inst.currentPrice + step).clamp(
        inst.floorPrice,
        inst.ceilingPrice,
      ),
      'SV1': (_random.nextInt(150) + 10) * 100,
      'S2': (inst.currentPrice + step * 2).clamp(
        inst.floorPrice,
        inst.ceilingPrice,
      ),
      'SV2': (_random.nextInt(150) + 10) * 100,
      'S3': (inst.currentPrice + step * 3).clamp(
        inst.floorPrice,
        inst.ceilingPrice,
      ),
      'SV3': (_random.nextInt(150) + 10) * 100,
    };
  }

  Map<String, dynamic> _buildOrderBookPayload(_SeedInstrument inst) {
    final step = _tickSize(inst.exchange, inst.currentPrice);
    final levels = <Map<String, dynamic>>[];
    var cumBuy = 0;
    var cumSell = 0;
    for (var i = 0; i < 10; i++) {
      final buyPrice = (inst.currentPrice - step * i).clamp(
        inst.floorPrice,
        inst.ceilingPrice,
      );
      final sellPrice = (inst.currentPrice + step * (i + 1)).clamp(
        inst.floorPrice,
        inst.ceilingPrice,
      );
      final buyQty = (_random.nextInt(120) + 5) * 100;
      final sellQty = (_random.nextInt(120) + 5) * 100;
      cumBuy += buyQty;
      cumSell += sellQty;
      levels.add({
        'Top': i + 1,
        'BP': buyPrice,
        'BQ': buyQty,
        'CumulativeBuyVolume': cumBuy,
        'SP': sellPrice,
        'SQ': sellQty,
        'CumulativeSellVolume': cumSell,
      });
    }
    return {'Symbol': inst.symbol, 'Levels': levels};
  }

  int _tickSize(String exchange, int price) {
    if (exchange == 'HOSE') {
      if (price < 10000) return 10;
      if (price < 50000) return 50;
      return 100;
    }
    return 100;
  }

  void _seedInstruments() {
    // 30 mã VN30 + 15 mã HNX + 15 mã UPCOM để bảng giá sống động sát thị trường VN.
    const seeds = <(String, String, int)>[
      // HOSE (VN30) — biên độ ±7%
      ('BID', 'HOSE', 48500), ('VCB', 'HOSE', 91200), ('CTG', 'HOSE', 35600),
      ('TCB', 'HOSE', 24150), ('MBB', 'HOSE', 25400), ('ACB', 'HOSE', 25100),
      ('VPB', 'HOSE', 19350), ('STB', 'HOSE', 33800), ('HDB', 'HOSE', 26900),
      ('TPB', 'HOSE', 16800), ('SSI', 'HOSE', 26450), ('FPT', 'HOSE', 136500),
      ('HPG', 'HOSE', 27300), ('MWG', 'HOSE', 64800), ('VNM', 'HOSE', 66200),
      ('VIC', 'HOSE', 41500), ('VHM', 'HOSE', 42800), ('VRE', 'HOSE', 18250),
      ('GAS', 'HOSE', 71400), ('MSN', 'HOSE', 73500), ('SAB', 'HOSE', 56200),
      ('PLX', 'HOSE', 41200), ('POW', 'HOSE', 12450), ('GVR', 'HOSE', 32100),
      ('BVH', 'HOSE', 44600), ('BCM', 'HOSE', 67900), ('VIB', 'HOSE', 19200),
      ('SHB', 'HOSE', 10550), ('SSB', 'HOSE', 17300), ('BSI', 'HOSE', 52400),
      // HNX — biên độ ±10%
      ('SHS', 'HNX', 14800), ('PVS', 'HNX', 38200), ('CEO', 'HNX', 15400),
      ('IDC', 'HNX', 56800), ('MBS', 'HNX', 29100), ('NVB', 'HNX', 9600),
      ('TNG', 'HNX', 24500), ('HUT', 'HNX', 16300), ('VCS', 'HNX', 63400),
      ('NTP', 'HNX', 61200), ('BVS', 'HNX', 39700), ('PVC', 'HNX', 12100),
      ('LAS', 'HNX', 21400), ('DHT', 'HNX', 69500), ('TIG', 'HNX', 13200),
      // UPCOM — biên độ ±15%
      ('ACV', 'UPCOM', 118500),
      ('VEA', 'UPCOM', 43200),
      ('BSR', 'UPCOM', 21800),
      ('QNS', 'UPCOM', 49100),
      ('MCH', 'UPCOM', 215000),
      ('VGI', 'UPCOM', 76400),
      ('OIL', 'UPCOM', 12300),
      ('FOX', 'UPCOM', 98200),
      ('VTP', 'UPCOM', 124000),
      ('MVN', 'UPCOM', 52000), ('PHP', 'UPCOM', 31500), ('SGP', 'UPCOM', 26800),
      ('DDV', 'UPCOM', 17900), ('ABB', 'UPCOM', 8100), ('BHI', 'UPCOM', 23400),
    ];

    for (final (symbol, exchange, refPrice) in seeds) {
      final band = switch (exchange) {
        'HOSE' => 0.07,
        'HNX' => 0.10,
        _ => 0.15,
      };
      final step = _tickSize(exchange, refPrice);
      final rawCeiling = (refPrice * (1 + band)).floor();
      final rawFloor = (refPrice * (1 - band)).ceil();
      final ceiling = (rawCeiling ~/ step) * step;
      final floor = ((rawFloor + step - 1) ~/ step) * step;
      _instruments[symbol] = _SeedInstrument(
        symbol: symbol,
        exchange: exchange,
        refPrice: refPrice,
        ceilingPrice: ceiling,
        floorPrice: floor,
        currentPrice: refPrice,
        totalVolume: (_random.nextInt(5000) + 500) * 100,
      );
    }
  }

  @override
  void dispose() {
    _tickTimer?.cancel();
    _reconnectTimer?.cancel();
    _connectionController.close();
    _eventController.close();
  }
}
