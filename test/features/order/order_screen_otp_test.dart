import 'dart:async';

import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mini_trade_lab/core/socket/mock_sails_socket_client.dart';
import 'package:mini_trade_lab/core/socket/socket_topic_manager.dart';
import 'package:mini_trade_lab/core/theme/app_theme.dart';
import 'package:mini_trade_lab/features/market/domain/entities/stock_quote.dart';
import 'package:mini_trade_lab/features/market/domain/repositories/market_repository.dart';
import 'package:mini_trade_lab/features/order/data/repositories/mock_order_repository.dart';
import 'package:mini_trade_lab/features/order/domain/validators/order_validator.dart';
import 'package:mini_trade_lab/features/order/presentation/bloc/order_bloc.dart';
import 'package:mini_trade_lab/features/order/presentation/pages/order_screen.dart';
import 'package:mocktail/mocktail.dart';

class _MockMarketRepository extends Mock implements MarketRepository {}

void main() {
  testWidgets('Nhập sai OTP trong bottom sheet không gây lỗi widget lifecycle',
      (tester) async {
    final socketClient = MockSailsSocketClient();
    final topicManager = SocketTopicManager(socketClient);
    final marketRepo = _MockMarketRepository();
    final orderRepo = MockOrderRepository(
      socketClient: socketClient,
      topicManager: topicManager,
    );

    final bidQuote = StockQuote(
      symbol: 'BID',
      exchange: 'HOSE',
      refPrice: Decimal.fromInt(48500),
      ceilingPrice: Decimal.fromInt(51850),
      floorPrice: Decimal.fromInt(45150),
      matchPrice: Decimal.fromInt(48500),
      change: Decimal.zero,
      changePercent: Decimal.zero,
      totalVolume: 100000,
      bestBidPrice: Decimal.fromInt(48450),
      bestBidVolume: 5000,
      bestAskPrice: Decimal.fromInt(48550),
      bestAskVolume: 4000,
    );

    when(() => marketRepo.watchQuote('BID'))
        .thenAnswer((_) => Stream.value(bidQuote));
    when(() => marketRepo.releaseQuoteStream('BID')).thenReturn(null);

    final bloc = OrderBloc(
      marketRepository: marketRepo,
      orderRepository: orderRepo,
      validator: OrderValidator(),
    )..add(OrderStarted(symbol: 'BID', initialQuote: bidQuote));

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: BlocProvider.value(
          value: bloc,
          child: const OrderScreen(symbol: 'BID'),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    // Nhấn Đặt lệnh Mua để mở bottom sheet OTP
    await tester.tap(find.text('ĐẶT LỆNH MUA'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Xác thực SmartOTP / PIN (Bước 2)'), findsOneWidget);

    // Nhập sai OTP và nhấn Xác nhận lệnh
    await tester.enterText(
      find.widgetWithText(TextField, 'Mã PIN / SmartOTP (6 số)'),
      '000000',
    );
    await tester.tap(find.text('Xác nhận lệnh'));

    // Pump từng frame giống animation thật để kiểm tra không dispose controller quá sớm
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }

    expect(find.textContaining('không đúng'), findsOneWidget);

    // Dọn dẹp tài nguyên sau khi test hoàn tất
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 100));
    unawaited(bloc.close());
    socketClient.dispose();
    unawaited(topicManager.dispose());
  });

  testWidgets('Nhấn Quay lại trên bottom sheet OTP đóng an toàn không lỗi',
      (tester) async {
    final socketClient = MockSailsSocketClient();
    final topicManager = SocketTopicManager(socketClient);
    final marketRepo = _MockMarketRepository();
    final orderRepo = MockOrderRepository(
      socketClient: socketClient,
      topicManager: topicManager,
    );

    final bidQuote = StockQuote(
      symbol: 'BID',
      exchange: 'HOSE',
      refPrice: Decimal.fromInt(48500),
      ceilingPrice: Decimal.fromInt(51850),
      floorPrice: Decimal.fromInt(45150),
      matchPrice: Decimal.fromInt(48500),
      change: Decimal.zero,
      changePercent: Decimal.zero,
      totalVolume: 100000,
      bestBidPrice: Decimal.fromInt(48450),
      bestBidVolume: 5000,
      bestAskPrice: Decimal.fromInt(48550),
      bestAskVolume: 4000,
    );

    when(() => marketRepo.watchQuote('BID'))
        .thenAnswer((_) => Stream.value(bidQuote));
    when(() => marketRepo.releaseQuoteStream('BID')).thenReturn(null);

    final bloc = OrderBloc(
      marketRepository: marketRepo,
      orderRepository: orderRepo,
      validator: OrderValidator(),
    )..add(OrderStarted(symbol: 'BID', initialQuote: bidQuote));

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: BlocProvider.value(
          value: bloc,
          child: const OrderScreen(symbol: 'BID'),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    await tester.tap(find.text('ĐẶT LỆNH MUA'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Xác thực SmartOTP / PIN (Bước 2)'), findsOneWidget);

    await tester.tap(find.text('Quay lại'));
    for (var i = 0; i < 15; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }

    expect(find.text('Xác thực SmartOTP / PIN (Bước 2)'), findsNothing);
    expect(bloc.state.submitStatus, OrderSubmitStatus.idle);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 100));
    unawaited(bloc.close());
    socketClient.dispose();
    unawaited(topicManager.dispose());
  });
}
