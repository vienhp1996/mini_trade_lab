import 'dart:convert';
import 'dart:isolate';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:mini_trade_lab/core/di/injection.dart';
import 'package:mini_trade_lab/core/socket/mock_sails_socket_client.dart';

/// Kết quả 1 lần chạy giả lập parse JSON nặng ~5 giây.
class _DemoRunResult {
  const _DemoRunResult({
    required this.elapsedMs,
    required this.rounds,
    required this.totalItems,
    required this.maxFrameGapMs,
    required this.framesDuringLoad,
  });

  final int elapsedMs;
  final int rounds;
  final int totalItems;
  final int maxFrameGapMs;
  final int framesDuringLoad;
}

/// Hàm static/top-level để `Isolate.run` không capture `State` (`this`).
/// Lặp `jsonDecode` thật trong 5 giây để mô phỏng tác vụ parse nặng CPU.
({int elapsedMs, int rounds, int totalItems}) _heavyJsonParse5s(
  String rawJson,
) {
  final sw = Stopwatch()..start();
  var rounds = 0;
  var totalItems = 0;

  while (sw.elapsedMilliseconds < 5000) {
    final decoded = jsonDecode(rawJson) as Map<String, dynamic>;
    final list = decoded['d'];
    if (list is List) {
      totalItems += list.length;
    }
    rounds++;
  }

  sw.stop();
  return (
    elapsedMs: sw.elapsedMilliseconds,
    rounds: rounds,
    totalItems: totalItems,
  );
}

/// Chạy [_heavyJsonParse5s] trong background isolate từ hàm top-level
/// để closure KHÔNG vô tình capture `this` (State / Ticker / Widget tree).
Future<({int elapsedMs, int rounds, int totalItems})>
    _runHeavyParseInBackground(String rawJson) {
  return Isolate.run(() => _heavyJsonParse5s(rawJson));
}

/// Màn hình Lab so sánh trực quan:
/// - Parse JSON nặng 5s trên **Main Isolate** -> UI đơ cứng, spinner đứng im, chạm không ăn.
/// - Parse JSON nặng 5s bằng **`Isolate.run`** -> Vẫn chờ 5s nhưng UI mượt, xoay đều, bấm nút vẫn phản hồi.
class IsolateDemoPage extends StatefulWidget {
  const IsolateDemoPage({super.key});

  @override
  State<IsolateDemoPage> createState() => _IsolateDemoPageState();
}

