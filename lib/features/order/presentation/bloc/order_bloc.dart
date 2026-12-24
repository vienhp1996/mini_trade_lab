import 'dart:async';

import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:decimal/decimal.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:mini_trade_lab/core/network/app_failure.dart';
import 'package:mini_trade_lab/features/market/domain/entities/stock_quote.dart';
import 'package:mini_trade_lab/features/market/domain/repositories/market_repository.dart';
import 'package:mini_trade_lab/features/order/domain/entities/order_entities.dart';
import 'package:mini_trade_lab/features/order/domain/repositories/order_repository.dart';
import 'package:mini_trade_lab/features/order/domain/validators/order_validator.dart';

/// Các sự kiện màn Chi tiết mã & Đặt lệnh 2 bước.
sealed class OrderEvent extends Equatable {
  const OrderEvent();

  @override
  List<Object?> get props => [];
}

final class OrderStarted extends OrderEvent {
  const OrderStarted({required this.symbol, this.initialQuote});

  final String symbol;
  final StockQuote? initialQuote;

  @override
  List<Object?> get props => [symbol, initialQuote];
}

final class _QuoteTickReceived extends OrderEvent {
  const _QuoteTickReceived(this.quote);
  final StockQuote quote;

  @override
  List<Object?> get props => [quote];
}

final class _OrderBookReceived extends OrderEvent {
  const _OrderBookReceived(this.levels);
  final List<OrderBookLevel> levels;

  @override
  List<Object?> get props => [levels];
}

final class _OrderStatusUpdated extends OrderEvent {
  const _OrderStatusUpdated(this.record);
  final OrderRecord record;

  @override
  List<Object?> get props => [record];
}

/// Bước 1: Người dùng nhấn Đặt lệnh (được gắn `droppable()` chống bấm đúp).
final class OrderSubmitRequested extends OrderEvent {
  const OrderSubmitRequested({
    required this.side,
    required this.priceInput,
    required this.quantityInput,
  });

  final OrderSide side;
  final String priceInput;
  final String quantityInput;

  @override
  List<Object?> get props => [side, priceInput, quantityInput];
}

/// Bước 2: Người dùng nhập PIN/OTP xác nhận lệnh.
final class OrderOtpConfirmed extends OrderEvent {
  const OrderOtpConfirmed({
    required this.otpCode,
    required this.isSaveVerify,
  });

  final String otpCode;
  final bool isSaveVerify;

  @override
  List<Object?> get props => [otpCode, isSaveVerify];
}

final class OrderOtpCancelled extends OrderEvent {
  const OrderOtpCancelled();
}

enum OrderSubmitStatus { idle, validating, awaitingOtp, submitting, success, error }

class OrderState extends Equatable {
  const OrderState({
    this.symbol = '',
    this.quote,
    this.orderBook = const [],
    this.orders = const [],
    required this.buyingPower,
    this.submitStatus = OrderSubmitStatus.idle,
    this.pendingCommand,
    this.pendingPrecheck,
    this.message,
  });

  final String symbol;
  final StockQuote? quote;
  final List<OrderBookLevel> orderBook;
  final List<OrderRecord> orders;
  final Decimal buyingPower;
  final OrderSubmitStatus submitStatus;
  final PlaceOrderCommand? pendingCommand;
  final PrecheckOrderResult? pendingPrecheck;
  final String? message;

  OrderState copyWith({
    String? symbol,
    StockQuote? quote,
    List<OrderBookLevel>? orderBook,
    List<OrderRecord>? orders,
    Decimal? buyingPower,
    OrderSubmitStatus? submitStatus,
    PlaceOrderCommand? pendingCommand,
    PrecheckOrderResult? pendingPrecheck,
    bool clearPending = false,
    String? message,
  }) {
    return OrderState(
      symbol: symbol ?? this.symbol,
      quote: quote ?? this.quote,
      orderBook: orderBook ?? this.orderBook,
      orders: orders ?? this.orders,
      buyingPower: buyingPower ?? this.buyingPower,
      submitStatus: submitStatus ?? this.submitStatus,
      pendingCommand: clearPending ? null : (pendingCommand ?? this.pendingCommand),
      pendingPrecheck:
          clearPending ? null : (pendingPrecheck ?? this.pendingPrecheck),
      message: message,
    );
  }

