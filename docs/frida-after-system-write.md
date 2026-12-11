# Android 12 Google Play: ghi /system và Frida — MandroidE 0.6.1

Kiểm tra ngày **09/12/2026**, trên máy hiện tại **Android 12 Google Play · API 31**, ARM64, Magisk 26.4. Cấu hình `writableSystem: true` đã được lưu cho máy `A9479DEC-24B3-4A88-B397-933E56AB791F`. MandroidE **0.6.1** đang chạy máy và frida-server **16.7.19**; không dừng máy sau kiểm thử.

## Ghi /system

Đã tạo tệp thử bằng root trong `/system/etc`, đọc lại từ ADB thường, giữ và đọc tệp qua cả hai lượt Frida, rồi xóa và xác minh đã xóa. OverlayFS vẫn có cờ `rw` trước và sau kiểm thử. Magisk su có UID 0, ADB thường có UID 2000 và SELinux vẫn Enforcing. Boot ID do helper ghi khi gắn lớp ghi sớm trùng với boot ID hiện tại.

Lớp ghi dùng ảnh ext4 riêng trong userdata; không sửa system image SDK gốc. Tùy chọn tắt đã được kiểm tra riêng: sau reboot không còn mount `mandroide-system-rw` tại `/system`, dữ liệu backing được giữ để bật lại.

## Spawn

**Đạt cả hai lượt**, với PID 5780 và 6174. Frida spawn APK fixture ở trạng thái suspended, attach, nạp Java hook và resume thành công khi `/system` đang bật ghi.

## Attach

**Đạt ba lần attach lại cùng PID 5780**, bao gồm nạp hook và detach sau mỗi lần. Attach độc lập cũng đạt với PID 6332, được mở riêng và khác PID spawn 6174 của lượt đó.

## Hook Java

**Đạt 18 lời gọi Java thực tế**: 12 trong chu kỳ spawn + ba lần attach lại, và 6 trong chu kỳ spawn + attach độc lập. Mỗi phiên xác nhận ba lời gọi từ Activity nhận kết quả đã thay bằng hook. Sau detach, hàm gốc được phục hồi và ứng dụng tiếp tục chạy.

Agent gọi deoptimization và cài hook trên main thread:

```js
Java.perform(() => {
  Java.scheduleOnMainThread(() => {
    Java.deoptimizeEverything();
    // Đặt hook Java tại đây.
  });
});
```

Đã kiểm tra bằng APK riêng `app.mandroide.fridaprobe`, client/server Frida 16.7.19 và frida-tools 13.7.1. Kết quả này không bảo đảm tương thích với mọi APK hay các bản Frida khác.

## Các lỗi đã sửa

- Mount OverlayFS sau khi zygote đã chạy gây spawn timeout trong cấu hình Android 12 được thử. Bản 0.6.1 cài helper Magisk `post-fs-data` để gắn lớp ghi trước zygote. App đồng bộ cờ bật/tắt riêng trong userdata và tự reboot khi cần áp dụng helper hoặc thay đổi trạng thái.
- Deoptimization trên luồng JavaScript gây ART abort trong chu kỳ thử có lớp ghi. Chuyển deoptimization cùng việc cài hook vào `Java.scheduleOnMainThread()` đã qua toàn bộ kiểm thử trên. Mẫu Java trong ứng dụng và bộ smoke test đã được cập nhật.
- Smoke test dọn đúng APK fixture ngay cả khi spawn timeout chưa trả PID; có thêm chế độ `--attach-only` để chẩn đoán attach độc lập.

Release build và xác minh chữ ký thành công; **58 unit test trong 9 suite đạt**.

## Bằng chứng và chạy lại

- [Tổng hợp ghi /system + Frida](system-write-evidence/frida-with-system-summary.json)
- [Spawn + ba lần attach lại](system-write-evidence/frida-with-system-reattach.json)
- [Spawn + attach vào tiến trình mở riêng](system-write-evidence/frida-with-system-fresh-attach.json)

Lệnh đã dùng cho lượt attach lại:

```bash
bash scripts/test-frida-android12.sh emulator-5582 64123 \
  --out docs/system-write-evidence/frida-with-system-reattach.json
```

Lượt attach độc lập thêm `--fresh-attach --attach-cycles 1`. Script mặc định bật `--deoptimize --main-thread --attach-cycles 3`. Serial và cổng forward có thể thay đổi sau khi khởi động lại; lấy giá trị mới trong công cụ Frida của MandroidE.
