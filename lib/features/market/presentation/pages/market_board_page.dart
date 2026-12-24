import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:mini_trade_lab/core/di/injection.dart';
import 'package:mini_trade_lab/core/socket/mock_sails_socket_client.dart';
import 'package:mini_trade_lab/core/socket/socket_topic_manager.dart';
import 'package:mini_trade_lab/features/market/domain/repositories/market_repository.dart';
import 'package:mini_trade_lab/features/market/presentation/bloc/market_bloc.dart';
import 'package:mini_trade_lab/features/market/presentation/widgets/stock_price_row.dart';

/// Màn hình 1 — Bảng giá Real-time (Watchlist / Price Board).
class MarketBoardPage extends StatefulWidget {
  const MarketBoardPage({super.key, required this.onToggleTheme});

  final VoidCallback onToggleTheme;

  @override
  State<MarketBoardPage> createState() => _MarketBoardPageState();
}

class _MarketBoardPageState extends State<MarketBoardPage> {
  static const _exchanges = ['ALL', 'HOSE', 'HNX', 'UPCOM'];

  late final TradeSocketClient _socketClient;
  late final SocketTopicManager _topicManager;
  StreamSubscription<Map<String, dynamic>>? _logoutSub;

  @override
  void initState() {
    super.initState();
    _socketClient = getIt<TradeSocketClient>();
    _topicManager = getIt<SocketTopicManager>();

    // Lắng nghe sự kiện ép đăng xuất từ Socket (`logout:`).
    _logoutSub = _topicManager.forceLogoutStream.listen((payload) {
      if (!mounted) return;
      final message = payload['message_vi']?.toString() ??
          'Tài khoản đã đăng nhập trên thiết bị khác.';
      showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Cảnh báo phiên giao dịch'),
          content: Text(message),
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Đã hiểu'),
            ),
          ],
        ),
      );
    });
  }

  @override
  void dispose() {
    _logoutSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Mini Trade Lab'),
        actions: [
          // Mở màn Lab so sánh Isolate.run vs Main Isolate (5s).
          IconButton(
            tooltip: 'So sánh Isolate.run (5s)',
            icon: const Icon(Icons.memory),
            onPressed: () => context.push('/isolate-demo'),
          ),
          // Nút đổi tốc độ bắn tick 25 <-> 50 tick/giây để stress-test DevTools.
          IconButton(
            tooltip: 'Đổi tốc độ tick (25 / 50 tick/s)',
            icon: const Icon(Icons.speed),
            onPressed: () {
              final next = _socketClient.ticksPerSecond >= 50 ? 25 : 50;
              _socketClient.setTicksPerSecond(next);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Tốc độ Mock Socket: $next tick/giây')),
              );
            },
          ),
          // Nút giả lập rớt mạng 3s để test tự re-subscribe.
          IconButton(
            tooltip: 'Giả lập rớt mạng 3 giây',
            icon: const Icon(Icons.wifi_off),
            onPressed: () => _socketClient.simulateDisconnect(),
          ),
          // Nút giả lập đăng nhập thiết bị khác (`logout:`).
          IconButton(
            tooltip: 'Giả lập đăng nhập thiết bị khác',
            icon: const Icon(Icons.logout),
            onPressed: _socketClient.simulateSignInElsewhere,
          ),
          // Chuyển đổi Dark / Light Mode.
          IconButton(
            tooltip: 'Đổi giao diện Sáng / Tối',
            icon: const Icon(Icons.brightness_6),
            onPressed: widget.onToggleTheme,
          ),
        ],
      ),
      body: Column(
        children: [
          // Banner trạng thái kết nối Socket.
          StreamBuilder<SocketConnectionState>(
            stream: _topicManager.connectionStateStream,
            initialData: _socketClient.currentState,
            builder: (context, snapshot) {
              final state = snapshot.data ?? SocketConnectionState.disconnected;
              if (state == SocketConnectionState.connected) {
                return const SizedBox.shrink();
              }
              return MaterialBanner(
                backgroundColor: Colors.orange.shade900,
                content: Text(
                  state == SocketConnectionState.reconnecting
                      ? 'Mất kết nối Socket — đang tự động kết nối lại & re-subscribe...'
                      : 'Chưa kết nối Socket',
                  style: const TextStyle(color: Colors.white),
                ),
                actions: const [SizedBox.shrink()],
              );
            },
          ),
          // Thanh tìm kiếm & lọc sàn.
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: TextField(
              decoration: const InputDecoration(
                hintText: 'Tìm mã CK (vd: BID, SSI, FPT...)',
                prefixIcon: Icon(Icons.search),
                isDense: true,
                border: OutlineInputBorder(),
              ),
              onChanged: (q) =>
                  context.read<MarketBloc>().add(MarketSearchChanged(q)),
            ),
          ),
          BlocSelector<MarketBloc, MarketState, String>(
            selector: (s) => s.exchangeFilter,
            builder: (context, selected) {
              return SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                child: Row(
                  children: _exchanges.map((ex) {
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(ex),
                        selected: selected == ex,
                        onSelected: (_) => context
                            .read<MarketBloc>()
                            .add(MarketExchangeFilterChanged(ex)),
                      ),
                    );
                  }).toList(growable: false),
                ),
              );
            },
          ),
          // Tiêu đề cột bảng giá.
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Row(
              children: [
                Expanded(
                  flex: 3,
                  child: Text('Mã CK', style: TextStyle(color: Colors.grey)),
                ),
                Expanded(
                  flex: 3,
                  child: Text(
                    'Khớp / %',
                    textAlign: TextAlign.right,
                    style: TextStyle(color: Colors.grey),
                  ),
                ),
                Expanded(
                  flex: 3,
                  child: Text(
                    'Tổng KL',
                    textAlign: TextAlign.right,
                    style: TextStyle(color: Colors.grey),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          // Danh sách mã (itemExtent cố định giúp ListView tính toán layout O(1)).
          Expanded(
            child: BlocBuilder<MarketBloc, MarketState>(
              builder: (context, state) {
                if (state.status == MarketStatus.loading ||
                    state.status == MarketStatus.initial) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (state.status == MarketStatus.failure) {
                  return Center(child: Text(state.errorMessage ?? 'Đã có lỗi'));
                }
                final items = state.visibleQuotes;
                if (items.isEmpty) {
                  return const Center(child: Text('Không tìm thấy mã phù hợp'));
                }
                final repo = getIt<MarketRepository>();
                return ListView.builder(
                  itemCount: items.length,
                  itemExtent: 56,
                  itemBuilder: (context, index) {
                    final quote = items[index];
                    return StockPriceRow(
                      key: ValueKey(quote.symbol),
                      initialQuote: quote,
                      repository: repo,
                      onTap: () => context.push('/order/${quote.symbol}', extra: quote),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
