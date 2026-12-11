# Kiểm thử FPS với game Android — 0.10.1

Kiểm thử ngày 9–10/12/2026 bằng Valu 1.0.0, Android 15 AOSP ARM64, 1280 × 720, DPI 240, RAM 4 GB, 4 CPU, emulator 37.3.10. Dùng máy ảo thử riêng; không cài game hoặc thay đổi userdata máy Google Play của người dùng.

## Kết quả

| Thao tác | Kết quả quan sát |
| --- | --- |
| W/A/S/D | Tiến, sang trái, lùi, sang phải; vật thể đổi vị trí/kích thước đúng hướng. Nhả phím dừng di chuyển. |
| Camera ngang | Sau sửa, kéo chuột khi F9 đang khóa làm khung cảnh xoay. |
| Camera dọc | Kéo xuống làm nhân vật nhìn xuống; chân trời dịch lên. |
| Kéo camera dài | Khung cảnh tiếp tục xoay qua vùng đặt lại ngón camera. |
| Chuột trái | Giữ bắn làm đạn giảm; lượt sau sửa từ 25 xuống 17. |
| Chuột phải | Bật ngắm, súng vào giữa màn hình, nút ADS sáng; nhấn lần nữa tắt ngắm. |
| Phối hợp | Đã dùng WASD khi giữ bắn/ngắm với ngón camera còn hoạt động. Không làm mất các thao tác còn lại. |
| Escape | Trả nút về “Khóa chuột FPS”, bỏ lớp khóa, nhân vật vẫn trong trận; không gửi Back vào game. |

[Kết quả có cấu trúc](fps-game-evidence/result.json), [video camera dọc và bắn sau sửa](fps-game-evidence/valu-fps-after-fix.mp4), [ảnh camera ngang](fps-game-evidence/valu-camera-horizontal-passed.png), [ảnh nhìn xuống và đạn còn 17](fps-game-evidence/valu-vertical-passed.png), [video di chuyển và ngắm](fps-game-evidence/valu-aim.mp4).

## Lỗi và thay đổi

Sự kiện chuột do công cụ UI tạo có `NSEvent.deltaX/Y = 0`, trong khi `locationInWindow` thay đổi. Bản 0.10.0 chỉ đọc delta nên không xoay camera với nguồn đầu vào này. `FPSMouseMotion` nay dùng hiệu tọa độ khi cả hai delta bằng 0; tiếp tục ưu tiên delta gốc của chuột vật lý, không tính chuyển động hai lần. Xóa mốc khi nhả đầu vào và đặt lại ở tâm lúc khóa. [Log sự kiện thật](fps-game-evidence/native-mouse.log).

Mô tả “giữ phải để ngắm” được đổi thành ánh xạ sang nút ngắm, có giải thích hành vi giữ/bật tắt phụ thuộc game. Valu dùng bật/tắt ADS trên thiết bị cảm ứng; đó không phải lỗi kẹt điểm chạm.

Bộ kiểm thử có 116 test đạt trong 15 suite, gồm ba trường hợp mới cho đầu vào tuyệt đối, delta gốc và đặt lại mốc. [Nhật ký](fps-game-evidence/full-tests.log).

Đã thay `dist/MandroidE.app` bằng bản 0.10.1 (build 13), kiểm tra chữ ký và mở lại cửa sổ chính. Bản 0.10.0 được giữ để quay lui. [Biên nhận triển khai](fps-game-evidence/deployment.json).

## Tái hiện

APK lấy từ [bản phát hành của tác giả Valu](https://github.com/daksh-mor/valu/releases/tag/v1.0.0), không chỉnh sửa APK. SHA-256: `83e641639354336680c57ef50d3129f08e7487e56e8c8efb0ef2bf5eae070323`. Package: `io.github.daksh_mor.valu`.

Vulkan của bản game này báo lỗi trình bày khung hình trên máy thử. Phép thử dùng tùy chọn OpenGL Compatibility có sẵn của Godot qua activity chính, trên AOSP có ADB root:

```bash
python3 Tests/FPSGameJourney/game_control.py start-valu
```

Helper chỉ chạy với thư mục có marker `.fps-game-test-root` và một profile, xác minh tên AVD trước khi thao tác. Nó khởi chạy game/đọc bằng chứng; thao tác bàn phím, chuột và menu trong phép thử đi qua giao diện MandroidE.

Trong game chọn **Host Game → TDM → graybox → Start Match**. Bật F8 trong MandroidE. Trong **Sắp xếp**, căn nút với HUD; tọa độ chuẩn hóa đã thử:

| Điều khiển | X | Y |
| --- | --- | --- |
| WASD | 0,18 | 0,78 |
| CAM | 0,65 | 0,45 |
| BẮN | 0,8944 | 0,8133 |
| NGẮM | 0,8193 | 0,5916 |

Bán kính WASD 0,1, vùng camera 0,18 cạnh ngắn, độ nhạy 1×, không đảo Y. Nhấn F9 trước khi thử chuột; chờ hình ảnh game phản hồi trước khi Escape nhả đầu vào. [Cấu hình đã thử](fps-game-evidence/game-controls.json).

OpenArena 0.8.8.45 cũng được thử nhưng kẹt tải trận trong driver GLES1 (`glGetFloatv`), trên Android 15/12 và cả emulator 37.3.10/36.2.12. Các tùy chọn GPU và GLAsyncSwap không giải quyết được. Không tính các bước điều khiển chưa chạy trong OpenArena là đạt; không đưa các cờ thử đó vào runtime chính.

## Phạm vi

Đây là phép thử chức năng bằng đầu vào chuột/bàn phím tổng hợp trên game thật. Chưa thử chuột vật lý, độ trễ, FPS ổn định, game thương mại, trận đấu với người khác hoặc bốn ngón đồng thời trong game này. Phép đo bốn ngón trước đây dùng APK ghi MotionEvent được lưu riêng trong tài liệu 0.10.0. Chế độ OpenGL và ADB root ở đây thuộc cấu hình thử Valu; không phải cam kết game chạy mặc định trên mọi máy Google Play.
