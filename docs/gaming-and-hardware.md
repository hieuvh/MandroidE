# Điều khiển game và cấu hình phần cứng — 0.9.0

## Sử dụng

Chọn màn hình **Trong MandroidE**, khởi động máy rồi bật biểu tượng tay cầm. **F8 / Fn-F8** hoặc **⌘⇧G** bật/tắt ánh xạ. Nhấp vùng Android để nhận bàn phím; tắt chế độ game khi muốn gõ văn bản. Cửa sổ tách dùng cùng bộ điều khiển.

WASD giữ một ngón trên cần điều khiển ảo. Hướng chéo được chuẩn hóa theo đường tròn; hai phím đối nhau đưa ngón về tâm. Space, E, Q mặc định là ba nút chạm độc lập; R, F có thể bật trong cấu hình. Nhấn/giữ/nhả phím tương ứng DOWN/MOVE/UP, không tạo thêm ngón khi macOS lặp phím. Vị trí dùng tỷ lệ màn hình nên theo đúng vùng video sau khi đổi kích thước hoặc xoay.

Chọn **Sắp xếp**, kéo WASD và các nút đến điều khiển trong game rồi chọn **Xong**. Trong lúc sắp xếp, thao tác chuột không truyền vào Android. Cấu hình còn có X/Y theo phần trăm, bán kính 2–25% cạnh ngắn, bật/tắt từng nút và ẩn lớp hiển thị.

Chuột là một ngón độc lập với bàn phím. Giữ **Option khi bắt đầu kéo chuột** tạo thêm ngón đối xứng qua tâm màn hình. Bật **Trackpad đa điểm** trong Công cụ và cấu hình, bắt đầu bằng hai ngón và nhấc hết ngón để kết thúc. Vị trí trackpad được ánh xạ tuyệt đối vào màn hình Android; ngón còn lại tiếp tục giữ sau khi nhấc một ngón. Cử chỉ macOS có thể chiếm sự kiện. Trackpad vật lý chưa được kiểm thử.

Bộ điều khiển giới hạn 10 điểm chạm; mỗi ngón có ID riêng và không gửi MOVE/UP khi chưa có DOWN. Mất focus ứng dụng/cửa sổ, đổi cấu hình hoặc chuyển cửa sổ sẽ nhả toàn bộ ngón. Khi dừng luồng, UP được xếp sau các thao tác đã gửi; TCP đóng phía ghi và chờ máy nhận xử lý, tối đa 500 ms trước khi buộc đóng. Khi kết nối đã hỏng, không thể bảo đảm Android nhận được UP.

## Phần cứng

Mẫu Điện thoại HD, Full HD, Máy tính bảng và Chơi game ngang đặt đồng thời màn hình, DPI, RAM, CPU và lưu trữ. Có thể chỉnh từng giá trị và đổi rộng/cao. Tùy chỉnh RAM 1024–16384 MB, CPU 1–16, mỗi cạnh 320–3840 pixel chẵn, DPI 120–640, lưu trữ 6–128 GB; giao diện cung cấp mức lưu trữ 6/8/16/32/64/128 GB.

Phần cứng chỉ đổi khi máy đã tắt và không có thao tác đang chạy. Lưu trữ chỉ đổi trước lần boot đầu. Khi đã có userdata, thay mẫu vẫn giữ dung lượng cũ; AVD writer kiểm tra thêm cấu hình đĩa thực để từ chối thay đổi. Không resize hoặc format userdata hiện có. Ảnh đĩa thưa có thể chiếm ít dung lượng thực hơn mức tối đa; Android dành một phần cho metadata/filesystem.

Hồ sơ cũ thiếu các trường mới giữ 1080 × 1920, DPI 420, 6 GB và tắt ánh xạ game. Sao lưu format 2 giữ phần cứng và phím; restore/clone sinh AVD mới từ các giá trị đó. Ứng dụng vẫn đọc sao lưu format 1; ứng dụng 0.8 từ chối format 2.

## Kiểm tra

`GamingHardwareTests` kiểm tra hướng chéo/phím đối nhau/lặp phím, con trỏ chuột và phím độc lập, giới hạn 10 ngón, nhả khi xoay, gói scrcpy chứa ID riêng, áp suất UP, cấu hình cũ, validation, cấu hình AVD và chặn đổi dung lượng đã có dữ liệu. `DeviceArchiveTests` kiểm tra cấu hình mới qua backup/restore/clone, restore đè toàn bộ máy và đọc format 1.

Kiểm tra Android thực dùng máy AOSP API 35 ARM64 riêng trên Apple Silicon, ngày 09/12/2026. APK `app.mandroide.gamingprobe` ghi MotionEvent nhận được. Không dùng tài khoản, dữ liệu hoặc AVD hiện có của người dùng.

| Kiểm tra | Kết quả |
| --- | --- |
| Màn hình dọc 720 × 1280, DPI 320 | Đúng trong Android và luồng video |
| Cùng userdata, đổi sang 1280 × 720, DPI 240 | Boot được và nhận tọa độ đúng |
| Đĩa dữ liệu cấu hình 8 GB | Android báo filesystem tổng khoảng 7,7 GiB sau định dạng |
| WASD + Space + hai con trỏ riêng | Android nhận 4 điểm đồng thời, sai số tọa độ ≤ 2 px |
| Nhả bàn phím khi hai ngón chuột vẫn giữ | Còn đúng 2 điểm |
| Nhả ngón cuối | Có POINTER_DOWN, POINTER_UP và UP cuối, active = 0 |
| Dừng luồng khi đang giữ 3 điểm | Android nhận đủ UP, active = 0 |

Bằng chứng: [kết quả](gaming-evidence/result.json), [nhật ký](gaming-evidence/probe.log), [sự kiện dọc](gaming-evidence/portrait-touch.json), [sự kiện ngang](gaming-evidence/landscape-touch.json). Đây là kiểm tra đường truyền từ bộ xử lý phím/con trỏ đến MotionEvent trong Android. Chưa kiểm thử trackpad vật lý, game thương mại, FPS hoặc độ trễ; không bảo đảm tương thích mọi game.

Toàn bộ 103 Swift test trong 14 suite đã qua, bao gồm chuyển đổi QCOW thực bằng qemu-img trong runtime. Xem [nhật ký hồi quy](gaming-evidence/full-tests.log).

Trên giao diện release 0.9.0, đã kiểm tra mẫu Chơi game ngang điền đúng 1280 × 720, DPI 240, 4 CPU, 32 GB; nhập chiều rộng lẻ 721 hiện lỗi và khóa Tạo máy ảo. Đã hủy bản nháp, giữ máy hiện có. [Bằng chứng triển khai](gaming-evidence/deployment.json) ghi hash ứng dụng, tiến trình đã mở và bản cũ để phục hồi.

Chạy lại khi đã cài Android 15 AOSP và bộ công cụ Java/APK dùng cho smoke test:

```bash
bash scripts/build-gaming-smoke.sh
python3 scripts/test-gaming.py --probe .build/out/Products/Debug/MandroidEProbe --apk .research/gaming-smoke/apk/probe.apk
```

Script sao chép probe vào thư mục thử, dùng SDK chung ở chế độ đọc và tạo AVD/receipt riêng. Thành công sẽ dọn dữ liệu thử, giữ log và JSON; thất bại giữ dữ liệu để chẩn đoán.
