import 'dart:developer' as developer;

import 'package:flutter_bloc/flutter_bloc.dart';

/// Observer ghi nhận mọi sự kiện và chuyển đổi trạng thái BLoC.
///
/// Trong app chứng khoán thật, đây là nơi gắn audit trail cho các hành động nhạy cảm
/// (Đặt lệnh, Sửa/Hủy lệnh, Chuyển tiền) — chú ý KHÔNG log mật khẩu / PIN / token.
class AppBlocObserver extends BlocObserver {
  @override
  void onEvent(Bloc<dynamic, dynamic> bloc, Object? event) {
    super.onEvent(bloc, event);
    developer.log(
      'Event -> ${event.runtimeType}',
      name: bloc.runtimeType.toString(),
    );
  }

  @override
  void onError(BlocBase<dynamic> bloc, Object error, StackTrace stackTrace) {
    developer.log(
      'Error -> $error',
      name: bloc.runtimeType.toString(),
      error: error,
      stackTrace: stackTrace,
    );
    super.onError(bloc, error, stackTrace);
  }
}
