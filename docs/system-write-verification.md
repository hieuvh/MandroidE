# Ghi /system — MandroidE 0.6.0

Ngày kiểm tra: **09/12/2026**.

**Cập nhật 0.6.1:** Android 12 Google Play hiện tại đã được bật ghi bằng helper Magisk trước zygote và qua kiểm thử Frida spawn, attach, hook Java, kể cả ba lần attach lại cùng PID. Xem [báo cáo kết hợp và bằng chứng](frida-after-system-write.md). Các kết quả 0.6.0 bên dưới được giữ làm lịch sử kiểm thử.

## Phạm vi hỗ trợ

Tùy chọn **Cho phép ghi /system** được mở cho cả Google Play + Magisk và AOSP trên **API 31, 32, 33, 34, 35** (Android 12, 12L, 13, 14, 15). Cần quyền UID 0: Magisk su trên Google Play, adbd root trên AOSP. Phần cấu hình và quy tắc root của cả mười cặp phiên bản/loại ảnh đều có kiểm thử.

Kiểm tra trên máy thật của emulator đã thực hiện ở hai môi trường:

| Môi trường | Root | Mount / ghi / đọc / xóa probe | Giữ qua reboot | Tắt tùy chọn |
| --- | --- | --- | --- | --- |
| Android 12 Google Play ARM64, API 31 | Magisk 26.4, su UID 0; adbd UID 2000 | Qua | Đọc lại `verified-31` | Marker không xuất hiện trong hệ thống gốc |
| Android 15 AOSP ARM64, API 35 | adbd UID 0 | Qua | Đọc lại `verified-35` | Marker không xuất hiện trong hệ thống gốc |

Android 15 sử dụng AVD thử riêng trong workspace, dùng lại SDK đã có, không thêm lại các hồ sơ máy đã bị xóa của người dùng. API 32/33/34 và Google Play API 35 chưa được chạy kiểm thử mount thực tế trong lượt này; không suy rộng kiểm thử cấu hình thành bằng chứng chạy trên các ảnh đó.

Các log và [kết quả kiểm tra](system-write-evidence/results.json) được lưu trong [system-write-evidence](system-write-evidence/). Mỗi lượt kiểm tra giữ qua reboot đều kích hoạt hai lần để bảo đảm không chồng overlay hoặc format lại ảnh backing có sẵn. Việc đọc từ ADB thường sau khi su tạo probe xác nhận mount không chỉ nằm trong namespace riêng của su.

Trên AVD Android 15 riêng, đã sửa tệp `/system/etc/hosts` có sẵn bằng cách thêm comment, xác nhận comment, khôi phục đúng nội dung ban đầu bằng `cmp`, rồi tạo/đọc/xóa một tệp trong `/system/etc`. [Log thao tác tệp](system-write-evidence/api35-file-operations.log) ghi hai bước thành công và SELinux Enforcing. Không dùng tệp hosts của máy Google Play có tài khoản người dùng cho phép thử ghi đè này.

Trên Android 12 Google Play, một APK fixture mới khởi động cũng nhìn thấy tệp trong lớp ghi: đã đọc qua `/proc/<pid>/root/system/<probe>` trong mount namespace của chính ứng dụng và qua ADB thường. [Log namespace ứng dụng](system-write-evidence/api31-app-namespace.log) xác nhận cả hai cùng SELinux Enforcing. Các marker và thư mục prototype của lượt thử đã được dọn; backing của tính năng được giữ riêng cùng userdata.

## Cơ chế

`/system` được hợp nhất bằng OverlayFS với ảnh ext4 512 MB riêng tại `/data/adb/mandroide-system-rw/overlay-v1.img`. Tệp ảnh nằm trong userdata riêng của AVD và cấp quyền 0600; thư mục quản lý là 0700. Chỉ lần đầu mới format một tệp staging mới rồi đổi tên; không format lại backing có sẵn. Journal ext4 và thao tác sync trước khi dừng giúp giữ dữ liệu khi khởi động lại.