  @override
  List<Object?> get props => [
        symbol,
        quote,
        orderBook,
        orders,
        buyingPower,
        submitStatus,
        pendingCommand,
        pendingPrecheck,
        message,
      ];
}

/// BLoC đặt lệnh 2 bước (`Precheck -> OTP/PIN -> Confirm`) + Sổ lệnh 10 bước realtime.
class OrderBloc extends Bloc<OrderEvent, OrderState> {
  OrderBloc({
    required this._marketRepository,
    required this._orderRepository,
    required this._validator,
    Decimal? initialBuyingPower,
  }) : super(
          OrderState(
            buyingPower: initialBuyingPower ?? Decimal.fromInt(200000000),
          ),
        ) {
    on<OrderStarted>(_onStarted);
    on<_QuoteTickReceived>(_onQuoteTick);
    on<_OrderBookReceived>(_onOrderBook);
    on<_OrderStatusUpdated>(_onOrderStatusUpdated);
    // `droppable()` bỏ qua mọi event bấm đúp khi yêu cầu đặt lệnh trước đang xử lý.
    on<OrderSubmitRequested>(_onSubmitRequested, transformer: droppable());
    on<OrderOtpConfirmed>(_onOtpConfirmed, transformer: droppable());
    on<OrderOtpCancelled>(_onOtpCancelled);
  }

  final MarketRepository _marketRepository;
  final OrderRepository _orderRepository;
  final OrderValidator _validator;

  StreamSubscription<StockQuote>? _quoteSub;
  StreamSubscription<List<OrderBookLevel>>? _bookSub;
  StreamSubscription<OrderRecord>? _orderUpdateSub;
  String? _subscribedSymbol;

  Future<void> _onStarted(OrderStarted event, Emitter<OrderState> emit) async {
    await _cleanupSubscriptions();
    _subscribedSymbol = event.symbol;

    emit(state.copyWith(symbol: event.symbol, quote: event.initialQuote));

    _quoteSub = _marketRepository
        .watchQuote(event.symbol)
        .listen((q) => add(_QuoteTickReceived(q)));
    _bookSub = _orderRepository
        .watchOrderBook(event.symbol)
        .listen((levels) => add(_OrderBookReceived(levels)));
    _orderUpdateSub = _orderRepository
        .watchOrderUpdates()
        .listen((record) => add(_OrderStatusUpdated(record)));
  }

  void _onQuoteTick(_QuoteTickReceived event, Emitter<OrderState> emit) {
    final nextState = state.copyWith(quote: event.quote);
    if (kDebugMode) {
      if (nextState == state) {
        debugPrint(
          '[Equatable][OrderBloc][${event.quote.symbol}] SKIP emit '
          '(quote trùng state cũ: giá=${event.quote.matchPrice} KL=${event.quote.totalVolume})',
        );
      } else {
        debugPrint(
          '[Equatable][OrderBloc][${event.quote.symbol}] EMIT quote mới '
          '(giá=${event.quote.matchPrice} KL=${event.quote.totalVolume})',
        );
      }
    }
    emit(nextState);
  }

  void _onOrderBook(_OrderBookReceived event, Emitter<OrderState> emit) {
    emit(state.copyWith(orderBook: event.levels));
  }

  void _onOrderStatusUpdated(
    _OrderStatusUpdated event,
    Emitter<OrderState> emit,
  ) {
    final updated = state.orders
        .map((o) => o.orderId == event.record.orderId ? event.record : o)
        .toList(growable: false);
    emit(state.copyWith(orders: updated));
  }

