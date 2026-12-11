# Sao lưu, khôi phục và nhân bản — 0.8.0

## Sử dụng

Tắt máy rồi dùng thẻ **Sao lưu và nhân bản**, menu chuột phải hoặc menu Android. Thanh bên có **Khôi phục bản sao lưu…** kể cả khi không còn máy nào. Gói `.mandroidebackup` được Finder coi là package; mở gói sẽ hiện màn hình xem trước khôi phục.

Sao lưu gồm profile, các đĩa userdata/encryption key/SD card, thư mục `data`, `modem_simulator` và ramdisk Magisk nếu đã cài. Lớp OverlayFS `/system` nằm trong userdata. Không sao lưu SDK, cache, snapshot, lock, nhật ký hoặc tiến trình Frida. Bản sao lưu không mã hóa; vẫn chứa tài khoản và dữ liệu Android. Package xuất mới có quyền truy cập riêng cho chủ sở hữu trên filesystem hỗ trợ quyền POSIX.

Nhân bản và khôi phục thành máy mới tạo UUID mới và cấu hình AVD mới. Các định danh và tài khoản bên trong Android được sao chép; không hứa tạo danh tính Android mới. Khôi phục đè chỉ cho máy có cùng API và loại ảnh, yêu cầu xác nhận riêng trong UI, giữ UUID máy đích và thay cấu hình/dữ liệu/Magisk của máy đó. Các máy khác và bản sao lưu không bị thay đổi.

## Tính độc lập và tương thích

Các đĩa `.qcow2` của Android Emulator thường tham chiếu ảnh raw nền trong AVD gốc. Sao chép riêng overlay sẽ không tạo được bản sao lưu độc lập. Export kiểm tra chuỗi backing file nằm trong đúng AVD, từ chối symlink, chuỗi lặp, external data file và QCOW encryption, rồi gọi `qemu-img convert -f qcow2 -O raw -S 4096`. Output raw không còn backing file. Khi boot, Emulator có thể tạo overlay mới trên raw được khôi phục.

Tệp raw thưa được sao chép theo khối, bỏ qua khối toàn số 0 và truncate đúng kích thước cuối; không tạo hard link với máy gốc. SD card và khóa mã hóa dùng cùng quy trình. Cấu hình và descriptor AVD được sinh lại cho vị trí cuối; không giữ đường dẫn AVD cũ hoặc staging. Receipt Magisk được kiểm tra với ramdisk và stock runtime, sau đó gắn đúng UUID máy đích.

Khôi phục yêu cầu cùng ABI và cùng revision/archive checksum của system image đã cài. Runtime không nằm trong package và bản này không tự cài runtime lịch sử. Các giới hạn hiện tại: tối đa 10.000 tệp host, 128 GiB mỗi tệp, tổng 512 GiB; ramdisk Magisk tối đa 64 MiB.

Từ bản 0.9, gói xuất dùng format **2**, chứa kích thước màn hình, DPI, dung lượng dữ liệu và ánh xạ phím game trong profile. Khôi phục/nhân bản giữ các giá trị này. Ứng dụng 0.9 đọc format 1 và 2; gói format 1 thiếu các trường mới dùng cấu hình cũ 1080 × 1920, DPI 420, 6 GB và tắt ánh xạ game. Ứng dụng 0.8 từ chối format 2 để tránh làm mất cấu hình mới.

Từ bản 0.10, gói xuất dùng format **3** để giữ cấu hình camera FPS, bắn/ngắm, độ nhạy và đảo trục. Ứng dụng 0.10 đọc format 1/2/3; format 2 thiếu FPS dùng giá trị mặc định và giữ nguyên phím/vùng chạm trước đó. Trạng thái đang khóa con trỏ chỉ thuộc phiên macOS, không sao lưu hay tự kích hoạt khi khôi phục. Ứng dụng 0.9 từ chối format 3.

## Toàn vẹn, hủy và crash

Manifest ghi format version, thời điểm, profile, ABI, metadata system image, receipt Magisk và danh sách kích thước/SHA-256 từng tệp. Preview chỉ đọc manifest giới hạn 4 MiB và kiểm tra cấu trúc. Restore kiểm tra hash trong khi sao chép vào staging, từ chối đường dẫn ngoài allowlist, traversal, symlink, tệp đặc biệt, đường dẫn lặp hoặc QCOW được giả làm raw. Chỉ sau khi xác minh đầy đủ mới đổi AVD, descriptor, Magisk và devices.json bằng `FileTransaction` có phục hồi sau crash.

Actor quản lý một thao tác tại một thời điểm; UI khóa khởi động/đổi cấu hình và có nút Hủy. Trạng thái phiên phải đã tắt. Trước khi sao lưu/nhân bản hoặc khôi phục đè, service còn dò ADB và xác minh tên AVD để từ chối emulator sống sót sau khi app crash. Không dừng emulator khác hoặc gọi `adb kill-server`. Hủy trước commit dọn staging và giữ máy cũ. Sau khi commit, kết quả mới đã có hiệu lực.

Gói xuất được ghi vào thư mục ẩn cùng volume, rồi publish bằng rename không cho ghi đè. Gói cũ không bị thay; người dùng chọn tên khác. Crash trước publish có thể để lại `.UUID.mandroidebackup.partial`, có thể xóa thủ công. Restore/clone dùng `.staging` riêng; journal bảo vệ dữ liệu cũ trong giai đoạn commit.

## Kiểm tra

`DeviceArchiveTests` bao phủ round trip, encryption key/SD card/dữ liệu host, Magisk receipt đổi UUID, clone độc lập sau khi xóa máy gốc, restore đè giữ máy khác, checksum lỗi, traversal, symlink, version/runtime sai, hủy giữa thao tác và emulator còn sống ngoài phiên app. Kiểm tra QCOW thực có thể bật bằng `MANDROIDE_TEST_QEMU_IMG` trỏ tới qemu-img trong runtime đã cài.

Chạy toàn bộ Swift test bằng `bash scripts/test.sh`; các kiểm tra localhost cần được phép mở socket. Để chạy kiểm tra boot thực trên Apple Silicon khi đã cài Android 15 AOSP:

```bash
python3 scripts/test-device-archives.py --probe .build/out/Products/Debug/MandroidEProbe
```

Script tạo root riêng, chỉ đọc SDK dùng chung, khởi động máy AOSP mới, ghi marker ngẫu nhiên vào userdata, sao lưu và nhân bản. Sau khi xóa máy nguồn, clone vẫn boot và đọc đúng marker. Script còn boot máy khôi phục mới, đổi dữ liệu của clone rồi khôi phục đè và boot lại để xác nhận marker ban đầu. Dữ liệu thử được dọn khi thành công, giữ log và JSON kết quả. Không dùng tài khoản hoặc dữ liệu máy có sẵn của người dùng.

Ngày 09/12/2026, kiểm tra boot thực đã qua trên API 35 AOSP ARM64 với Hypervisor.Framework và root UID 0. Unit test có fixture Google Play/Magisk; kiểm tra boot này không chứng minh mọi API/ABI hoặc Google Play/Magisk đều đã được boot lại sau restore.

Bằng chứng: [kết quả JSON](device-archive-evidence/result.json), [nhật ký các máy thử riêng](device-archive-evidence/probe.log).

Tham khảo: [QEMU qemu-img convert](https://www.qemu.org/docs/master/tools/qemu-img.html#convert), [Android Emulator files](https://developer.android.com/studio/run/emulator-commandline#understand-default).
