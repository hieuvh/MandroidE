# Tài liệu MandroidE

Chạy lệnh từ thư mục gốc repo. Các báo cáo hồi quy ghi rõ môi trường, phiên bản và phạm vi từng lượt; kết quả lịch sử không tự áp dụng cho bản mới.

## Sử dụng và phát triển

- [Hướng dẫn sử dụng](user-guide.md): tạo máy, hiển thị, input, root, Frida và dữ liệu.
- [Kiến trúc và luồng trạng thái](architecture.md).
- [Design system và component catalog](design-system.md).
- [Đóng góp](../CONTRIBUTING.md), [bảo mật](../SECURITY.md), [giấy phép bên thứ ba](../THIRD_PARTY.md).
- [Changelog](../CHANGELOG.md), [phát hành](../RELEASING.md), [chuẩn bị open source](open-source-readiness.md).

## Tính năng

- [Backup, restore và clone](device-archives.md).
- [Crash recovery và tải tiếp](crash-recovery-downloads.md).
- [Cấu hình phần cứng và đa điểm](gaming-and-hardware.md).
- [Camera FPS và khóa chuột](fps-mouse-look.md).
- [Kiểm thử FPS với game](fps-game-testing.md).
- [Ghi hệ thống](system-write-verification.md).
- [Frida khi bật ghi hệ thống](frida-after-system-write.md).

## Kiểm thử và bằng chứng

- [Hồi quy thiết kế](design-refactor-validation.md) và [đánh giá cấu trúc](design-structure-review.md).
- [Hồi quy ban đầu](regression-2026-12-10.md), [thực nghiệm API 32–34](regression-api32-34.md).
- [Offset ART API 32](frida-api32-compatibility.md), [Zygisk/cold spawn](frida-api32-cold-spawn.md), [deoptimization Frida 17 mới nhất](frida-api32-deoptimization.md).
- Journey: [Frida](../Tests/FridaSmoke/README.md), [kết quả display](../Tests/DisplaySmoke/RESULTS.md), [game/hardware](gaming-and-hardware.md).
- [Lịch sử kiểm chứng trước khi public](validation-history.md).

Không gửi AVD, backup, tài khoản hoặc cache `.research` vào repo. Bằng chứng công khai chỉ dùng fixture/máy thử và đường dẫn đã làm sạch; bản gốc riêng tư được giữ ngoài phạm vi Git.