  Future<void> _onSubmitRequested(
    OrderSubmitRequested event,
    Emitter<OrderState> emit,
  ) async {
    final quote = state.quote;
    if (quote == null) {
      emit(state.copyWith(
        submitStatus: OrderSubmitStatus.error,
        message: 'Chưa có dữ liệu giá của mã chứng khoán.',
      ));
      return;
    }

    final parsedPrice = Decimal.tryParse(event.priceInput.replaceAll(',', '').trim());
    final parsedQty = int.tryParse(event.quantityInput.replaceAll(',', '').trim());
    if (parsedPrice == null || parsedQty == null) {
      emit(state.copyWith(
        submitStatus: OrderSubmitStatus.error,
        message: 'Giá hoặc khối lượng không đúng định dạng số.',
      ));
      return;
    }

    final command = PlaceOrderCommand(
      symbol: quote.symbol,
      exchange: quote.exchange,
      side: event.side,
      price: parsedPrice,
      quantity: parsedQty,
    );

    emit(state.copyWith(submitStatus: OrderSubmitStatus.validating));

    try {
      _validator.validate(
        command: command,
        floorPrice: quote.floorPrice,
        ceilingPrice: quote.ceilingPrice,
        buyingPower: state.buyingPower,
      );

      final precheck = await _orderRepository.precheckOrder(command);

      if (precheck.verified) {
        // Đã lưu xác thực trong phiên (`isSaveVerify = true`) -> đẩy lệnh luôn.
        await _executeCreateOrder(
          emit: emit,
          command: command,
          precheck: precheck,
          otpCode: '',
          isSaveVerify: true,
        );
      } else {
        emit(state.copyWith(
          submitStatus: OrderSubmitStatus.awaitingOtp,
          pendingCommand: command,
          pendingPrecheck: precheck,
        ));
      }
    } on AppFailure catch (e) {
      emit(state.copyWith(
        submitStatus: OrderSubmitStatus.error,
        message: e.message,
      ));
    }
  }

  Future<void> _onOtpConfirmed(
    OrderOtpConfirmed event,
    Emitter<OrderState> emit,
  ) async {
    final command = state.pendingCommand;
    final precheck = state.pendingPrecheck;
    if (command == null || precheck == null) return;

    await _executeCreateOrder(
      emit: emit,
      command: command,
      precheck: precheck,
      otpCode: event.otpCode,
      isSaveVerify: event.isSaveVerify,
    );
  }

  void _onOtpCancelled(OrderOtpCancelled event, Emitter<OrderState> emit) {
    emit(state.copyWith(
      submitStatus: OrderSubmitStatus.idle,
      clearPending: true,
    ));
  }

  Future<void> _executeCreateOrder({
    required Emitter<OrderState> emit,
    required PlaceOrderCommand command,
    required PrecheckOrderResult precheck,
    required String otpCode,
    required bool isSaveVerify,
  }) async {
    emit(state.copyWith(submitStatus: OrderSubmitStatus.submitting));
    try {
      final created = await _orderRepository.createOrder(
        command: command,
        transactionId: precheck.transactionId,
        tokenId: precheck.tokenId,
        otpCode: otpCode,
        isSaveVerify: isSaveVerify,
      );
      final cost = _validator.calculateCost(
        price: command.price,
        quantity: command.quantity,
      );
      final nextBuyingPower = command.side == OrderSide.buy
          ? state.buyingPower - cost.totalRequired
          : state.buyingPower;

      emit(state.copyWith(
        submitStatus: OrderSubmitStatus.success,
        orders: [created, ...state.orders],
        buyingPower: nextBuyingPower,
        clearPending: true,
        message: 'Đã gửi lệnh ${created.orderId} (${created.symbol})',
      ));
    } on AppFailure catch (e) {
      emit(state.copyWith(
        submitStatus: OrderSubmitStatus.error,
        message: e.message,
      ));
    }
  }

  Future<void> _cleanupSubscriptions() async {
    final symbol = _subscribedSymbol;
    await _quoteSub?.cancel();
    await _bookSub?.cancel();
    await _orderUpdateSub?.cancel();
    _quoteSub = null;
    _bookSub = null;
    _orderUpdateSub = null;
    if (symbol != null) {
      _marketRepository.releaseQuoteStream(symbol);
      _orderRepository.releaseOrderBook(symbol);
      _orderRepository.releaseOrderUpdates();
      _subscribedSymbol = null;
    }
  }

  @override
  Future<void> close() async {
    await _cleanupSubscriptions();
    return super.close();
  }
}
