import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'package:mini_trade_lab/core/theme/stock_color_extension.dart';
import 'package:mini_trade_lab/features/market/domain/entities/stock_quote.dart';
import 'package:mini_trade_lab/features/order/data/repositories/mock_order_repository.dart';
import 'package:mini_trade_lab/features/order/domain/entities/order_entities.dart';
import 'package:mini_trade_lab/features/order/presentation/bloc/order_bloc.dart';

/// Màn hình 2 — Chi tiết mã, Sổ lệnh 10 bước (`o10:<SYMBOL>`) & Đặt lệnh 2 bước.
class OrderScreen extends StatefulWidget {
  const OrderScreen({super.key, required this.symbol});

  final String symbol;

  @override
  State<OrderScreen> createState() => _OrderScreenState();
}

class _OrderScreenState extends State<OrderScreen> {
  static final _vndFmt = NumberFormat('#,##0', 'en_US');

  final _priceController = TextEditingController();
  final _qtyController = TextEditingController(text: '100');
  OrderSide _side = OrderSide.buy;
  bool _initializedPrice = false;

  @override
  void dispose() {
    _priceController.dispose();
    _qtyController.dispose();
    super.dispose();
  }

  Future<void> _showOtpBottomSheet(BuildContext context) async {
    final bloc = context.read<OrderBloc>();

    final result = await showModalBottomSheet<_OtpSheetResult>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const _OtpBottomSheet(),
    );