class _IsolateDemoPageState extends State<IsolateDemoPage>
    with SingleTickerProviderStateMixin {
  late final String _sampleJson;
  late final Ticker _ticker;

  Duration _lastTick = Duration.zero;
  int _frameCount = 0;
  int _lastFrameGapMs = 0;
  int _maxGapDuringLoadMs = 0;
  int _framesAtLoadStart = 0;
  int _tapCount = 0;

  bool _isLoading = false;
  String? _runningMode;
  String? _statusMessage;

  _DemoRunResult? _mainIsolateResult;
  _DemoRunResult? _backgroundIsolateResult;

  @override
  void initState() {
    super.initState();
    _sampleJson = getIt<TradeSocketClient>().buildInitialSnapshotJson(
      count: 60,
    );

    _ticker = createTicker((elapsed) {
      final gapMs = _lastTick == Duration.zero
          ? 0
          : (elapsed - _lastTick).inMilliseconds;
      _lastTick = elapsed;
      if (!mounted) return;
      setState(() {
        _frameCount++;
        _lastFrameGapMs = gapMs;
        if (_isLoading && gapMs > _maxGapDuringLoadMs) {
          _maxGapDuringLoadMs = gapMs;
        }
      });
    })..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  Future<void> _runWithoutIsolate() async {
    if (_isLoading) return;
    setState(() {
      _isLoading = true;
      _runningMode = 'Main Isolate';
      _maxGapDuringLoadMs = 0;
      _framesAtLoadStart = _frameCount;
      _statusMessage = 'Đang parse 5s trên Main Isolate... (thử chạm màn hình!)';
    });

    // Chờ 1 frame để Flutter kịp vẽ spinner trước khi Main Isolate bị khóa cứng 5 giây.
    await Future<void>.delayed(const Duration(milliseconds: 32));
    if (!mounted) return;

    final result = _heavyJsonParse5s(_sampleJson);
    // Đợi frame kế tiếp sau khi hết đơ để Ticker đo chính xác khoảng khựng ~5000ms.
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;

    final framesDuringLoad = _frameCount - _framesAtLoadStart;
    final maxGap = _maxGapDuringLoadMs > result.elapsedMs
        ? _maxGapDuringLoadMs
        : result.elapsedMs;

    setState(() {
      _isLoading = false;
      _runningMode = null;
      _mainIsolateResult = _DemoRunResult(
        elapsedMs: result.elapsedMs,
        rounds: result.rounds,
        totalItems: result.totalItems,
        maxFrameGapMs: maxGap,
        framesDuringLoad: framesDuringLoad,
      );
      _statusMessage =
          'Xong Main Isolate: ${(result.elapsedMs / 1000).toStringAsFixed(2)}s — UI bị khựng!';
    });
  }

  Future<void> _runWithIsolate() async {
    if (_isLoading) return;
    setState(() {
      _isLoading = true;
      _runningMode = 'Isolate.run';
      _maxGapDuringLoadMs = 0;
      _framesAtLoadStart = _frameCount;
      _statusMessage =
          'Đang parse 5s bằng Isolate.run... (thử chạm màn hình, spinner vẫn xoay!)';
    });

    try {
      final result = await _runHeavyParseInBackground(_sampleJson);
      if (!mounted) return;

      final framesDuringLoad = _frameCount - _framesAtLoadStart;
      setState(() {
        _isLoading = false;
        _runningMode = null;
        _backgroundIsolateResult = _DemoRunResult(
          elapsedMs: result.elapsedMs,
          rounds: result.rounds,
          totalItems: result.totalItems,
          maxFrameGapMs: _maxGapDuringLoadMs,
          framesDuringLoad: framesDuringLoad,
        );
        _statusMessage =
            'Xong Isolate.run: ${(result.elapsedMs / 1000).toStringAsFixed(2)}s — UI vẫn mượt!';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _runningMode = null;
        _statusMessage = 'Lỗi Isolate.run: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Lab: Isolate vs Main Thread (5s)')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // 1. Khu vực quan sát độ mượt UI theo thời gian thực.
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Row(
                    children: [
                      const SizedBox(
                        width: 44,
                        height: 44,
                        child: CircularProgressIndicator(strokeWidth: 4),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _isLoading
                                  ? 'Đang chạy: $_runningMode'
                                  : 'UI đang rảnh',
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Frame: $_frameCount · Gap gần nhất: ${_lastFrameGapMs}ms',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            if (_statusMessage != null) ...[
                              const SizedBox(height: 4),
                              Text(
                                _statusMessage!,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: _isLoading
                                      ? colorScheme.primary
                                      : colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () => setState(() => _tapCount++),
                      icon: const Icon(Icons.touch_app),
                      label: Text('Chạm thử khi đang load (Đã bấm: $_tapCount)'),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          // 2. Hai nút kích hoạt test 5s.
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: Colors.red.shade700,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
            onPressed: _isLoading ? null : _runWithoutIsolate,
            icon: const Icon(Icons.block),
            label: const Text('Chạy KHÔNG dùng Isolate (5s - Đơ UI)'),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: Colors.green.shade700,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
            onPressed: _isLoading ? null : _runWithIsolate,
            icon: const Icon(Icons.bolt),
            label: const Text('Chạy CÓ dùng Isolate.run (5s - Mượt UI)'),
          ),
          const SizedBox(height: 20),

          // 3. Bảng so sánh kết quả hai lần chạy.
          const Text(
            'So sánh kết quả',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _ResultCard(
                  title: 'Không Isolate',
                  accentColor: Colors.red.shade400,
                  result: _mainIsolateResult,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _ResultCard(
                  title: 'Có Isolate.run',
                  accentColor: Colors.green.shade400,
                  result: _backgroundIsolateResult,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Text(
            'Mẹo quan sát: Cả 2 nút đều làm công việc jsonDecode thật mất ~5 giây. '
            'Bấm thử nút "Chạm thử khi đang load" và nhìn vòng quay ngay sau khi bấm chạy để thấy rõ sự khác biệt.',
            style: TextStyle(fontSize: 12, color: Colors.grey),
          ),
        ],
      ),
    );
  }
}

class _ResultCard extends StatelessWidget {
  const _ResultCard({
    required this.title,
    required this.accentColor,
    required this.result,
  });

  final String title;
  final Color accentColor;
  final _DemoRunResult? result;

  @override
  Widget build(BuildContext context) {
    final data = result;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: accentColor,
              ),
            ),
            const Divider(height: 16),
            if (data == null)
              const Text(
                'Chưa chạy',
                style: TextStyle(fontSize: 12, color: Colors.grey),
              )
            else ...[
              Text(
                'Thời gian: ${(data.elapsedMs / 1000).toStringAsFixed(2)}s',
                style: const TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 4),
              Text(
                'Số vòng parse: ${data.rounds}',
                style: const TextStyle(fontSize: 12),
              ),
              const SizedBox(height: 4),
              Text(
                'Frame vẽ được: ${data.framesDuringLoad}',
                style: const TextStyle(fontSize: 12),
              ),
              const SizedBox(height: 4),
              Text(
                'Khựng lâu nhất: ${data.maxFrameGapMs}ms',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: data.maxFrameGapMs > 500
                      ? Colors.red.shade400
                      : Colors.green.shade400,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
