# Hồi quy thực tế API 32–34 — 10/12/2026

**Cập nhật 11/12/2026:** [lượt sửa offset ART API 32](frida-api32-compatibility.md) đã có cấu hình shim qua ma trận spawn/hook/attach lại trên AOSP và Google Play. Báo cáo dưới đây giữ nguyên kết quả lịch sử trước bản sửa.

Đã chạy sáu cấu hình AOSP/Google Play, sửa **4 lỗi** và cập nhật app local. Bốn cấu hình API 33–34 đạt đủ 17 mốc; hai cấu hình API 32 đạt 16/17, còn lỗi tương thích Frida Java. Capture đạt cả sáu ảnh; kiểm thử game đạt cả ba API; **142 test Swift đều qua**. [Tổng hợp JSON](regression-evidence/api32-34-2026-12-10/summary.json).

## Môi trường và dữ liệu

Kiểm thử trên Apple Silicon, macOS 27.2.1, RAM 24 GB. Sáu AVD mới có data root riêng trên cùng máy Mac; không phải sáu máy vật lý hay một máy Mac khác. SDK phục vụ lượt này được chép sang vùng thử, rồi cài mới sáu ảnh ARM64 chính thức của Google bằng RuntimeInstaller. Không dùng userdata hoặc tài khoản của thư viện hiện có. Các điều khoản được đối chiếu với license đã chấp nhận trước đó; không chấp nhận điều khoản mới.

Trước kiểm thử đã lưu SHA-256, kích thước và mtime của 542 tệp thư viện hiện có. Danh sách đường dẫn/hash riêng tư ở `.research/`; bản tổng hợp công khai không chứa danh tính thiết bị hoặc đường dẫn dữ liệu người dùng.

Emulator **37.3.10.0**, platform-tools **37.0.3**; [môi trường](regression-evidence/api32-34-2026-12-10/runtime-environment.json), [revision và checksum sáu ảnh](regression-evidence/api32-34-2026-12-10/runtime-metadata.json).

Đối chiếu cuối xác nhận **542/542 tệp**, SHA-256, kích thước và mtime không đổi; không thêm hoặc mất tệp. Xem [preservation.json](regression-evidence/api32-34-2026-12-10/preservation.json). Trong smoke test, công cụ UI có một lần tự mở lại candidate thiếu `--data-root`; tiến trình được dừng trước thao tác tiếp theo. Lần đối chiếu đầy đủ ở trên bao gồm thời điểm sau sự kiện này.

## Lỗi đã sửa

| Lỗi thực tế | Thay đổi | Bằng chứng |
|---|---|---|
| Cài AOSP API 32 thất bại dù archive đúng checksum: `ditto` không đọc được entry `system.img` ZIP64 dài 4.306.501.632 byte | Dùng `/usr/bin/unzip` sau bước liệt kê và kiểm tra đường dẫn; giữ kiểm tra checksum và cơ chế transaction hiện có | Cài thành công cả sáu ảnh thật; fixture streaming ZIP64 kiểm tra nội dung/quyền thực thi và fixture traversal phải bị từ chối trước khi tạo thư mục giải nén |
| Lần đầu gắn backing ext4 trên API 32 đôi lúc báo chưa có `/dev/block/loop…` | Chỉ thử lại lỗi thiếu loop node, tối đa 10 lần cách 0,2 giây; giữ ảnh backing; lỗi khác dừng ngay | Test có giới hạn chờ, giữ dữ liệu và không thử lại lỗi quyền; lớp ghi thật qua reboot và kích hoạt lặp |
| Android 13 báo capture policy sẵn sàng nhưng vùng `FLAG_SECURE` trong PNG vẫn đen | Hook caller tạo/cập nhật surface cho API 31–34 để xử lý đường gọi được ART inline; tạm mask đúng bit `FLAG_SECURE` và gọi lại policy gốc | Pixel API 33 trước sửa: 0/921.600; sau sửa: 754.471/921.600. Unit JavaScriptCore kiểm tra chuyển tham số, giữ device policy và phục hồi flags khi có exception trên cả bốn API |
| Tiêu đề, trạng thái và các tab bị xuống dòng khi mở inspector ở cửa sổ nhỏ | Tiêu đề chuyển thành hai hàng khi cần; bốn tab chuyển sang menu khu vực, giữ nguyên hành động và phím tắt | Kiểm chứng native với cột nội dung 275 pt và inspector; menu đủ bốn khu vực, chuyển trang và ⌘2 hoạt động, ⌘1 trả lại hàng tab đầy đủ; video tiếp tục chạy |

Journey hiện kiểm tra pixel ngay sau chụp, trước khi đánh dấu bước capture là đạt. Không chỉ dựa vào việc injector đã in thông báo ready. Bản sửa không thay schema profile, migration, SDK gốc hoặc userdata hiện có.

