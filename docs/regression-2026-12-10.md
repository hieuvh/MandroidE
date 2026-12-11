# Hồi quy sau refactor thiết kế — 10/12/2026

Lượt bổ sung API 32–34 cùng các bản sửa tiếp theo được ghi tại [báo cáo thực nghiệm API 32–34](regression-api32-34.md). Các số lượng test và giới hạn dưới đây giữ nguyên theo lượt thử ban đầu.

## Môi trường và bảo toàn dữ liệu

Kiểm thử trên Apple Silicon, macOS 27.2.1, 24 GB RAM. Các máy thử là **AVD mới có thư mục dữ liệu riêng trên Mac này**, không phải một máy Mac vật lý khác. Không sao chép userdata hay tài khoản từ máy người dùng. Chỉ dùng chung SDK và system image ở chế độ đọc; cache công cụ được chép vào thư mục thử.

Trước kiểm thử, ghi nhận kích thước và SHA-256 của 542 tệp trong thư viện MandroidE hiện có. Kết quả đối chiếu nằm trong [preservation.json](regression-evidence/2026-12-10/preservation.json); danh sách đường dẫn và hash riêng tư được giữ trong `.research/`, không đưa vào tài liệu công khai. Mọi thao tác Android dùng serial của phiên thử và kiểm tra tên AVD trước khi thay đổi trạng thái. Không dùng `adb kill-server`, `forward --remove-all` hay dừng emulator theo tên tiến trình.

## Lỗi phát hiện và sửa

| Lỗi | Bản sửa và cách kiểm chứng |
|---|---|
| Magisk đã cài nhưng nút mở báo không tìm thấy Activity | Resolve `MAIN/LAUNCHER` rồi mở đúng component bằng `am start -n`; chờ có giới hạn khi Package Manager vừa cài xong. Test launcher `isDefault=false`, giới hạn chờ, component không hợp lệ và lỗi khởi chạy; mở trực tiếp trên API 31/35. |
| Chuyển root/unroot nhanh gặp `unable to connect for root: closed` | Thử lại lỗi transport tạm thời trong thời hạn, kiểm tra UID trước mỗi lần yêu cầu; chỉ báo thành công sau khi nhận đúng UID. Test ADB ngắt kết nối và thực nghiệm UID `0 → 2000 → 0`. |
| Hai phiên khởi động đồng thời có thể chọn cùng cổng | Giữ khóa console/ADB theo cổng ngoài data root trong toàn bộ vòng đời phiên. Vẫn kiểm tra cổng đang dùng và danh tính AVD. Test tranh chấp, chọn cổng khác và tái sử dụng sau giải phóng. |
| Magisk mới chưa hoàn tất setup khiến ghi `/system` khởi động lại vô ích | Kiểm tra BusyBox của môi trường Magisk trước khi cài boot hook; báo rõ bước “Requires Additional Setup”. Bổ sung hướng dẫn trong Công cụ; test trạng thái thiếu setup dừng trước khi thay đổi boot. |
| Capture policy báo sẵn sàng nhưng ảnh Android 12 vẫn bị từ chối | Bổ sung hook tạo/cập nhật surface cho API 31/32, chỉ tạm bỏ bit `FLAG_SECURE` trong khi gọi policy gốc. Bốn test JavaScriptCore kiểm tra đường gọi inline, chuyển tiếp tham số, giữ device policy và phục hồi flags khi ném lỗi. PNG thật trên API 31/35 xác minh nội dung fixture. Tệp ảnh tạm cũng được dọn nếu lệnh chụp thất bại. |

Các bản sửa không thay schema profile, migration, userdata, SDK hoặc system image gốc.

## Ma trận thực nghiệm

Kết quả cuối cùng được tổng hợp trong [summary.json](regression-evidence/2026-12-10/summary.json). Runtime có sẵn gồm API 31 Google Play, API 35 Google Play và API 35 AOSP; không coi kiểm thử cấu hình API 32–34 là thực nghiệm đầy đủ trên các ảnh đó.

| Máy thử mới | Root / capture / clipboard / `/system` / Frida / archive | Bằng chứng |
|---|---|---|
| Android 12, API 31, Google Play + Magisk 26.4 | Qua đủ 17 mốc journey | [JSON](regression-evidence/2026-12-10/play31-journey.json), [pixel PNG](regression-evidence/2026-12-10/play31-capture.json) |
| Android 15, API 35, Google Play + Magisk 30.6 | Qua đủ 17 mốc journey | [JSON](regression-evidence/2026-12-10/play35-journey.json), [pixel PNG](regression-evidence/2026-12-10/play35-capture.json) |
| Android 15, API 35, AOSP | Qua đủ 17 mốc journey | [JSON](regression-evidence/2026-12-10/aosp35-journey.json), [pixel PNG](regression-evidence/2026-12-10/aosp35-capture.json) |

Mỗi journey kiểm tra:

1. Boot, danh tính AVD, root đúng UID và ranh giới `adbd` thường trên Google Play.
2. Cài APK fixture; nhận video 720 × 1280; dán Unicode có dấu và emoji, sao chép/cắt từ Android.
3. Capture policy với Activity `FLAG_SECURE`; kiểm tra pixel màu fixture trong PNG thật.
4. Ghi `/system` thấy được từ ADB thường, giữ qua reboot, kích hoạt lại không mất dữ liệu; tắt lớp ghi thì marker ẩn, bật lại thì marker còn.
5. Frida spawn, Java hook, detach, ba lần attach lại cùng PID và attach độc lập; xác nhận callback thực tế và phục hồi hàm gốc.
6. Dừng Frida; sao lưu, clone, xóa **nguồn thử**, boot clone độc lập; khôi phục mới và khôi phục đè giữ UUID, phục hồi đúng marker userdata và lớp ghi.

