import 'package:flutter/material.dart';

/// Bảng màu chuẩn chứng khoán Việt Nam (Trần / Sàn / Tham chiếu / Tăng / Giảm).
///
/// Dùng [ThemeExtension] thay vì hardcode màu rời rạc để hỗ trợ chuyển đổi
/// Light / Dark mode mượt mà toàn ứng dụng.
@immutable
class StockColorExtension extends ThemeExtension<StockColorExtension> {
  const StockColorExtension({
    required this.ceiling,
    required this.floor,
    required this.reference,
    required this.up,
    required this.down,
    required this.cardSurface,
    required this.subtleBorder,
  });

  /// Giá trần (Tím).
  final Color ceiling;

  /// Giá sàn (Xanh lơ).
  final Color floor;

  /// Giá tham chiếu (Vàng).
  final Color reference;

  /// Giá tăng (Xanh lá).
  final Color up;

  /// Giá giảm (Đỏ).
  final Color down;

  /// Nền card / bảng phụ.
  final Color cardSurface;

  /// Viền mảnh phân cách dòng bảng giá.
  final Color subtleBorder;

  /// Bộ màu chế độ Tối (mặc định của trader).
  static const dark = StockColorExtension(
    ceiling: Color(0xFFC850FF),
    floor: Color(0xFF00D4FF),
    reference: Color(0xFFFFC107),
    up: Color(0xFF00E676),
    down: Color(0xFFFF5252),
    cardSurface: Color(0xFF161B26),
    subtleBorder: Color(0xFF262D3D),
  );

  /// Bộ màu chế độ Sáng.
  static const light = StockColorExtension(
    ceiling: Color(0xFF9C27B0),
    floor: Color(0xFF0097A7),
    reference: Color(0xFFC98A00),
    up: Color(0xFF00A854),
    down: Color(0xFFD93025),
    cardSurface: Color(0xFFFFFFFF),
    subtleBorder: Color(0xFFE5E9F0),
  );

  @override
  StockColorExtension copyWith({
    Color? ceiling,
    Color? floor,
    Color? reference,
    Color? up,
    Color? down,
    Color? cardSurface,
    Color? subtleBorder,
  }) {
    return StockColorExtension(
      ceiling: ceiling ?? this.ceiling,
      floor: floor ?? this.floor,
      reference: reference ?? this.reference,
      up: up ?? this.up,
      down: down ?? this.down,
      cardSurface: cardSurface ?? this.cardSurface,
      subtleBorder: subtleBorder ?? this.subtleBorder,
    );
  }

  @override
  StockColorExtension lerp(
    covariant ThemeExtension<StockColorExtension>? other,
    double t,
  ) {
    if (other is! StockColorExtension) return this;
    return StockColorExtension(
      ceiling: Color.lerp(ceiling, other.ceiling, t)!,
      floor: Color.lerp(floor, other.floor, t)!,
      reference: Color.lerp(reference, other.reference, t)!,
      up: Color.lerp(up, other.up, t)!,
      down: Color.lerp(down, other.down, t)!,
      cardSurface: Color.lerp(cardSurface, other.cardSurface, t)!,
      subtleBorder: Color.lerp(subtleBorder, other.subtleBorder, t)!,
    );
  }
}

/// Extension đọc nhanh bảng màu chứng khoán từ [BuildContext].
extension StockColorContextX on BuildContext {
  StockColorExtension get stockColors =>
      Theme.of(this).extension<StockColorExtension>() ??
      StockColorExtension.dark;
}
