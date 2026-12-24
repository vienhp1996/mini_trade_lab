import 'package:bloc_test/bloc_test.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mini_trade_lab/core/network/app_failure.dart';
import 'package:mini_trade_lab/features/market/domain/entities/stock_quote.dart';
import 'package:mini_trade_lab/features/market/domain/repositories/market_repository.dart';
import 'package:mini_trade_lab/features/order/domain/entities/order_entities.dart';
import 'package:mini_trade_lab/features/order/domain/repositories/order_repository.dart';
import 'package:mini_trade_lab/features/order/domain/validators/order_validator.dart';
import 'package:mini_trade_lab/features/order/presentation/bloc/order_bloc.dart';
import 'package:mocktail/mocktail.dart';

class _MockMarketRepository extends Mock implements MarketRepository {}

class _MockOrderRepository extends Mock implements OrderRepository {}

class _FakePlaceOrderCommand extends Fake implements PlaceOrderCommand {}

void main() {
  late _MockMarketRepository marketRepo;
  late _MockOrderRepository orderRepo;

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

  setUpAll(() {
    registerFallbackValue(_FakePlaceOrderCommand());
  });

  setUp(() {
    marketRepo = _MockMarketRepository();
    orderRepo = _MockOrderRepository();

    when(() => marketRepo.watchQuote(any()))
        .thenAnswer((_) => const Stream.empty());
    when(() => marketRepo.releaseQuoteStream(any())).thenReturn(null);
    when(() => orderRepo.watchOrderBook(any()))
        .thenAnswer((_) => const Stream.empty());
    when(() => orderRepo.releaseOrderBook(any())).thenReturn(null);
    when(() => orderRepo.watchOrderUpdates())
        .thenAnswer((_) => const Stream.empty());
    when(() => orderRepo.releaseOrderUpdates()).thenReturn(null);
  });

  OrderBloc buildBloc() => OrderBloc(
        marketRepository: marketRepo,
        orderRepository: orderRepo,
        validator: OrderValidator(),
      );

  blocTest<OrderBloc, OrderState>(
    'chống double-tap nhờ droppable(): bấm Đặt lệnh 2 lần liên tiếp chỉ gọi precheckOrder 1 lần',
    setUp: () {
      when(() => orderRepo.precheckOrder(any())).thenAnswer((_) async {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        return const PrecheckOrderResult(
          transactionId: 'TX-1',
          tokenId: 'TK-1',
          authType: 'SMART_OTP',
          verified: false,
        );
      });
    },
    build: buildBloc,
    act: (bloc) async {
      bloc.add(OrderStarted(symbol: 'BID', initialQuote: bidQuote));
      await Future<void>.delayed(Duration.zero);
      bloc.add(const OrderSubmitRequested(
        side: OrderSide.buy,
        priceInput: '48500',
        quantityInput: '100',
      ));
      bloc.add(const OrderSubmitRequested(
        side: OrderSide.buy,
        priceInput: '48500',
        quantityInput: '100',
      ));
    },
    wait: const Duration(milliseconds: 100),
    verify: (_) {
      verify(() => orderRepo.precheckOrder(any())).called(1);
    },
    expect: () => [
      isA<OrderState>().having((s) => s.symbol, 'symbol', 'BID'),
      isA<OrderState>()
          .having((s) => s.submitStatus, 'status', OrderSubmitStatus.validating),
      isA<OrderState>().having(
        (s) => s.submitStatus,
        'status',
        OrderSubmitStatus.awaitingOtp,
      ),
    ],
  );

  blocTest<OrderBloc, OrderState>(
    'báo lỗi đúng message khi nhập sai PIN ở Bước 2 (ApiBusinessFailure)',
    setUp: () {
      when(() => orderRepo.precheckOrder(any())).thenAnswer(
        (_) async => const PrecheckOrderResult(
          transactionId: 'TX-2',
          tokenId: 'TK-2',
          authType: 'SMART_OTP',
          verified: false,
        ),
      );
      when(
        () => orderRepo.createOrder(
          command: any(named: 'command'),
          transactionId: any(named: 'transactionId'),
          tokenId: any(named: 'tokenId'),
          otpCode: any(named: 'otpCode'),
          isSaveVerify: any(named: 'isSaveVerify'),
        ),
      ).thenThrow(
        const ApiBusinessFailure(code: 'OTP_INVALID', message: 'Sai mã PIN'),
      );
    },
    build: buildBloc,
    act: (bloc) async {
      bloc.add(OrderStarted(symbol: 'BID', initialQuote: bidQuote));
      await Future<void>.delayed(Duration.zero);
      bloc.add(const OrderSubmitRequested(
        side: OrderSide.buy,
        priceInput: '48500',
        quantityInput: '100',
      ));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      bloc.add(const OrderOtpConfirmed(otpCode: '000000', isSaveVerify: false));
    },
    expect: () => [
      isA<OrderState>().having((s) => s.symbol, 'symbol', 'BID'),
      isA<OrderState>()
          .having((s) => s.submitStatus, 'status', OrderSubmitStatus.validating),
      isA<OrderState>().having(
        (s) => s.submitStatus,
        'status',
        OrderSubmitStatus.awaitingOtp,
      ),
      isA<OrderState>()
          .having((s) => s.submitStatus, 'status', OrderSubmitStatus.submitting),
      isA<OrderState>()
          .having((s) => s.submitStatus, 'status', OrderSubmitStatus.error)
          .having((s) => s.message, 'message', 'Sai mã PIN'),
    ],
  );
}
