# Kết quả Frida Android 12 — 09/12/2026

Máy kiểm tra: Android 12 Google Play ARM64, API 31, build `SE1A.220203.002.A1/8151367`, AVD `mandroide_a9479dec24b34a88b397933e56ab791f`, Magisk 26.4. Emulator chạy trên Apple Silicon bằng Hypervisor.Framework. Server được khởi động bằng `FridaSession` của MandroidE, xác minh UID 0, nghe cổng loopback riêng và kết nối qua ADB forward.

APK kiểm tra: `app.mandroide.fridaprobe`, mã nguồn trong thư mục này. Không kiểm thử instrumentation trên ứng dụng khác.

## Spawn

**Đạt — Frida 16.7.19.** PID **5387** được tạo ở trạng thái suspended, attach agent ARM64, load script, resume rồi nhận ba lời gọi Java từ Activity. Chưa resume sẽ chưa báo hook thành công.

## Attach

**Đạt — Frida 16.7.19.** Sau spawn, test gỡ hook, unload script và detach; Activity tiếp tục chạy. Ba lần attach lại đều giữ **PID 5387**, nhận `original:control` trước hook, nhận ba callback với token mới và gỡ hook thành công.

Một lượt riêng dùng `--fresh-attach` mở Activity bình thường bằng Activity Manager trước khi attach, thay vì attach lại PID spawn. Cả attach native và Java hook đều qua. Xem [JSON attach độc lập](results/result-frida16-fresh.json).

## Hook Java

**Đạt với cách xử lý tương thích:** client/server **16.7.19**, frida-tools **13.7.1**, `Java.deoptimizeEverything()` trước khi đặt hook. Lượt cùng PID nhận **12 callback** (ba khi spawn, chín khi attach lại); mỗi callback chứng minh:

1. Hàm gốc trả `original:<token>:<counter>`.
2. Hook trả `hooked:<token>:<counter>`.
3. Log của chính Activity ghi giá trị thay thế đã nhận.
4. Sau khi gỡ hook, Activity lại ghi `original:<token>:<counter>`.

Agent gỡ `.implementation` trước khi unload. Deoptimization áp dụng trong tiến trình kiểm thử, có thể giảm hiệu năng. [JSON đầy đủ lượt cùng PID](results/result-frida16-final.json) lưu trạng thái, PID, token, callback và thời điểm UTC; thời gian UTC trong JSON tương ứng ngày 09/12 tại Việt Nam.

## Lỗi đã phát hiện và cách xử lý

| Cấu hình | Kết quả thực tế | Xử lý trong dự án |
| --- | --- | --- |
| Frida 16.7.19, không deoptimize | Hook lần đầu được; hook lại cùng PID gây SIGSEGV trong ART | Dùng deoptimization trước khi hook; giữ kiểm tra phục hồi hàm sau detach |
| Frida 16.7.19, có deoptimize | Spawn, attach độc lập và ba lần hook lại cùng PID qua | Thêm cấu hình chọn 16.7.19, mẫu Java trong app và script kiểm thử chạy lại |
| Frida 17.31.1, raw Python `create_script()` | `typeof Java` là `undefined` | Bundle import Java bridge rõ ràng; tuân theo [tài liệu Frida](https://frida.re/docs/bridges/) |
| Frida 17.31.1 + bridge 7.1.0 | Spawn/hook và attach vào PID mới qua; hook lại cùng PID gây SIGSEGV | Giữ bằng chứng [lượt attach độc lập](results/result-fresh-attach.json); chọn cặp 16.7.19 cho luồng hook lại |
| Frida 17.31.1 + bridge 7.0.13 | Hook lại vẫn crash | Không hạ bridge như một cách sửa đã được xác nhận |
| Frida 17.31.1 + bridge 7.1.0 + deoptimize | Spawn bị ART abort: `unexpected non-runtime method without instrumentation exit return or interpreter frame` | Không áp dụng mẫu deoptimization của Frida 16 cho cặp Frida 17 này |
| Frida CLI trong automation không có stdin tương tác | Một số công cụ báo `file descriptor cannot be a negative integer (-42)` | Build agent bằng Compiler API; test bằng Python API; CLI tương tác dùng terminal có TTY |

Crash của Frida 17 chưa được sửa trong mã nguồn upstream. Bản 0.5.1 cung cấp cấu hình tương thích đã kiểm chứng với APK thử nghiệm này; không tuyên bố mọi phiên bản Frida hoặc mọi APK đều hoạt động. Các bản bridge khác, Android 12L, ứng dụng có nhiều class loader và hook native chưa thuộc lượt kiểm tra này.

Bộ Swift hiện có: **41 test / 8 suite qua**. MandroidE 0.5.1 build Release và kiểm tra chữ ký ad-hoc thành công. Toolchain build APK, Python và npm phục vụ kiểm thử ở workspace, không đóng gói vào ứng dụng macOS.
