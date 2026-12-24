import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mini_trade_lab/app/app.dart';
import 'package:mini_trade_lab/core/di/injection.dart';
import 'package:mini_trade_lab/core/socket/mock_sails_socket_client.dart';
import 'package:mini_trade_lab/core/socket/socket_topic_manager.dart';

void main() {
  setUp(() async {
    await getIt.reset();
    setupDependencies();
  });

  tearDown(() async {
    if (getIt.isRegistered<SocketTopicManager>()) {
      await getIt<SocketTopicManager>().dispose();
    }
    if (getIt.isRegistered<TradeSocketClient>()) {
      getIt<TradeSocketClient>().dispose();
    }
    await getIt.reset();
  });

  testWidgets('MiniTradeLabApp khởi động lên màn Bảng giá không lỗi',
      (tester) async {
    await tester.pumpWidget(const MiniTradeLabApp());
    // Chờ Isolate.run parse snapshot ban đầu hoàn tất.
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pump();

    expect(find.text('Mini Trade Lab'), findsOneWidget);
    expect(find.text('BID'), findsOneWidget);

    // Ngắt timer mock socket & unmount cây widget trước khi kết thúc testWidgets.
    getIt<TradeSocketClient>().disconnect();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 350));
  });
}
