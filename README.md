# Lumié Photo Studio

Ứng dụng chỉnh ảnh Flutter lấy cảm hứng từ trải nghiệm camera làm đẹp hiện đại. Sản phẩm độc lập, không dùng thương hiệu hay tài nguyên Xingtu.
## Chức năng

- Chọn ảnh từ thư viện hoặc chụp ảnh mới.
- Bộ màu Original, Rose, Cream, Mauve và Glow.
- Chỉnh độ sáng, tông ấm, tương phản và độ bão hòa.
- MediaPipe Face Landmarker nhận diện tối đa 5 khuôn mặt; dùng landmarks để làm mịn vùng da, làm sáng mắt và tô màu môi.
- Cọ màu và nhãn dán chữ.
- Xuất JPEG chất lượng cao vào thư mục tài liệu của ứng dụng.
- Phân tích và xử lý ảnh trên thiết bị. Model Face Landmarker và runtime WASM đã được đóng gói sẵn, không gửi ảnh lên dịch vụ AI.

MediaPipe cung cấp landmarks khuôn mặt; các hiệu ứng làm đẹp là xử lý ảnh cục bộ dựa trên vùng landmarks, không phải mô hình sinh ảnh.

## Chạy ứng dụng

Môi trường hiện được cài trên Linux Mint: Flutter 3.50.1, Dart 3.14, JDK 17 và Android SDK 36. Mở terminal mới để nhận PATH, vào thư mục dự án rồi chạy:

    flutter pub get
    flutter run -d chrome

Để build APK debug:

    flutter build apk --debug

### Tự hot reload khi lưu code

Trong VS Code hoặc Antigravity có cài tiện ích Dart và Flutter, chọn điện thoại trong danh sách thiết bị rồi nhấn `F5`. Workspace tự lưu sau 800 ms và chạy Hot Reload khi lưu thay đổi trong phiên Debug.

Khi dùng terminal, mở phiên Debug một lần bằng lệnh sau rồi giữ terminal mở:

    python3 tool/flutter_run_watch.py -d <device-id>

Dùng `flutter devices` để xem ID thiết bị, hoặc thay `<device-id>` bằng `chrome` để chạy bản web. Trên Linux, có thể theo dõi một phiên `flutter run` đang chạy trong dự án mà giữ nguyên app:

    python3 tool/flutter_run_watch.py --watch-pid <flutter-run-pid>

Để tự nối lại sau mỗi lần chạy `flutter run` trên Linux, chạy lệnh sau tại thư mục dự án một lần mỗi phiên đăng nhập. Chế độ này theo dõi một phiên terminal tại một thời điểm và bỏ qua phiên Debug của IDE.

    systemd-run --user --collect --unit=lumie-flutter-watch /usr/bin/python3 "$PWD/tool/flutter_run_watch.py" --follow

Xem nhật ký bằng `journalctl --user -u lumie-flutter-watch -f`. Dừng bằng `systemctl --user stop lumie-flutter-watch`.

Nhấn `Ctrl+C` để dừng trình theo dõi đã nối vào phiên có sẵn. Thay đổi Dart thông thường áp dụng bằng Hot Reload. Thay đổi cần chạy lại `main()` hoặc `initState()` dùng Hot Restart. Thay đổi mã Android gốc hoặc cấu hình Gradle cần chạy lại app.

APK được tạo tại `build/app/outputs/flutter-apk/app-debug.apk`. Để Flutter nhận điện thoại Android qua USB, bật USB debugging và xác nhận quyền gỡ lỗi trên điện thoại. Linux desktop chưa được cấu hình vì các gói hệ thống GTK/CMake/Clang yêu cầu quyền sudo.

SDK được cài ngoài mã nguồn tại /home/tue/Apps/flutter-sdk, JDK tại /home/tue/Apps/jdk17 và Android SDK tại /home/tue/Android/Sdk.

Android yêu cầu API 28 trở lên (Android 9+) vì MediaPipe Vision native yêu cầu minSdk 28.

Package chính: image_picker (chọn/chụp ảnh), image (xử lý ảnh), file_saver (xuất ảnh), google_fonts (kiểu chữ), mediapipe_vision (Face Landmarker).

### Chạy Lumié trên iPhone

Dự án Xcode nằm trong `ios/Runner.xcworkspace`. Dùng máy Mac có Xcode, Flutter và CocoaPods. Bản này hỗ trợ iOS 15.1 trở lên. Chạy các lệnh sau từ thư mục dự án trên Mac để lấy thư viện, kiểm tra bản build chưa ký và mở workspace.

    flutter pub get
    flutter build ios --release --no-codesign
    open ios/Runner.xcworkspace

Lần build iOS đầu tiên cần mạng để tải ONNX Runtime (khoảng 116 MB) vào `ios/onnxruntime`. `ios/Podfile` tự gọi `tool/setup_onnxruntime_ios.sh` để tải và kiểm tra hash, vì máy chủ CocoaPods của ONNX Runtime đang lỗi.

Trong Xcode, chọn target Runner → Signing & Capabilities, chọn Team của bạn và bật Automatically manage signing. Bundle ID hiện là `com.digova.lumie`. Nếu tài khoản không đăng ký được mã này, đổi sang mã riêng. Kết nối iPhone, chọn thiết bị trong Xcode và bấm Run. Khi đã cấu hình ký và phân phối, dùng `flutter build ipa --release` để tạo bản xuất.

Kiểm tra chụp ảnh, chọn ảnh, chỉnh hình dáng và xuất ảnh. Ảnh lưu trong Tệp → Trên iPhone → Lumié. Khi thử xóa vật thể lần đầu, thiết bị cần mạng để tải mô hình LaMa khoảng 62 MB. Mô hình lưu trong bộ nhớ đệm, ảnh được xử lý trên thiết bị. Nếu iOS dọn bộ nhớ đệm, ứng dụng sẽ tải lại mô hình.
