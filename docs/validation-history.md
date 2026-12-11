# Lịch sử kiểm chứng

Các mục dưới đây được giữ từ nhật ký phát triển trước khi chuẩn hóa repo open source. Số lượng test và trạng thái deploy chỉ áp dụng cho từng lượt lịch sử. Bản hiện tại được tóm tắt trong [changelog](../CHANGELOG.md); kiểm chứng Frida 17 mới nhất nằm ở [báo cáo deoptimization](frida-api32-deoptimization.md).

## Phát triển và kiểm thử

Cần Swift 6 và macOS SDK từ Xcode hoặc bộ Command Line Tools tương thích để **build ứng dụng**. Người dùng bản `.app` không cần môi trường phát triển Android.

```bash
bash scripts/test.sh
bash scripts/build-app.sh
```

Lượt [hồi quy sau cải tiến thiết kế ngày 10/12/2026](regression-2026-12-10.md) dùng các AVD mới có data root riêng và có JSON bằng chứng cho root, clipboard, capture policy, `/system`, Frida, game và archive. Báo cáo phân biệt rõ các ảnh Android thực nghiệm và phạm vi chưa kiểm tra.

Lượt [hồi quy thực tế API 32–34](regression-api32-34.md) bổ sung sáu ảnh AOSP/Google Play: sửa giải nén ZIP64, chờ loop node, capture Android 13–14 và bố cục inspector hẹp. 142 test Swift, capture cả sáu ảnh và game trên ba API đều qua; **Frida Java trên hai ảnh API 32 còn thất bại**, được ghi rõ trong ma trận. SHA-256, kích thước và mtime của 542 tệp thư viện gốc giữ nguyên.

Lượt [sửa Frida API 32 ngày 11/12/2026](frida-api32-compatibility.md) bổ sung shim có kiểm tra layout ART và mẫu Java cho Frida 17.31.1. Ma trận bốn chế độ có 168 callback Java đã xác minh, khôi phục hàm gốc sau detach và 148 test Swift đều qua. Kết quả cũ được giữ nguyên để đối chiếu.

Bản **0.10.3** bổ sung [sửa cold spawn Google Play API 32](frida-api32-cold-spawn.md): chọn Zygisk tắt, khởi động nguội và client/server 16.7.19 với mẫu Java API 32. Ma trận cuối 18 cold boot, 90 spawn, 36 attach lại và 378 callback Java qua, không native crash; UI qua thêm 15 callback. 155 test Swift qua và 542/542 tệp dữ liệu gốc không đổi. Cache Frida pin được xác minh trước khi dùng, tránh phải truy vấn GitHub ở mỗi lần chạy server.

Bản sửa **0.10.4** bổ sung [đồng bộ deoptimization Frida 17 trên Google Play API 32](frida-api32-deoptimization.md). Ma trận native qua 20 cold boot, 100 spawn, 40 attach lại và 420 callback, không native crash; 157 test Swift + 3 test Python qua, 542 tệp thư viện gốc không đổi. App local đã cập nhật lên 0.10.4, giữ bản 0.10.3 làm backup. Người dùng xác nhận đã chủ động xóa AVD thử sau ma trận; máy không được tạo lại. UI chọn phiên bản/sao chép đã được kiểm tra trên root canary; luồng server/VM qua UI chưa được chạy lại.

Test dùng snapshot metadata chính thức đã rút gọn, kiểm tra chọn stable/đúng kiến trúc, giấy phép bổ sung của Google Play ARM64, URL tải, checksum, cấu hình AVD, chuyển hồ sơ AOSP cũ, bảo toàn ảnh/dữ liệu khi cài thêm, rollback khi commit lỗi, escaping đường dẫn shell, timeout/hủy tiến trình và chuyển root/unroot với ADB/emulator giả lập có kiểm soát. Test Google Play xác minh đủ ba gói Google, từ chối root và từ chối báo sẵn sàng khi thiếu Play Services. Test vòng đời dùng cổng localhost; môi trường sandbox chặn socket cần cho phép chạy test bên ngoài sandbox.

