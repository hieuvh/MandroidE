# Khóa con trỏ và điều khiển camera FPS — 0.10.1

## Sử dụng

1. Dùng màn hình nhúng hoặc cửa sổ tách MandroidE. Bật ánh xạ game bằng biểu tượng tay cầm hoặc F8 / Fn-F8.
2. Chọn **Sắp xếp**, kéo **CAM** vào vùng trống dùng xoay camera, **BẮN** vào nút bắn và **NGẮM** vào nút ngắm của game; chọn **Xong**.
3. Nhấn nút tâm ngắm hoặc **F9 / Fn-F9** để khóa con trỏ. Chuột di chuyển tương đối để xoay camera; chuột trái/phải giữ các nút bắn/ngắm độc lập với WASD và Space/E/Q/R/F.
4. **Escape hoặc F9** nhả toàn bộ điểm chạm, hiện con trỏ và trả chuột về macOS. Escape khi đang khóa không gửi Back vào game; nhấn Escape lần tiếp theo khi đã mở khóa vẫn có chức năng Back thông thường.

Nút ngắm có thể giữ hoặc bật/tắt tùy game. Ví dụ Valu trên Android dùng bật/tắt: nhấn phải một lần để ngắm và lần nữa để thoát ngắm. Nhả điểm chạm không tự tắt trạng thái ngắm mà game đã bật.

**Công cụ và cấu hình → Chuột FPS** có độ nhạy 0,1–5×, đảo chiều dọc, vị trí camera, phạm vi 5–40% cạnh ngắn, vị trí bắn/ngắm và tùy chọn tắt chuột phải. Độ nhạy chuẩn hóa theo cạnh ngắn Android: 1× tương ứng một pixel trên mỗi đơn vị delta chuột khi cạnh ngắn là 720 pixel. macOS vẫn có thể áp dụng gia tốc chuột cho NSEvent; đây không phải đầu vào raw từ thiết bị.

Chế độ khóa không tự bật khi boot, kết nối lại hoặc mở lại ứng dụng. Trackpad đa điểm, thao tác chạm tuyệt đối, Option-kéo và cuộn bị tạm ngưng trong lúc khóa. Mở menu/công cụ, chuyển ứng dụng, mất focus, thu nhỏ/đổi kích thước/đổi màn hình hoặc dừng luồng đều trả chuột về macOS và nhả các ngón đang giữ. Cửa sổ Android Emulator gốc không dùng chế độ này.

## Cơ chế

Core Graphics tách chuyển động chuột khỏi vị trí con trỏ; con trỏ được đặt giữa vùng Android và ẩn bằng một cặp hide/show cân bằng. NSView nhận delta từ mouseMoved và cả các sự kiện kéo khi giữ chuột. Không dùng event tap, không bắt phím toàn hệ thống hay xin quyền Input Monitoring.

Từ 0.10.1, sự kiện có delta bằng 0 nhưng vị trí thay đổi dùng hiệu tọa độ AppKit làm dự phòng. Delta gốc vẫn được ưu tiên và không cộng thêm hiệu tọa độ. Mốc tọa độ được xóa khi nhả đầu vào và đặt lại ở tâm khi khóa chuột, tránh dùng vị trí từ phiên trước.

Camera là một ngón có ID riêng, khác WASD, bắn, ngắm và các phím hành động. Chuyển động nhỏ tích lũy phần lẻ để tránh mất độ nhạy. Khi đến mép vùng camera, bộ điều khiển gửi UP rồi DOWN ở tâm, sau đó tiếp tục di chuyển theo cùng hướng; không gửi MOVE kéo từ mép ngược về tâm. Delta không hợp lệ bị bỏ qua và delta cực lớn được giới hạn để không tạo hàng đợi gói vô hạn. Tổng số ngón vẫn giới hạn 10.

Cấu hình FPS lưu riêng trong profile và theo bản sao lưu/nhân bản format 3. Hồ sơ và gói format 2 từ bản 0.9 giữ bố cục cũ, nhận giá trị FPS mặc định. Ứng dụng 0.10 vẫn đọc gói format 1/2/3; ứng dụng 0.9 từ chối format 3.

## Kiểm tra

`FPSInputTests` kiểm tra delta tương đối, phần lẻ, độ nhạy theo độ phân giải, đảo Y, đặt lại camera không đổi hướng, WASD/bắn/ngắm độc lập, nhả nút, giới hạn ngón/gói, NaN/infinity và migration hồ sơ 0.9. `DeviceArchiveTests` kiểm tra FPS qua backup/restore/clone và tương thích gói cũ.

Bản 0.10.0 đã qua **113 test trong 15 suite**, gồm QCOW thực và kiểm tra phím lặp không giành lại điểm chạm sau Escape/mất focus. Hồi quy cũng phát hiện khóa dữ liệu có thể còn bị tiến trình con vừa spawn giữ đến trước exec; chủ sở hữu nay nhả flock rõ ràng trước close. [Nhật ký kiểm thử 0.10.0](fps-evidence/full-tests.log).

Bản 0.10.1 đã qua **116 test trong 15 suite**, gồm ba kiểm thử mới cho sự kiện tọa độ tuyệt đối, ưu tiên delta gốc và đặt lại mốc tọa độ. Đã thử trên game Valu thực tế: WASD, camera ngang/dọc và kéo dài, bắn, bật/tắt ngắm, phối hợp di chuyển với bắn/ngắm và Escape mở khóa. Xem [báo cáo game](fps-game-testing.md) và [nhật ký 0.10.1](fps-game-evidence/full-tests.log).

Kiểm tra Android dùng APK ghi MotionEvent trên AVD AOSP API 35 ARM64 riêng, ở 720 × 1280 và 1280 × 720. Không dùng tài khoản hoặc userdata máy hiện có. Chưa xác minh hiệu năng, độ trễ hoặc tương thích game thương mại.

Android đã nhận đúng 4 ngón camera + WASD + bắn + ngắm đồng thời, tọa độ khớp trong sai số 2 px; đặt lại camera giữ nguyên ba ngón còn lại. Nhả toàn bộ và dừng luồng đều kết thúc ở active = 0. Xem [kết quả](fps-evidence/result.json), [nhật ký](fps-evidence/probe.log), [sự kiện dọc](fps-evidence/portrait-touch.json) và [sự kiện ngang](fps-evidence/landscape-touch.json).

Ở lần kiểm tra 0.10.0, F9 chuyển nút thành **Mở khóa chuột FPS** và hiện trạng thái khóa; Escape mở khóa mà APK vẫn ở Activity đo sự kiện. Chuột trái truyền được DOWN/UP vào APK. Công cụ tự động hóa UI timeout trước khi kiểm tra lại F9 và mất focus; sample tiến trình cho thấy main thread vẫn xử lý vòng lặp sự kiện bình thường. Kéo chuột tổng hợp chưa xác minh được delta tương đối ở bản này; chưa thử chuột vật lý. [Quan sát UI 0.10.0](fps-evidence/ui-result.json) và [MotionEvent từ UI](fps-evidence/ui-touch.json).

Tham khảo: [Apple: liên kết chuột và con trỏ](https://developer.apple.com/documentation/coregraphics/cgassociatemouseandmousecursorposition(_:)), [Apple: di chuyển con trỏ không phát sinh sự kiện](https://developer.apple.com/documentation/coregraphics/cgwarpmousecursorposition(_:)), [Apple Game Porting Toolkit: mouse và cursor](https://github.com/apple/game-porting-toolkit/blob/main/game-porting-skills/skills/setting-up-macos-window/references/mouse-and-cursor.md).
