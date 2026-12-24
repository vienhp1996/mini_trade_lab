import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:mini_trade_lab/core/di/injection.dart';
import 'package:mini_trade_lab/features/market/domain/entities/stock_quote.dart';
import 'package:mini_trade_lab/features/market/presentation/bloc/market_bloc.dart';
import 'package:mini_trade_lab/features/market/presentation/pages/isolate_demo_page.dart';
import 'package:mini_trade_lab/features/market/presentation/pages/market_board_page.dart';
import 'package:mini_trade_lab/features/order/presentation/bloc/order_bloc.dart';
import 'package:mini_trade_lab/features/order/presentation/pages/order_screen.dart';

/// Khai báo điều hướng bằng `go_router`.
GoRouter buildAppRouter({required VoidCallback onToggleTheme}) {
  return GoRouter(
    initialLocation: '/market',
    routes: [
      GoRoute(
        path: '/market',
        builder: (context, state) => BlocProvider(
          create: (_) => getIt<MarketBloc>()..add(const MarketLoaded(count: 10000)),
          child: MarketBoardPage(onToggleTheme: onToggleTheme),
        ),
      ),
      GoRoute(
        path: '/isolate-demo',
        builder: (context, state) => const IsolateDemoPage(),
      ),
      GoRoute(
        path: '/order/:symbol',
        builder: (context, state) {
          final symbol = state.pathParameters['symbol'] ?? 'BID';
          final initialQuote = state.extra is StockQuote ? state.extra! as StockQuote : null;
          return BlocProvider(
            create: (_) => getIt<OrderBloc>()..add(OrderStarted(symbol: symbol, initialQuote: initialQuote)),
            child: OrderScreen(symbol: symbol),
          );
        },
      ),
    ],
  );
}