Kiểm thử giả lập không thay thế kiểm thử end-to-end với Android thật. Với Google Play: cài runtime qua UI, khởi động, kiểm tra ba gói Google được xác minh, mở Play Store và tự đăng nhập để tải ứng dụng. Với AOSP: bật root và xác nhận `UID 0`, tắt root và xác nhận `UID 2000`. Với cả hai: cài APK phù hợp ABI, chụp màn hình, tắt máy rồi mở lại để kiểm tra dữ liệu vẫn còn.

Đã kiểm tra thực tế ngày 08/12/2026 trên Apple Silicon: cài Google Play ARM64 API 35 revision 9 qua UI, khởi động bằng Hypervisor.Framework, xác minh UID 2000 và đủ ba gói Google, mở được màn hình đăng nhập Play Store và xuất ảnh màn hình. Ảnh AOSP và hồ sơ root trước đó vẫn còn sau khi cài thêm Google Play. Chưa đăng nhập Google hoặc tải ứng dụng bằng tài khoản người dùng. Cả 19 kiểm thử tự động đều qua.

Ngày 09/12/2026, đã vá Magisk 30.6 và khởi động **chính máy Google Play hiện có** bằng ramdisk riêng. Kiểm tra thực tế: ADB shell thường trả UID `2000`, `/debug_ramdisk/magisk su -c 'id -u'` trả `0`, Magisk trả version code `30600`; Play Store, Play Services, Google Services Framework và Magisk manager đều có trong máy. SHA-256 của ramdisk Google Play gốc khớp receipt trước khi vá. Bộ kiểm thử bản 0.3 có **26 test**, đều qua, gồm hợp nhất CPIO, ảnh boot lỗi, tách ramdisk theo máy, từ chối su và chặn cache APK không hợp lệ.

Đã thoát ứng dụng, mở bản release cuối, boot lại cùng máy và xác minh `su · UID 0` thành công lần nữa mà không cần cấp lại quyền. Nút Play Store tiếp tục mở được cửa hàng trên máy đã có Magisk.

Bản 0.4 đã kiểm tra ngày 09/12/2026 trên cùng máy Google Play có Magisk: hình H.264 hiển thị trực tiếp trong MandroidE ở 1080 × 1920; nhấp mở Play Store, kéo mở danh sách ứng dụng, nhập phím Mac và dán `Xin chào Android` vào tìm kiếm cài đặt. Lệnh xoay console gốc của emulator chuyển video sang 1920 × 1080; vị trí chạm và nhập văn bản tiếp tục chính xác, rồi trở lại chiều dọc. Đã thoát/mở lại bản release, xác minh Magisk UID 0 lần nữa, kiểm tra tiến trình thực tế dùng `qemu-system-aarch64-headless -no-window` và danh sách ADB forward trống sau khi thoát. **32 kiểm thử tự động đều qua**, gồm giao thức video, giới hạn gói, tọa độ khi có viền đen/xoay và UTF-8. Chưa đo FPS/độ trễ hoặc kiểm thử âm thanh, Intel và IME tiếng Việt nhập liên tục.

Bản 0.5, ngày 09/12/2026: tạo thêm máy **Android 12 Google Play API 31 ARM64 revision 9** từ giao diện, dùng lại Emulator/ADB và các điều khoản đã chấp nhận. Luồng tự động vá Magisk **26.4**, khởi động lại bằng ramdisk riêng, xác minh Magisk `26400` và `su -c 'id -u'` trả `0`. Máy API 31 hiển thị trong MandroidE và được người dùng đăng nhập Google; các máy API 35 cũ được giữ nguyên. Đã khoanh vùng treo boot trên Mac này ở Vulkan/microphone đầu vào của ảnh cũ; cấu hình tương thích vẫn giữ âm thanh đầu ra và boot stock trong 12–16 giây. Chưa kiểm thử phát âm thanh thực tế.

