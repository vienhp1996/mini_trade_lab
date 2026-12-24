import 'dart:async';

import 'package:mini_trade_lab/core/socket/mock_sails_socket_client.dart';
import 'package:rxdart/rxdart.dart';

/// Quản lý toàn bộ vòng đời Subscribe/Unsubscribe topic trên Socket.
///
/// 3 trách nhiệm cốt lõi ở app chứng khoán:
/// 1. **Reference Counting:** Nhiều màn hình cùng lắng nghe `i:SSI` chỉ subscribe 1 lần;
///    chỉ gửi `unsubscribe` lên server khi màn cuối cùng giải phóng.
/// 2. **Auto Re-subscribe:** Khi rớt mạng và reconnect thành công, tự động gửi lại
///    toàn bộ `activeTopics`.
/// 3. **Backpressure / Throttle:** Tách stream theo từng topic và giới hạn tần suất
///    đẩy xuống UI bằng RxDart `throttleTime` để giữ vững 60fps.
class SocketTopicManager {
  SocketTopicManager(
    this._client, {
    this._throttleDuration = const Duration(milliseconds: 200),
  }) {
    _connSub = _client.connectionStateStream.listen(_handleConnectionChange);
    _eventSub = _client.rawEventStream.listen(_dispatchRawEvent);
  }

  final TradeSocketClient _client;
  final Duration _throttleDuration;

  final Map<String, int> _refCounts = {};
  final Map<String, BehaviorSubject<Map<String, dynamic>>> _topicSubjects = {};

  final _forceLogoutController =
      StreamController<Map<String, dynamic>>.broadcast();

  StreamSubscription<SocketConnectionState>? _connSub;
  StreamSubscription<Map<String, dynamic>>? _eventSub;

  /// Stream thông báo trạng thái kết nối cho UI hiển thị banner "Đang kết nối lại...".
  Stream<SocketConnectionState> get connectionStateStream =>
      _client.connectionStateStream;

  /// Stream sự kiện bị ép đăng xuất khi tài khoản đăng nhập ở thiết bị khác.
  Stream<Map<String, dynamic>> get forceLogoutStream =>
      _forceLogoutController.stream;

  /// Các topic đang có ít nhất 1 subscriber (dùng cho Unit Test & debug).
  Set<String> get activeTopics => _refCounts.keys.toSet();

  /// Số lượng subscriber hiện tại của 1 topic (dùng cho Unit Test).
  int refCountOf(String topic) => _refCounts[topic] ?? 0;

  /// Đăng ký nhận dữ liệu cho 1 [topic] (vd: `i:SSI`, `o10:SSI`, `OD`).
  ///
  /// Nhớ gọi [release] với cùng [topic] khi widget/BLoC đóng để tránh memory leak.
  Stream<Map<String, dynamic>> acquire(
    String topic, {
    bool throttle = true,
  }) {
    final currentCount = _refCounts[topic] ?? 0;
    _refCounts[topic] = currentCount + 1;

    final subject = _topicSubjects.putIfAbsent(
      topic,
      BehaviorSubject<Map<String, dynamic>>.new,
    );

    if (currentCount == 0 &&
        _client.currentState == SocketConnectionState.connected) {
      _client.emitSailsGet(op: 'subscribe', args: [topic]);
    }

    if (!throttle || _throttleDuration == Duration.zero) {
      return subject.stream;
    }
    return subject.stream.throttleTime(
      _throttleDuration,
      leading: true,
      trailing: true,
    );
  }

  /// Giải phóng 1 lượt tham chiếu cho [topic]. Khi refCount về 0 sẽ gửi `unsubscribe`.
  void release(String topic) {
    final currentCount = _refCounts[topic];
    if (currentCount == null) return;

    if (currentCount <= 1) {
      _refCounts.remove(topic);
      _topicSubjects.remove(topic)?.close();
      if (_client.currentState == SocketConnectionState.connected) {
        _client.emitSailsGet(op: 'unsubscribe', args: [topic]);
      }
    } else {
      _refCounts[topic] = currentCount - 1;
    }
  }

  void _handleConnectionChange(SocketConnectionState state) {
    if (state == SocketConnectionState.connected && _refCounts.isNotEmpty) {
      _client.emitSailsGet(
        op: 'subscribe',
        args: _refCounts.keys.toList(growable: false),
      );
    }
  }

  void _dispatchRawEvent(Map<String, dynamic> envelope) {
    final topic = envelope['t']?.toString();
    final payload = envelope['d'];
    if (topic == null || payload is! Map<String, dynamic>) return;

    if (topic == 'logout') {
      if (!_forceLogoutController.isClosed) {
        _forceLogoutController.add(payload);
      }
      return;
    }

    final subject = _topicSubjects[topic];
    if (subject != null && !subject.isClosed) {
      subject.add(payload);
    }
  }

  Future<void> dispose() async {
    await _connSub?.cancel();
    await _eventSub?.cancel();
    for (final subject in _topicSubjects.values) {
      await subject.close();
    }
    _topicSubjects.clear();
    _refCounts.clear();
    await _forceLogoutController.close();
  }
}
