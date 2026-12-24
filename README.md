# Mini Trade Lab — Khuôn mẫu thực hành Flutter Chứng khoán

Khuôn mẫu chuẩn **Feature-First Clean Architecture + `flutter_bloc` + `get_it` + `rxdart` + `decimal` + `go_router` + Dart 3 `sealed class`** để luyện tay đúng bài toán thực tế của app chứng khoán.

## 1. Cách chạy nhanh

```bash
cd "/Users/maicongvien/Vibe Code/mini_trade_lab"
fvm flutter test
fvm flutter analyze
fvm flutter run            # hoặc fvm flutter run --profile để đo DevTools
```

- **Mã PIN/SmartOTP mẫu khi đặt lệnh:** `123456`
- **Thanh công cụ debug trên AppBar màn Bảng giá:**
  - `⚡` Đổi tốc độ Mock Socket `25 <-> 50 tick/giây` để stress-test FPS.
  - `📶` Giả lập rớt mạng 3 giây rồi tự reconnect + re-subscribe.
  - `🚪` Giả lập sự kiện `logout:` (đăng nhập trên thiết bị khác).
  - `🌗` Chuyển đổi Dark / Light Mode (`StockColorExtension`).

## 2. Kiến trúc khuôn mẫu

```text
lib/
├── app/
│   ├── app.dart                  # Root MaterialApp.router + Dark/Light theme
│   ├── app_bloc_observer.dart    # Audit log Event / Error toàn cục
│   └── router/app_router.dart    # go_router + BlocProvider nối từ get_it
├── core/
│   ├── di/injection.dart         # get_it (LazySingleton cho Core/Repo, Factory cho BLoC)
│   ├── network/                  # ApiEnvelope ({"s":"OK","ec","em","d"}) + sealed AppFailure
│   ├── socket/                   # MockSailsSocketClient + SocketTopicManager (ref-count + throttle)
│   └── theme/                    # StockColorExtension (5 màu chuẩn chứng khoán VN)
└── features/
    ├── market/                   # Bảng giá (Isolate.run parse JSON + RepaintBoundary từng dòng)
    └── order/                    # Sổ lệnh 10 bước + Validator Decimal + Đặt lệnh 2 bước droppable()
```

## 3. 5 Bài tập nâng cấp tự thực hành thêm

1. **Stress-test 1.000 mã với `Isolate.run`:** Đổi `MarketLoaded(count: 1000)` trong `app_router.dart`, mở Flutter DevTools Performance Timeline đo frame time khi parse snapshot và khi cuộn nhanh ở tốc độ 50 tick/giây.
2. **Mở rộng lệnh điều kiện (TPSL / OCO):** Thêm `OrderType` (`LO`, `ATO`, `ATC`, `MP`, `TPSL`) vào `OrderValidator` và viết thêm unit test trong `test/features/order/order_validator_test.dart`.
3. **Sửa / Hủy lệnh & Lọc Sổ lệnh:** Thêm nút Hủy lệnh ở danh sách lệnh trong ngày, gọi luồng 2 bước (`CancelOrderRequest`) và bắn sự kiện `OD` chuyển sang trạng thái `Đã hủy`.
4. **Idle Timeout & `QueuedInterceptor` (Dio):** Tạo `Dio` client mẫu với `QueuedInterceptor` xử lý 5 request cùng trả `401` chỉ gọi `refreshToken()` đúng 1 lần; thêm timer tự khóa màn hình sau 2 phút không chạm.
5. **Đo Memory Leak trên DevTools:** Bật tab Memory, vào/ra màn `/order/BID` 10 lần liên tiếp, kiểm tra `SocketTopicManager.refCountOf('o10:BID')` luôn quay về `0` và không tăng số lượng `StreamSubscription`.