    if (bloc.isClosed) return;
    if (result != null) {
      bloc.add(
        OrderOtpConfirmed(
          otpCode: result.otpCode,
          isSaveVerify: result.isSaveVerify,
        ),
      );
    } else {
      bloc.add(const OrderOtpCancelled());
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.stockColors;

    return BlocListener<OrderBloc, OrderState>(
      listenWhen: (prev, curr) =>
          prev.submitStatus != curr.submitStatus || prev.message != curr.message,
      listener: (context, state) {
        if (state.submitStatus == OrderSubmitStatus.awaitingOtp) {
          _showOtpBottomSheet(context);
        } else if (state.submitStatus == OrderSubmitStatus.error &&
            state.message != null) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              backgroundColor: palette.down,
              content: Text(state.message!),
            ),
          );
        } else if (state.submitStatus == OrderSubmitStatus.success &&
            state.message != null) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              backgroundColor: palette.up,
              content: Text(state.message!),
            ),
          );
        }
      },
      child: Scaffold(
        appBar: AppBar(title: Text('Đặt lệnh · ${widget.symbol}')),
        body: BlocBuilder<OrderBloc, OrderState>(
          builder: (context, state) {
            final quote = state.quote;
            if (quote != null && !_initializedPrice) {
              _initializedPrice = true;
              _priceController.text = quote.matchPrice.toString();
            }

            return ListView(
              padding: const EdgeInsets.all(12),
              children: [
                // 1. Tóm tắt giá Trần / TC / Sàn / Khớp
                if (quote != null) _QuoteHeaderCard(quote: quote),
                const SizedBox(height: 12),

                // 2. Sổ lệnh 10 bước giá (chạm giá -> điền vào ô Giá đặt)
                _OrderBookSection(
                  levels: state.orderBook,
                  quote: quote,
                  onPickPrice: (price) {
                    _priceController.text = price.toString();
                  },
                ),
                const SizedBox(height: 12),

                // 3. Form Đặt lệnh
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: palette.cardSurface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: palette.subtleBorder),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Sức mua khả dụng:',
                            style: TextStyle(color: Colors.grey),
                          ),
                          Text(
                            '${_vndFmt.format(state.buyingPower.toBigInt().toInt())} VND',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      SegmentedButton<OrderSide>(
                        segments: const [
                          ButtonSegment(value: OrderSide.buy, label: Text('MUA')),
                          ButtonSegment(value: OrderSide.sell, label: Text('BÁN')),
                        ],
                        selected: {_side},
                        onSelectionChanged: (set) =>
                            setState(() => _side = set.first),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _priceController,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'Giá đặt (VND)',
                                border: OutlineInputBorder(),
                                isDense: true,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextField(
                              controller: _qtyController,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'Khối lượng (lô 100)',
                                border: OutlineInputBorder(),
                                isDense: true,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor:
                              _side == OrderSide.buy ? palette.up : palette.down,
                          foregroundColor: Colors.black,
                        ),
                        onPressed:
                            state.submitStatus == OrderSubmitStatus.validating ||
                                    state.submitStatus ==
                                        OrderSubmitStatus.submitting
                                ? null
                                : () {
                                    context.read<OrderBloc>().add(
                                          OrderSubmitRequested(
                                            side: _side,
                                            priceInput: _priceController.text,
                                            quantityInput: _qtyController.text,
                                          ),
                                        );
                                  },
                        child: Text(
                          state.submitStatus == OrderSubmitStatus.validating ||
                                  state.submitStatus ==
                                      OrderSubmitStatus.submitting
                              ? 'Đang xử lý...'
                              : (_side == OrderSide.buy
                                  ? 'ĐẶT LỆNH MUA'
                                  : 'ĐẶT LỆNH BÁN'),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // 4. Sổ lệnh trong ngày (tự cập nhật từ Chờ khớp -> Khớp lệnh qua topic OD)
                if (state.orders.isNotEmpty) ...[
                  const Text(
                    'Lệnh đã đặt trong phiên (Realtime OD)',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  ...state.orders.map(
                    (o) => Card(
                      child: ListTile(
                        dense: true,
                        title: Text(
                          '${o.side == OrderSide.buy ? "MUA" : "BÁN"} ${o.symbol} · ${o.quantity} @ ${o.price}',
                        ),
                        subtitle: Text('Mã lệnh: ${o.orderId}'),
                        trailing: Chip(label: Text(o.status)),
                      ),
                    ),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

class _QuoteHeaderCard extends StatelessWidget {
  const _QuoteHeaderCard({required this.quote});

  final StockQuote quote;

  @override
  Widget build(BuildContext context) {
    final palette = context.stockColors;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: palette.cardSurface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: palette.subtleBorder),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          _Metric('Khớp', quote.matchPrice.toString(),
              quote.matchColorType.resolve(palette)),
          _Metric('Trần', quote.ceilingPrice.toString(), palette.ceiling),
          _Metric('TC', quote.refPrice.toString(), palette.reference),
          _Metric('Sàn', quote.floorPrice.toString(), palette.floor),
        ],
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric(this.label, this.value, this.color);

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(label, style: const TextStyle(fontSize: 11, color: Colors.grey)),
        const SizedBox(height: 2),
        Text(
          value,
          style: TextStyle(
            fontWeight: FontWeight.w700,
            color: color,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

class _OrderBookSection extends StatelessWidget {
  const _OrderBookSection({
    required this.levels,
    required this.quote,
    required this.onPickPrice,
  });

  final List<OrderBookLevel> levels;
  final StockQuote? quote;
  final ValueChanged<Decimal> onPickPrice;

  @override
  Widget build(BuildContext context) {
    final palette = context.stockColors;
    if (levels.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Center(child: Text('Đang tải Sổ lệnh 10 bước...')),
      );
    }

    final maxCum = levels.last.cumulativeBuyVolume >
            levels.last.cumulativeSellVolume
        ? levels.last.cumulativeBuyVolume
        : levels.last.cumulativeSellVolume;

    return RepaintBoundary(
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: palette.cardSurface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: palette.subtleBorder),
        ),
        child: Column(
          children: [
            const Row(
              children: [
                Expanded(
                  child: Text(
                    'KL Mua / Giá Mua',
                    style: TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                ),
                Expanded(
                  child: Text(
                    'Giá Bán / KL Bán',
                    textAlign: TextAlign.right,
                    style: TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                ),
              ],
            ),
            const Divider(height: 12),
            ...levels.take(10).map((lv) {
              final buyRatio =
                  maxCum == 0 ? 0.0 : (lv.cumulativeBuyVolume / maxCum).clamp(0.0, 1.0);
              final sellRatio =
                  maxCum == 0 ? 0.0 : (lv.cumulativeSellVolume / maxCum).clamp(0.0, 1.0);
              final buyColor =
                  quote?.colorTypeFor(lv.buyPrice).resolve(palette) ?? palette.up;
              final sellColor =
                  quote?.colorTypeFor(lv.sellPrice).resolve(palette) ?? palette.down;

              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  children: [
                    // Nửa bên Mua + Depth bar
                    Expanded(
                      child: InkWell(
                        onTap: () => onPickPrice(lv.buyPrice),
                        child: Stack(
                          alignment: Alignment.centerRight,
                          children: [
                            FractionallySizedBox(
                              widthFactor: buyRatio,
                              child: Container(
                                height: 24,
                                color: palette.up.withValues(alpha: 0.14),
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 6),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    '${lv.buyQty}',
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                  Text(
                                    '${lv.buyPrice}',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: buyColor,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    // Nửa bên Bán + Depth bar
                    Expanded(
                      child: InkWell(
                        onTap: () => onPickPrice(lv.sellPrice),
                        child: Stack(
                          alignment: Alignment.centerLeft,
                          children: [
                            FractionallySizedBox(
                              widthFactor: sellRatio,
                              child: Container(
                                height: 24,
                                color: palette.down.withValues(alpha: 0.14),
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 6),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    '${lv.sellPrice}',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: sellColor,
                                    ),
                                  ),
                                  Text(
                                    '${lv.sellQty}',
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }),
          ],
        ),
      ),
    );
  }
}

class _OtpSheetResult {
  const _OtpSheetResult({
    required this.otpCode,
    required this.isSaveVerify,
  });

  final String otpCode;
  final bool isSaveVerify;
}

/// Bottom sheet riêng dạng [StatefulWidget] để [TextEditingController] chỉ bị
/// dispose khi route đã đóng xong animation và widget thực sự unmount.
class _OtpBottomSheet extends StatefulWidget {
  const _OtpBottomSheet();

  @override
  State<_OtpBottomSheet> createState() => _OtpBottomSheetState();
}

class _OtpBottomSheetState extends State<_OtpBottomSheet> {
  final _pinController = TextEditingController();
  bool _isSaveVerify = false;

  @override
  void dispose() {
    _pinController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        16,
        20,
        16,
        MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Xác thực SmartOTP / PIN (Bước 2)',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          const Text(
            'Nhập mã PIN mẫu: ${MockOrderRepository.demoPin}',
            style: TextStyle(color: Colors.grey, fontSize: 13),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _pinController,
            keyboardType: TextInputType.number,
            maxLength: 6,
            obscureText: true,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: 'Mã PIN / SmartOTP (6 số)',
              border: OutlineInputBorder(),
            ),
          ),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: _isSaveVerify,
            onChanged: (v) => setState(() => _isSaveVerify = v ?? false),
            title: const Text('Lưu xác thực cho phiên giao dịch (isSaveVerify)'),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Quay lại'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  onPressed: () => Navigator.of(context).pop(
                    _OtpSheetResult(
                      otpCode: _pinController.text,
                      isSaveVerify: _isSaveVerify,
                    ),
                  ),
                  child: const Text('Xác nhận lệnh'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