Đường `createSurfaceLocked` và `setSecureLocked` được đối chiếu với mã nguồn AOSP [Android 13](https://android.googlesource.com/platform/frameworks/base/+/android-13.0.0_r1/services/core/java/com/android/server/wm/WindowStateAnimator.java) và [Android 14](https://android.googlesource.com/platform/frameworks/base/+/android-14.0.0_r1/services/core/java/com/android/server/wm/WindowStateAnimator.java). Không deoptimize `system_server`.

## Ma trận kết quả

| Ảnh ARM64 | Journey | Capture | Bằng chứng |
|---|---|---|---|
| API 32 · AOSP · r2 | **16/17; Frida Java thất bại** | Qua: 712,656/921,600 pixel | [journey](regression-evidence/api32-34-2026-12-10/aosp32-journey.json), [pixel](regression-evidence/api32-34-2026-12-10/aosp32-capture.json), [PNG](regression-evidence/api32-34-2026-12-10/aosp32-secure-display.png) |
| API 32 · Google Play + Magisk 26.4 · r4 | **16/17; Frida Java thất bại** | Qua: 757,875/921,600 pixel | [journey](regression-evidence/api32-34-2026-12-10/play32-journey.json), [pixel](regression-evidence/api32-34-2026-12-10/play32-capture.json), [PNG](regression-evidence/api32-34-2026-12-10/play32-secure-display.png) |
| API 33 · AOSP · r2 | 17/17 qua | Qua: 754,471/921,600 pixel; retest sau sửa | [journey](regression-evidence/api32-34-2026-12-10/aosp33-journey.json), [pixel](regression-evidence/api32-34-2026-12-10/aosp33-capture.json), [PNG](regression-evidence/api32-34-2026-12-10/aosp33-secure-display.png) |
| API 33 · Google Play + Magisk 26.4 · r9 | 17/17 qua | Qua: 718,385/921,600 pixel | [journey](regression-evidence/api32-34-2026-12-10/play33-journey.json), [pixel](regression-evidence/api32-34-2026-12-10/play33-capture.json), [PNG](regression-evidence/api32-34-2026-12-10/play33-secure-display.png) |
| API 34 · AOSP · r4 | 17/17 qua | Qua: 665,495/921,600 pixel | [journey](regression-evidence/api32-34-2026-12-10/aosp34-journey.json), [pixel](regression-evidence/api32-34-2026-12-10/aosp34-capture.json), [PNG](regression-evidence/api32-34-2026-12-10/aosp34-secure-display.png) |
| API 34 · Google Play + Magisk 26.4 · r14 | 17/17 qua | Qua: 713,294/921,600 pixel | [journey](regression-evidence/api32-34-2026-12-10/play34-journey.json), [pixel](regression-evidence/api32-34-2026-12-10/play34-capture.json), [PNG](regression-evidence/api32-34-2026-12-10/play34-secure-display.png) |

## Phạm vi journey

Mỗi cấu hình kiểm tra boot và danh tính AVD; root/unroot AOSP hoặc ranh giới Google Play adbd UID 2000 / Magisk su UID 0; cài APK; video 720 × 1280; clipboard Unicode có dấu/emoji, copy và cut; capture `FLAG_SECURE`; ghi `/system`, nhìn thấy từ ADB thường, giữ qua reboot, kích hoạt lặp, tắt/hiện lại lớp ghi; Frida spawn, Java hook, detach, ba chu kỳ attach lại cùng PID và attach độc lập; dừng Frida; sao lưu, nhân bản, xóa nguồn thử, boot clone độc lập, khôi phục mới và khôi phục đè giữ UUID.

Đối với AOSP API 33, journey dữ liệu đã hoàn tất trước khi kiểm tra pixel ngoài phát hiện ảnh đen. Sau sửa, capture được kiểm tra lại trên clone thử bằng `regression-capture`; các bằng chứng được trình bày thành hai lượt riêng, không coi PNG cũ là ảnh đạt.


## Giới hạn Frida API 32

Trên cả AOSP và Google Play API 32 đã thử, Frida 17.31.1 / Java bridge 7.1.0 qua spawn, hook Java và phục hồi hàm gốc sau detach, nhưng crash ART khi attach lại cùng PID. Đây là **mốc thất bại**, không được tính đạt chỉ vì daemon có UID 0 hoặc client kết nối được.

Frida 16.7.19 gặp timeout spawn/SELinux trên AOSP. Trên Google Play, deoptimization không xác định được Instrumentation offsets; bỏ deoptimization vẫn không trả đúng giá trị hàm gốc của fixture. Một lượt AOSP với Frida 17.16.4 / bridge 7.0.13 thất bại khi intercept hàm ART. Thử disable-preload hoặc tắt USAP trong AVD riêng cũng không khắc phục; các thử nghiệm đó không được đưa vào cơ chế khởi chạy sản phẩm. SELinux của các lượt dữ liệu vẫn Enforcing.

Bản app hiển thị thông tin tương thích tại công cụ Frida của API 32. Trường chọn phiên bản và chức năng server vẫn có sẵn. Chưa có cấu hình Java hook qua đầy đủ hồi quy cho hai ảnh API 32 này; người dùng cần kiểm chứng cặp client/server, bridge và APK cụ thể. Các phiên bản ở đây không đại diện mọi phiên bản Frida hay mọi ảnh Android.

Xem [điều tra AOSP](regression-evidence/api32-34-2026-12-10/aosp32-frida-investigation.json), [điều tra Google Play](regression-evidence/api32-34-2026-12-10/play32-frida-investigation.json) và kết quả client trong từng hàng ma trận. Các bản Frida lấy từ release chính thức, gồm [17.16.4](https://github.com/frida/frida/releases/tag/17.16.4); môi trường Python/bridge thử được cài riêng, không thay client toàn cục.

## Game và bản app cuối

Game trên AOSP API 32, 33 và 34 đều qua hai hướng 720 × 1280/320 DPI và 1280 × 720/240 DPI, userdata 8 GB; bốn điểm chạm, WASD, camera FPS + bắn + ngắm, rebase và nhả toàn bộ contact khi dừng stream. Bằng chứng: [API 32](regression-evidence/api32-34-2026-12-10/gaming32.json), [API 33](regression-evidence/api32-34-2026-12-10/gaming33.json), [API 34](regression-evidence/api32-34-2026-12-10/gaming34.json); log cùng tên nằm cạnh JSON.

Bản release **0.10.1 (build 13)** tại `dist/MandroidE.app` đã cập nhật và qua `codesign --verify --strict`. Bản trước nằm tại `dist/MandroidE-before-api32-34-20261210.app`. App UI thử có bundle ID riêng; mã executable sau khi bỏ chữ ký trùng hoàn toàn với bản bàn giao. Xem [build.json](regression-evidence/api32-34-2026-12-10/build.json), [kiểm chứng native](regression-evidence/api32-34-2026-12-10/native-release-smoke.json). Bố cục vùng hẹp được kiểm tra bằng đổi độ rộng các cột trong cửa sổ 1080 pt, không ghi nhận thành một lượt resize cửa sổ 920 pt.

Bộ Swift cuối: 134 Core test, 8 feature/design-system test, gồm các tham số API 31–34 cho capture và lỗi loop node tạm thời/vĩnh viễn. Các fixture JavaScript được thực thi trong JavaScriptCore.

## Chạy lại

Dùng root thử riêng đã chuẩn bị runtime, profile có tên bắt đầu `Regression ` và marker `.regression-root` chứa `disposable`. Hoàn tất Magisk và cấp quyền Shell trong chính AVD Google Play thử. Không chỉ định root thư viện thật cho các lệnh này.

```bash
bash scripts/test.sh
python3 scripts/test-regression-journey.py \
  --probe .build/debug/MandroidEProbe \
  --root /absolute/path/to/disposable-data --id UUID-OF-TEST-PROFILE
swift scripts/check-regression-capture.swift /absolute/path/to/disposable-data/secure-display.png
python3 scripts/test-gaming.py \
  --probe .build/debug/MandroidEProbe --apk .research/gaming-smoke/apk/probe.apk \
  --api 32 --runtime-root /absolute/path/to/test-runtime --work-dir /absolute/path/to/new-test-output
```

Đổi `--api` thành 33 hoặc 34 cho lượt game tiếp theo. Wrapper mặc định thu tiếp các bước dữ liệu nếu client Frida lỗi: bước đó vẫn `passed=false`, báo cáo cuối vẫn thất bại và exit status vẫn khác 0. Dùng `--no-continue-frida-failure` để dừng sớm. Probe trực tiếp vẫn dừng sớm nếu không truyền `--continue-frida-failure`. Trước khi cài APK Frida, wrapper yêu cầu đúng AVD và đúng cặp phiên bản client/server.

Archive chạy tuần tự; mỗi backup có tên mới ngoài data root. Journey thành công xóa nguồn thử và để lại clone/restored, nên muốn chạy lại từ đầu phải dùng profile/root thử mới. Sau kiểm chứng chỉ dọn đĩa/backup trong các root disposable, giữ log, JSON và PNG.

## Dọn dữ liệu thử

Đã dừng tất cả AVD/app thử, xác minh danh sách thiết bị ADB và forward đều trống. Đĩa/backup của sáu journey và AVD kiểm tra UI đã được dọn trong đúng các root disposable; sáu system image tải mới cũng được dọn. Giữ metadata, receipts, cache công cụ, JSON, PNG và log; SDK cùng userdata gốc không thay đổi. Xem [cleanup.json](regression-evidence/api32-34-2026-12-10/cleanup.json).

## Giới hạn

Không đăng nhập Google hoặc dùng tài khoản/dữ liệu người dùng. Kiểm thử này không chứng minh mọi APK, game thương mại, Intel, trackpad vật lý, âm thanh nghe thực tế hoặc FPS/độ trễ. Các lượt UI trước đó về accessibility và Light Mode vẫn giữ giới hạn ghi trong báo cáo gốc. Bản app local ký ad-hoc, chưa Developer ID/notarized.
