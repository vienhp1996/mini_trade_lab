import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:mini_trade_lab/app/app.dart';
import 'package:mini_trade_lab/app/app_bloc_observer.dart';
import 'package:mini_trade_lab/core/di/injection.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  Bloc.observer = AppBlocObserver();
  setupDependencies();
  runApp(const MiniTradeLabApp());
}