Frida API 31 dùng client/server 16.7.19 với deoptimization trên main thread; API 35 dùng 17.31.1. Java hook của bộ kiểm thử Frida chỉ chạy trên APK fixture không có dữ liệu người dùng. Capture policy dùng hook framework trong chính AVD thử riêng.

Hai probe khởi động đồng thời với data root khác nhau đã qua kiểm tra danh tính trên hai serial riêng, `emulator-5582` và `emulator-5584`; xem [parallel-boots.json](regression-evidence/2026-12-10/parallel-boots.json). Các số serial này chỉ là bằng chứng của lượt thử, không phải giá trị cố định để dùng lại.

Hook capture tham khảo đường tạo surface và `setSecureLocked` trong [mã nguồn AOSP WindowStateAnimator](https://android.googlesource.com/platform/frameworks/base/+/2fd87c6062b1/services/core/java/com/android/server/wm/WindowStateAnimator.java). Bản cuối không deoptimize `system_server`; lượt thử deoptimization không ổn định đã bị loại và không được tính là kết quả qua.

Kiểm thử game riêng dùng AOSP API 35: 720 × 1280/320 DPI và 1280 × 720/240 DPI, userdata 8 GB; bốn điểm chạm đồng thời đúng tọa độ, `POINTER_DOWN/UP`, WASD không nhả nhầm chuột, FPS camera + di chuyển + bắn + ngắm, rebase và nhả hết khi dừng stream. Xem [gaming.json](regression-evidence/2026-12-10/gaming.json).

## Giao diện native và build

Kiểm tra bản release trong thư viện trống riêng: tạo máy không boot, đổi/lưu preset chơi game 1280 × 720/240 DPI/32 GB, chuyển đủ bốn khu vực bằng `⌘1…⌘4`, thu cửa sổ xuống rộng 920 pt và vẫn thao tác/đọc được cấu hình. Magisk và kết nối lại màn hình sau reboot đã được thao tác trực tiếp trên cả Android 12 và 15. Các kiểm tra player/inspector, tách/gắn, Play Store và khóa chuột trước đó được ghi tại [báo cáo refactor](design-refactor-validation.md).

Build release ký ad-hoc, kiểm tra bằng `codesign --verify --strict`. Đây là build local; chưa phải bản Developer ID/notarized.

Bản app cuối được mở lại trong thư viện thử và giữ đúng preset đã lưu. `dist/MandroidE.app` đã cập nhật; bản trước kiểm thử được giữ tại `dist/MandroidE-before-regression-20261210.app`.

Bộ test cuối có **130 Core test và 8 feature/design-system test**, đều qua; riêng kiểm tra ADB reconnect chạy ba dạng lỗi transport. JavaScript của capture policy được thực thi bằng JavaScriptCore trong test, không chỉ kiểm tra chuỗi mã.

## Chạy lại

```bash
bash scripts/test.sh
bash scripts/build-display-smoke.sh
bash scripts/build-app.sh
```

Chuẩn bị APK/agent/client Frida theo [hướng dẫn fixture](../Tests/FridaSmoke/README.md), gồm hai virtualenv Frida 16/17 khi chạy cả API 31/35. Tạo AVD mới trong data root riêng bằng `--data-root`, đặt tên bắt đầu bằng `Regression `; hoàn tất Magisk và cấp quyền Shell trên Google Play. Chỉ trong data root thử mới đó, tạo `.regression-root` với nội dung `disposable`. Script từ chối thư viện không có dấu này và UUID không phải profile thử.

```bash
python3 scripts/test-regression-journey.py \
  --probe .build/release/MandroidEProbe \
  --root /absolute/path/to/disposable-data \
  --id UUID-OF-REGRESSION-PROFILE
swift scripts/check-regression-capture.swift /absolute/path/to/disposable-data/secure-display.png
```

Chạy lần lượt từng journey khi kiểm tra archive: dịch vụ archive chủ động chặn nếu có emulator khác đang boot/offline chưa xác minh được. Backup được tạo bên ngoài data root, không ghi đè backup cũ. Journey thành công xóa nguồn thử và để lại clone/restored; muốn chạy lại từ đầu thì tạo profile/root thử mới. Các JSON, PNG và log có trong data root thử. Wrapper không chấp nhận kết quả client cũ khi một lượt Frida mới thất bại.

Sau lượt kiểm thử này, đã dừng tất cả máy thử, xác minh không còn emulator hoặc ADB forward, rồi dọn ảnh đĩa/backup lớn của ba root được đánh dấu disposable. Giữ log, JSON, PNG và mã kiểm thử; SDK và thư viện dữ liệu gốc được giữ nguyên. Xem [cleanup.json](regression-evidence/2026-12-10/cleanup.json).

## Giới hạn

- Không đăng nhập Google hoặc tải ứng dụng bằng tài khoản người dùng.
- Chưa thực nghiệm đầy đủ API 32–34, Intel, game thương mại, trackpad vật lý, âm thanh hoặc đo FPS/độ trễ trong lượt này.
- UI được quan sát trong appearance tối; thử launch override không đổi được appearance thực. Chưa hoàn tất lượt UI Light Mode, VoiceOver, Increase Contrast hoặc Reduce Transparency. Unit test màu adaptive không thay thế audit accessibility.
- Chỉ chứng minh các luồng và phiên bản/fixture nêu trên, không bảo đảm mọi APK hoặc mọi cấu hình Android/Frida.
