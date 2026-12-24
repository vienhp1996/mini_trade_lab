import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:mini_trade_lab/app/router/app_router.dart';
import 'package:mini_trade_lab/core/theme/app_theme.dart';

class MiniTradeLabApp extends StatefulWidget {
  const MiniTradeLabApp({super.key});

  @override
  State<MiniTradeLabApp> createState() => _MiniTradeLabAppState();
}

class _MiniTradeLabAppState extends State<MiniTradeLabApp> {
  ThemeMode _themeMode = ThemeMode.dark;
  late final GoRouter _router;

  @override
  void initState() {
    super.initState();
    _router = buildAppRouter(onToggleTheme: _toggleTheme);
  }

  void _toggleTheme() {
    setState(() {
      _themeMode =
          _themeMode == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
    });
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'Mini Trade Lab',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: _themeMode,
      routerConfig: _router,
    );
  }
}
