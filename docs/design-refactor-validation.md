# Kiểm tra sau cải tiến giao diện và cấu trúc

Ngày: 10/12/2026. Phạm vi: refactor native SwiftUI theo báo cáo thiết kế; giữ hành vi runtime, dữ liệu và các công cụ Android.

Kiểm thử hồi quy sâu và các bản sửa tiếp theo được ghi riêng tại [báo cáo hồi quy 10/12](regression-2026-12-10.md). Các số lượng test và giới hạn dưới đây mô tả lượt kiểm tra ngay sau refactor.

## Thay đổi

- Workspace bốn khu vực: Tổng quan, Cấu hình, Điều khiển, Công cụ; menu và phím tắt `⌘1…⌘4`.
- Khi Android chạy, các khu vực phụ mở trong inspector. Player không bị thay bằng trang cấu hình khi đổi tab.
- Design tokens cho màu adaptive, spacing, typography; component trạng thái, notice, progress, shortcut và section surface; catalog có preview sáng/tối.
- Tạo máy bằng preset khớp RAM/CPU/màn hình/lưu trữ. Phần cứng tùy chỉnh và tọa độ game vẫn có đầy đủ trong disclosure.
- Tách trạng thái theo feature và nhóm actions cạnh feature; AppModel giữ composition, operation và các property chuyển tiếp.
- Chuyển Core sang thư mục theo trách nhiệm; thêm quy tắc cấu hình ghi `/system` có kiểm thử.
- Không thay đổi schema hồ sơ, migration, root/capture defaults của hồ sơ cũ hoặc pipeline render/input. New-device UI mặc định preset Full HD 4 GB RAM / 4 CPU / 16 GB; chỉ áp dụng cho máy tạo mới.

## Build và kiểm thử tự động

```bash
bash scripts/test.sh
MANDROIDE_BUILD_APP_PATH="$PWD/dist/MandroidE-design.app" bash scripts/build-app.sh
```

Bộ test gồm **119 Core test và 8 feature/design-system test**, đều qua. Các test có tham số chạy thêm các case preset và appearance. Test cần socket localhost được chạy ngoài sandbox; lượt sandbox ban đầu không mở được cổng emulator giả.

Bản release build thành công, ký ad-hoc và qua `codesign --verify --strict`. Sandbox đã chặn bước tạo dSYM ở lượt đầu; build release ngoài sandbox hoàn tất bình thường. Đây là app build local, chưa phải Developer ID/notarized release.

Contrast của cặp `onAccent` trên `accent`, được resolve bằng AppKit ở appearance thực:

| Appearance | Contrast |
|---|---|
| Aqua | 6,94:1 |
| Dark Aqua | 9,70:1 |

Hai cặp màu vượt mục tiêu 4,5:1 cho text thường. Kết quả này chỉ áp dụng cho cặp màu primary action, không phải chứng nhận contrast của mọi màn hình.

## Kiểm tra native trực tiếp

Dùng app kiểm tra với bundle identifier và data root tạm riêng. Máy Android thử là AVD mới, dùng runtime đã cài sẵn; không sao chép userdata hoặc tài khoản Google của người dùng.

| Luồng | Kết quả quan sát |
|---|---|
| Thiếu runtime | Có hướng dẫn thiết lập, nút Khởi động chưa khả dụng |
| Tạo máy | Form hiển thị preset Full HD đúng thông số; tên rỗng có validation và nút tạo mờ |
| Lưu cấu hình | Tạo hồ sơ không boot, đổi rộng/cao và lưu thành 1920 × 1080; kiểm tra dữ liệu JSON đã lưu |
| Điều hướng | `⌘1…⌘4` chuyển đúng khu vực |
| Android 15 Google Play | Boot được và hiển thị video 1280 × 720 |
| Cấu hình khi chạy | Mở inspector cạnh player; RAM/CPU/hiển thị bị khóa và có giải thích |
| Chuyển inspector | Chuyển Cấu hình → Điều khiển → Công cụ; phiên Android tiếp tục chạy |
| Tách/gắn | `⌘⇧D` chuyển cùng video sang cửa sổ riêng và gắn lại thành công |
| Play Store | Nút trong Công cụ mở ứng dụng trên Android; video tiếp tục cập nhật sau gắn lại |
| Game/FPS | `⌘⇧G` bật lớp phím; F9 hiện trạng thái khóa chuột; Escape giải phóng và trả nhãn về Khóa chuột FPS |
| Dừng/thoát | Máy thử chuyển về Đã tắt; đóng app kiểm tra; không còn emulator hoặc ADB forward của serial thử |

Kiểm tra inventory phương thức cho thấy mọi action trước refactor trong AppModel còn đủ. Đối chiếu byte cho thấy toàn bộ tệp Swift Core cũ giữ nguyên nội dung sau khi chuyển thư mục. Quy tắc mới nằm trong tệp riêng.

## Giới hạn đã biết

- Quan sát native được thực hiện trong appearance tối của máy. Cặp màu primary được test ở cả sáng/tối; chưa chạy một lượt UI hoàn chỉnh ở Light Mode, Increase Contrast hoặc Reduce Transparency.
- Chưa hoàn tất audit VoiceOver hoặc xác minh mọi layout ở kích thước tối thiểu 920 × 650. Kích thước tối thiểu hiện có vẫn được giữ.
- Lượt smoke mới không cài lại Magisk/Frida, bật ghi `/system` hoặc chạy backup/restore end-to-end trên Android thật; các luồng này được giữ nguyên và có kiểm thử Core hiện có.
- Chưa đo FPS, độ trễ, âm thanh hoặc chạy game thương mại trong bản giao diện mới.
- Localization en/vi toàn ứng dụng và bộ hồ sơ cộng đồng open source không thuộc thay đổi giao diện này. Xem [cấu trúc](architecture.md) và [design system](design-system.md) để tiếp tục đóng góp.
