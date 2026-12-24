import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:mini_trade_lab/core/network/app_failure.dart';
import 'package:mini_trade_lab/features/market/domain/entities/stock_quote.dart';
import 'package:mini_trade_lab/features/market/domain/repositories/market_repository.dart';

/// Các sự kiện của màn Bảng giá (Dart 3 sealed class).
sealed class MarketEvent extends Equatable {
  const MarketEvent();

  @override
  List<Object?> get props => [];
}

/// Tải danh sách mã ban đầu (có thể truyền [count] = 1000 để test Isolate.run).
final class MarketLoaded extends MarketEvent {
  const MarketLoaded({this.count = 60});
  final int count;

  @override
  List<Object?> get props => [count];
}

/// Đổi bộ lọc sàn (`ALL`, `HOSE`, `HNX`, `UPCOM`).
final class MarketExchangeFilterChanged extends MarketEvent {
  const MarketExchangeFilterChanged(this.exchange);
  final String exchange;

  @override
  List<Object?> get props => [exchange];
}

/// Đổi từ khóa tìm kiếm mã chứng khoán.
final class MarketSearchChanged extends MarketEvent {
  const MarketSearchChanged(this.query);
  final String query;

  @override
  List<Object?> get props => [query];
}

enum MarketStatus { initial, loading, ready, failure }

class MarketState extends Equatable {
  const MarketState({
    this.status = MarketStatus.initial,
    this.allQuotes = const [],
    this.exchangeFilter = 'ALL',
    this.searchQuery = '',
    this.errorMessage,
  });

  final MarketStatus status;
  final List<StockQuote> allQuotes;
  final String exchangeFilter;
  final String searchQuery;
  final String? errorMessage;

  /// Danh sách sau khi áp bộ lọc sàn & tìm kiếm.
  List<StockQuote> get visibleQuotes {
    final q = searchQuery.trim().toUpperCase();
    return allQuotes.where((item) {
      final matchExchange =
          exchangeFilter == 'ALL' || item.exchange == exchangeFilter;
      final matchQuery = q.isEmpty || item.symbol.contains(q);
      return matchExchange && matchQuery;
    }).toList(growable: false);
  }

  MarketState copyWith({
    MarketStatus? status,
    List<StockQuote>? allQuotes,
    String? exchangeFilter,
    String? searchQuery,
    String? errorMessage,
  }) {
    return MarketState(
      status: status ?? this.status,
      allQuotes: allQuotes ?? this.allQuotes,
      exchangeFilter: exchangeFilter ?? this.exchangeFilter,
      searchQuery: searchQuery ?? this.searchQuery,
      errorMessage: errorMessage,
    );
  }

  @override
  List<Object?> get props => [
        status,
        allQuotes,
        exchangeFilter,
        searchQuery,
        errorMessage,
      ];
}

/// BLoC quản lý danh sách mã hiển thị trên Bảng giá.
///
/// LƯU Ý KIẾN TRÚC:
/// BLoC này KHÔNG chứa tick giá realtime của cả 60 mã để tránh rebuild toàn bộ `ListView`
/// mỗi 20ms. Thay vào đó, từng [StockPriceRow] tự subscribe stream riêng của đúng mã đó.
class MarketBloc extends Bloc<MarketEvent, MarketState> {
  MarketBloc(this._repository) : super(const MarketState()) {
    on<MarketLoaded>(_onLoaded);
    on<MarketExchangeFilterChanged>(_onExchangeFilterChanged);
    on<MarketSearchChanged>(_onSearchChanged);
  }

  final MarketRepository _repository;

  Future<void> _onLoaded(MarketLoaded event, Emitter<MarketState> emit) async {
    emit(state.copyWith(status: MarketStatus.loading));
    try {
      final quotes = await _repository.fetchInitialQuotes(count: event.count);
      emit(state.copyWith(status: MarketStatus.ready, allQuotes: quotes));
    } on AppFailure catch (e) {
      emit(state.copyWith(status: MarketStatus.failure, errorMessage: e.message));
    } catch (e) {
      emit(state.copyWith(
        status: MarketStatus.failure,
        errorMessage: 'Không thể tải bảng giá: $e',
      ));
    }
  }

  void _onExchangeFilterChanged(
    MarketExchangeFilterChanged event,
    Emitter<MarketState> emit,
  ) {
    final nextState = state.copyWith(exchangeFilter: event.exchange);
    if (kDebugMode) {
      if (nextState == state) {
        debugPrint(
          '[Equatable][MarketBloc] SKIP emit '
          '(exchangeFilter="${event.exchange}" trùng state cũ)',
        );
      } else {
        debugPrint(
          '[Equatable][MarketBloc] EMIT state mới '
          '(exchangeFilter: "${state.exchangeFilter}" -> "${event.exchange}")',
        );
      }
    }
    emit(nextState);
  }

  void _onSearchChanged(
    MarketSearchChanged event,
    Emitter<MarketState> emit,
  ) {
    final nextState = state.copyWith(searchQuery: event.query);
    if (kDebugMode) {
      if (nextState == state) {
        debugPrint(
          '[Equatable][MarketBloc] SKIP emit '
          '(searchQuery="${event.query}" trùng state cũ)',
        );
      } else {
        debugPrint(
          '[Equatable][MarketBloc] EMIT state mới '
          '(searchQuery: "${state.searchQuery}" -> "${event.query}")',
        );
      }
    }
    emit(nextState);
  }
}
