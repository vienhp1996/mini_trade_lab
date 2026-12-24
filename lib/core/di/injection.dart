import 'package:get_it/get_it.dart';
import 'package:mini_trade_lab/core/socket/mock_sails_socket_client.dart';
import 'package:mini_trade_lab/core/socket/socket_topic_manager.dart';
import 'package:mini_trade_lab/features/market/data/repositories/market_repository_impl.dart';
import 'package:mini_trade_lab/features/market/domain/repositories/market_repository.dart';
import 'package:mini_trade_lab/features/market/presentation/bloc/market_bloc.dart';
import 'package:mini_trade_lab/features/order/data/repositories/mock_order_repository.dart';
import 'package:mini_trade_lab/features/order/domain/repositories/order_repository.dart';
import 'package:mini_trade_lab/features/order/domain/validators/order_validator.dart';
import 'package:mini_trade_lab/features/order/presentation/bloc/order_bloc.dart';

/// Container Dependency Injection toàn ứng dụng (`get_it`).
final GetIt getIt = GetIt.instance;

/// Đăng ký toàn bộ dependency trước khi `runApp`.
///
/// Quy ước vòng đời:
/// - `registerLazySingleton`: Core, Socket, Repository, Validator (1 bản duy nhất toàn app).
/// - `registerFactory`: BLoC theo màn hình (mỗi lần mở màn tạo mới, đóng màn `BlocProvider` tự `close()`).
void setupDependencies() {
  // 1. Core / Realtime Socket
  getIt.registerLazySingleton<TradeSocketClient>(
    () => MockSailsSocketClient(initialTicksPerSecond: 25)..connect(),
  );
  getIt.registerLazySingleton<SocketTopicManager>(
    () => SocketTopicManager(getIt<TradeSocketClient>()),
  );

  // 2. Repositories & Domain Validators
  getIt.registerLazySingleton<MarketRepository>(
    () => MarketRepositoryImpl(
      socketClient: getIt<TradeSocketClient>(),
      topicManager: getIt<SocketTopicManager>(),
    ),
  );
  getIt.registerLazySingleton<OrderRepository>(
    () => MockOrderRepository(
      socketClient: getIt<TradeSocketClient>(),
      topicManager: getIt<SocketTopicManager>(),
    ),
  );
  getIt.registerLazySingleton<OrderValidator>(OrderValidator.new);

  // 3. BLoCs (LUÔN dùng registerFactory cho BLoC theo màn hình)
  getIt.registerFactory<MarketBloc>(
    () => MarketBloc(getIt<MarketRepository>()),
  );
  getIt.registerFactory<OrderBloc>(
    () => OrderBloc(
      marketRepository: getIt<MarketRepository>(),
      orderRepository: getIt<OrderRepository>(),
      validator: getIt<OrderValidator>(),
    ),
  );
}