Google Play dùng `magisk su -M -c` để mount trong global namespace. AOSP dùng adbd UID 0. Không sử dụng `adb remount` hoặc `-writable-system`, không tắt verity/AVB hay SELinux. Trong các lượt thành công, `getenforce` trả **Enforcing**.

Ảnh backing được gán `vold_data_file`, loại dữ liệu mà [policy kernel AOSP cho phép đọc và ghi](https://android.googlesource.com/platform/system/sepolicy/+/refs/tags/android-13.0.0_r83/public/kernel.te). Đây là nhãn của đúng ảnh riêng, không phải sửa policy toàn cục. Lỗi I/O trên Android 15 đã được xác định từ AVC `kernel -> adb_data_file:file read` và khắc phục bằng nhãn này.

Chọn ext4 loop thay vì tmpfs hoặc thư mục `/data` trực tiếp vì thử nghiệm Android 12 cho thấy tmpfs thiếu security xattr và thư mục mã hóa không làm overlay upper được. Yêu cầu upper có xattr và `d_type` được nêu trong [tài liệu OverlayFS của kernel](https://docs.kernel.org/filesystems/overlayfs.html).

## An toàn vòng đời và kiểm thử hồi quy

Bộ **53 test / 9 suite** qua, gồm:

- Cấu hình Google Play chỉ nhận ghi hệ thống khi bật Magisk hoặc root tự động; vẫn từ chối `adb root` trực tiếp trên production.
- Không sao chép ảnh SDK bằng `-writable-system` ở cả API 31–35.
- Kích hoạt lặp không format lại hoặc ghi đè backing đã có.
- Từ chối symlink, thư mục không có owner đúng và overlay thuộc công cụ khác.
- Lỗi format không công bố ảnh chưa hoàn tất; lỗi mount chỉ gỡ mount được tạo bởi lượt đó và cho phép thử lại.
- Cleanup chỉ xóa probe có đúng token; không xóa tệp khác ở đường dẫn trùng.
- Chỉ báo writable sau khi xác minh từ ADB ngoài namespace riêng của root; reset trạng thái khi dừng máy.
- AOSP đã có UID 0 không restart adbd dư thừa, tránh lỗi transport đóng khi vừa boot.

Các test shell chạy trên thư mục tạm với mount/mkfs được mô phỏng; không mount hoặc format filesystem macOS. Log emulator là bằng chứng mount và ghi thực tế, tách biệt với các test này.

## Giới hạn sử dụng

- Chỉ tài khoản root được sửa tệp do root sở hữu; bật writable không đổi ADB production thành UID 0.
- Lớp ghi tối đa 512 MB, còn trừ metadata/journal và dung lượng trống của userdata. Copy-up có thể sao chép toàn bộ tệp được sửa.
- Bật lại tùy chọn sẽ áp dụng lại thay đổi đã lưu. Tắt rồi reboot chỉ ẩn lớp ghi; xóa AVD sẽ xóa cả lớp ghi.
- Các mount riêng `/vendor`, `/product`, `/apex` và dữ liệu từ chối bởi policy riêng không tự trở thành writable.
- Kernel/ảnh tùy biến thiếu OverlayFS, loop device, mke2fs hoặc chcon sẽ trả lỗi. Các ứng dụng/dịch vụ có thể cần khởi động lại để đọc nội dung đã thay.

Có thể chạy lại bằng developer probe sau khi build: `MandroidEProbe system <runtime-root> <device-uuid>` để bật, kiểm tra lại và lưu marker kiểm thử; `system-stock` để xác nhận marker không lộ khi không kích hoạt lớp ghi. `system-hold <runtime-root> <device-uuid> <stop-file>` giữ máy chạy để kiểm tra thêm bằng ADB; tạo stop-file sẽ dừng máy.