Frida 17.31.1 đã được kiểm tra trên máy API 35: server UID 0, client cùng phiên bản kết nối được, liệt kê 140 tiến trình và 22 ứng dụng; dừng Frida/tắt máy đã dọn ADB forward. Bộ **41 kiểm thử** bản 0.5 đều qua, gồm metadata API 31, migration hồ sơ cũ, giấy phép đúng nội dung, xóa đúng máy/giữ SDK và máy khác, xóa máy cuối, chặn symlink thư mục cha, xác minh Frida URL/ABI/checksum, XZ/gzip và nhận diện tái sử dụng PID. Kiểm thử xóa dùng dữ liệu tạm của bộ test, không xóa máy của người dùng.

Trên API 31, đã kiểm tra bản Frida daemon cuối với cổng Android riêng (khác 27042): PID có PPID 1 và UID 0, `frida-ps -H` thành công, Frida API đọc được **123 tiến trình / 20 ứng dụng**, có `system_server`. Server tiếp tục chạy sau nhiều chu kỳ theo dõi PID; nút **Dừng Frida** kết thúc đúng PID, xóa thư mục server tạm và chỉ gỡ forward của Frida, giữ màn hình nhúng hoạt động. Việc dùng cổng riêng tránh xung đột với server non-root do người dùng khởi động thủ công ở cổng 27042.

Bản 0.5.1 kiểm tra sâu hơn trên API 31 bằng APK `app.mandroide.fridaprobe`: Frida 16.7.19 với deoptimization đã qua spawn và ba chu kỳ attach/hook/detach cùng PID **5387**, tổng **12 callback Java** đã đổi kết quả thành `hooked:<token>`. Mỗi lần detach đều phục hồi `original:<token>`. Một lượt riêng xác nhận attach vào Activity mở bình thường, khác PID spawn. Xem bằng chứng trong `Tests/FridaSmoke/results/`; không suy rộng kết quả thành bảo đảm cho mọi APK hoặc mọi bản Frida.

## Tài liệu nền tảng

- [Android Emulator từ dòng lệnh](https://developer.android.com/studio/run/emulator-commandline)
- [Hypervisor.Framework và tăng tốc emulator](https://developer.android.com/studio/run/emulator-acceleration)
- [System image, Google Play và giới hạn root](https://developer.android.com/studio/run/managing-avds)
- [Metadata Emulator và Platform Tools](https://dl.google.com/android/repository/repository2-3.xml)
- [Metadata system image AOSP](https://dl.google.com/android/repository/sys-img/android/sys-img2-3.xml)
- [Metadata system image Google Play](https://dl.google.com/android/repository/sys-img/google_apis_playstore/sys-img2-3.xml)
- [Magisk 30.6 chính thức](https://github.com/topjohnwu/Magisk/releases/tag/v30.6)
- [Magisk 26.4 chính thức](https://github.com/topjohnwu/Magisk/releases/tag/v26.4)
- [Quy trình vá boot image của Magisk](https://topjohnwu.github.io/Magisk/install.html)
- [rootAVD: tham khảo xử lý ramdisk AVD và fake boot image](https://github.com/galihlasahido/rootAVD)
- [scrcpy 5.0.1 chính thức](https://github.com/Genymobile/scrcpy/releases/tag/v5.0.1)
- [Kiến trúc và giao thức scrcpy](https://github.com/Genymobile/scrcpy/blob/v5.0.1/doc/develop.md)
- [Frida cho Android](https://frida.re/docs/android/)
- [Bản phát hành Frida chính thức](https://github.com/frida/frida/releases)
- [Khắc phục lỗi renderer Android Emulator](https://developer.android.com/studio/run/emulator-troubleshooting)
