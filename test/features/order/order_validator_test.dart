import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mini_trade_lab/core/network/app_failure.dart';
import 'package:mini_trade_lab/features/order/domain/entities/order_entities.dart';
import 'package:mini_trade_lab/features/order/domain/validators/order_validator.dart';

void main() {
  final validator = OrderValidator();

  group('OrderValidator — bước giá (tick size) sàn HOSE / HNX', () {
    test('HOSE có đúng 3 khung bước giá: 10, 50, 100', () {
      expect(
        validator.tickSizeFor(exchange: 'HOSE', price: Decimal.fromInt(9950)),
        Decimal.fromInt(10),
      );
      expect(
        validator.tickSizeFor(exchange: 'HOSE', price: Decimal.fromInt(26450)),
        Decimal.fromInt(50),
      );
      expect(
        validator.tickSizeFor(exchange: 'HOSE', price: Decimal.fromInt(50000)),
        Decimal.fromInt(100),
      );
    });

    test('từ chối lệnh sai bước giá HOSE (26,420 không chia hết 50)', () {
      expect(
        () => validator.validate(
          command: PlaceOrderCommand(
            symbol: 'SSI',
            exchange: 'HOSE',
            side: OrderSide.buy,
            price: Decimal.fromInt(26420),
            quantity: 100,
          ),
          floorPrice: Decimal.fromInt(24600),
          ceilingPrice: Decimal.fromInt(28300),
          buyingPower: Decimal.fromInt(100000000),
        ),
        throwsA(isA<ValidationFailure>()),
      );
    });
  });

  group('OrderValidator — biên độ, lô chẵn & tính tiền bằng Decimal', () {
    test('từ chối khối lượng không phải bội số 100', () {
      expect(
        () => validator.validate(
          command: PlaceOrderCommand(
            symbol: 'BID',
            exchange: 'HOSE',
            side: OrderSide.buy,
            price: Decimal.fromInt(48500),
            quantity: 150,
          ),
          floorPrice: Decimal.fromInt(45150),
          ceilingPrice: Decimal.fromInt(51850),
          buyingPower: Decimal.fromInt(100000000),
        ),
        throwsA(isA<ValidationFailure>()),
      );
    });

    test('từ chối giá vượt trần', () {
      expect(
        () => validator.validate(
          command: PlaceOrderCommand(
            symbol: 'BID',
            exchange: 'HOSE',
            side: OrderSide.buy,
            price: Decimal.fromInt(51900),
            quantity: 100,
          ),
          floorPrice: Decimal.fromInt(45150),
          ceilingPrice: Decimal.fromInt(51850),
          buyingPower: Decimal.fromInt(100000000),
        ),
        throwsA(isA<ValidationFailure>()),
      );
    });

    test('tính chính xác giá trị lệnh và phí 0.15% không sai số dấu phẩy động', () {
      final summary = validator.validate(
        command: PlaceOrderCommand(
          symbol: 'BID',
          exchange: 'HOSE',
          side: OrderSide.buy,
          price: Decimal.fromInt(48500),
          quantity: 1000,
        ),
        floorPrice: Decimal.fromInt(45150),
        ceilingPrice: Decimal.fromInt(51850),
        buyingPower: Decimal.fromInt(100000000),
      );

      expect(summary.orderValue, Decimal.fromInt(48500000));
      expect(summary.estimatedFee, Decimal.fromInt(72750));
      expect(summary.totalRequired, Decimal.fromInt(48572750));
    });

    test('từ chối lệnh mua vượt sức mua khả dụng', () {
      expect(
        () => validator.validate(
          command: PlaceOrderCommand(
            symbol: 'BID',
            exchange: 'HOSE',
            side: OrderSide.buy,
            price: Decimal.fromInt(48500),
            quantity: 1000,
          ),
          floorPrice: Decimal.fromInt(45150),
          ceilingPrice: Decimal.fromInt(51850),
          buyingPower: Decimal.fromInt(48500000), // Thiếu tiền phí 72,750đ
        ),
        throwsA(isA<ValidationFailure>()),
      );
    });
  });
}
