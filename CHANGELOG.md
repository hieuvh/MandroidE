# Changelog

## Unreleased

- Thêm giấy phép MIT cho MandroidE, hướng dẫn đóng góp, bảo mật, cộng đồng và phát hành.
- Bổ sung CI macOS, kiểm tra phạm vi xuất bản và GitHub issue/PR templates.
- Thay generator app icon bằng monogram M tự vẽ để không xuất SF Symbol thành logo/app icon.
- Rút gọn README, tách hướng dẫn sử dụng/lịch sử kiểm chứng và làm sạch đường dẫn cá nhân trong evidence công khai.
- Loại dự án cục bộ `google-one-scanner-macos/`, runtime, AVD, APK và khóa ký khỏi phạm vi Git/source archive; dữ liệu trên máy được giữ nguyên.

## 0.10.4 — 2026-12-11

- Bọc deoptimization ART API 32 ARM64 của Frida 17.31.1 bằng SuspendAll/ResumeAll, giữ chuyển trạng thái thread của bridge 7.1.0 và khôi phục API trong `finally`.
- Kiểm tra interface/layout/version, ngăn gọi lồng và giữ lựa chọn Frida 16.7.19.
- Mẫu Java khớp phiên bản đang chọn trong UI.
- Ma trận Google Play API 32 qua 20 cold boot, 100 spawn, 40 attach lại và 420 callback, không native crash; xem [bằng chứng và giới hạn](docs/frida-api32-deoptimization.md).

## 0.10.3 — 2026-12-11

- Thêm thao tác tắt Zygisk và cold restart có giữ userdata cho Google Play API 32.
- Kiểm chứng cấu hình Frida 16.7.19 và cache pin đã xác minh, tránh truy vấn GitHub lại khi không cần thiết.
- [Báo cáo cold spawn](docs/frida-api32-cold-spawn.md).

## 0.10.2 — 2026-12-11

- Xác minh offset ART 336 / `0x150` trên AOSP và Google Play API 32 ARM64.
- Thêm shim kiểm tra layout và mẫu Java trên main thread. [Báo cáo](docs/frida-api32-compatibility.md).

## 0.10.1 — 2026-12-10

- Xử lý chuột gửi tọa độ tuyệt đối với delta bằng 0 trong điều khiển FPS.
- Kiểm thử điều khiển phối hợp trên Valu trong máy thử riêng. [Phạm vi](docs/fps-game-testing.md).

## Các mốc phát triển trước

0.10 thêm camera FPS; 0.9 thêm cấu hình phần cứng và đa điểm; 0.8 thêm backup/restore/clone; 0.7 thêm cửa sổ tách; 0.6 thêm lớp ghi `/system`; các bản trước bổ sung Frida và trình phát Android nhúng. Xem [lịch sử kiểm chứng](docs/validation-history.md) và [chỉ mục tài liệu](docs/README.md). Các số lượng test lịch sử không đại diện số test của bản hiện tại.
