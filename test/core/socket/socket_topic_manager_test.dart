import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mini_trade_lab/core/socket/mock_sails_socket_client.dart';
import 'package:mini_trade_lab/core/socket/socket_topic_manager.dart';

class _RecordingSocketClient implements TradeSocketClient {
  final _connController = StreamController<SocketConnectionState>.broadcast();
  final _eventController = StreamController<Map<String, dynamic>>.broadcast();
  final List<(String op, List<String> args)> emittedCommands = [];

  SocketConnectionState _state = SocketConnectionState.connected;

  @override
  Stream<SocketConnectionState> get connectionStateStream =>
      _connController.stream;

  @override
  SocketConnectionState get currentState => _state;

  @override
  Stream<Map<String, dynamic>> get rawEventStream => _eventController.stream;

  @override
  int get ticksPerSecond => 25;

  @override
  void connect() {
    _state = SocketConnectionState.connected;
    _connController.add(_state);
  }

  @override
  void disconnect() {
    _state = SocketConnectionState.disconnected;
    _connController.add(_state);
  }

  @override
  void emitSailsGet({required String op, required List<String> args}) {
    emittedCommands.add((op, List<String>.from(args)));
  }

  @override
  Future<void> simulateDisconnect({
    Duration duration = const Duration(milliseconds: 50),
  }) async {
    _state = SocketConnectionState.reconnecting;
    _connController.add(_state);
    await Future<void>.delayed(duration);
    _state = SocketConnectionState.connected;
    _connController.add(_state);
  }

  @override
  void simulateSignInElsewhere() {
    _eventController.add({
      't': 'logout',
      'a': 'force',
      'd': {'message_vi': 'Đăng nhập thiết bị khác'},
    });
  }

  @override
  void setTicksPerSecond(int ticksPerSecond) {}

  @override
  void pushOrderEvent(Map<String, dynamic> orderPayload) {}

  @override
  String buildInitialSnapshotJson({int count = 60}) => '{}';

  @override
  void dispose() {
    _connController.close();
    _eventController.close();
  }
}

void main() {
  late _RecordingSocketClient client;
  late SocketTopicManager manager;

  setUp(() {
    client = _RecordingSocketClient();
    manager = SocketTopicManager(client, throttleDuration: Duration.zero);
  });

  tearDown(() async {
    await manager.dispose();
    client.dispose();
  });

  test('ref-counting: acquire 2 lần chỉ subscribe 1 lần, release hết mới unsubscribe', () {
    manager.acquire('i:BID');
    manager.acquire('i:BID');

    expect(manager.refCountOf('i:BID'), 2);
    expect(client.emittedCommands.length, 1);
    expect(client.emittedCommands.first.$1, 'subscribe');
    expect(client.emittedCommands.first.$2, ['i:BID']);

    manager.release('i:BID');
    expect(manager.refCountOf('i:BID'), 1);
    expect(client.emittedCommands.length, 1);

    manager.release('i:BID');
    expect(manager.refCountOf('i:BID'), 0);
    expect(client.emittedCommands.length, 2);
    expect(client.emittedCommands.last.$1, 'unsubscribe');
    expect(client.emittedCommands.last.$2, ['i:BID']);
  });

  test('tự động re-subscribe toàn bộ activeTopics sau khi reconnect', () async {
    manager.acquire('i:SSI');
    manager.acquire('o10:SSI');
    client.emittedCommands.clear();

    await client.simulateDisconnect(duration: const Duration(milliseconds: 20));
    await Future<void>.delayed(const Duration(milliseconds: 10));

    expect(client.emittedCommands.length, 1);
    final (op, args) = client.emittedCommands.single;
    expect(op, 'subscribe');
    expect(args.toSet(), {'i:SSI', 'o10:SSI'});
  });
}
