# Cấu trúc MandroidE

Ứng dụng giữ nguyên các target SwiftPM: `MandroidE`, `MandroidCore`, `CArchive`, `MandroidEProbe`. Cấu trúc theo tính năng nằm bên trong từng target, không thêm framework bên ngoài.

## App

`Sources/MandroidE/App/` chứa entry point, menu, workspace và composition root. `AppModel` sở hữu một bộ session dùng chung cho một VM đang chạy, đồng thời điều phối operation và lỗi. Các phương thức được nhóm trong `Features/*/AppModel+*.swift` theo chủ đề.

Trạng thái trình bày được tách thành các model `@Observable`:

| Model | Trách nhiệm |
|---|---|
| `DeviceLibraryModel` | Danh sách, lựa chọn máy, runtime đã cài, hồ sơ Magisk |
| `ProvisioningModel` | Kế hoạch tải/cài, license, tiến độ và máy chờ khởi động |
| `PlayerModel` | Chế độ hiển thị, cửa sổ tách, game mapping và trạng thái con trỏ |
| `ToolsModel` | Phiên bản Frida và mở/đóng log |
| `ArchivesModel` | Tiến độ sao lưu, nhân bản và khôi phục |
| `WorkspaceNavigation` | Bốn khu vực và bảng inspector |

`AppModel` hiện giữ các property chuyển tiếp để các tác vụ cũ tiếp tục dùng cùng một nguồn trạng thái. Các model con không tạo thêm emulator, kết nối ADB hay stream video. Session và I/O vẫn được khởi tạo tập trung trong composition root; đây chưa phải một hệ thống service hoàn toàn có thể thay bằng mock.

`AppOperation` biểu diễn loại thao tác, máy liên quan và thông điệp hiện tại. `isWorking` được tính từ operation đang tồn tại; không có một cờ busy độc lập có thể lệch trạng thái.

## Luồng hiển thị

```mermaid
flowchart LR
    Sidebar[Danh sách thiết bị] --> Workspace[Workspace]
    Workspace --> Tabs[Tổng quan / Cấu hình / Điều khiển / Công cụ]
    Tabs -->|Máy đã tắt hoặc màn hình đã tách| Page[Nội dung theo khu vực]
    Tabs -->|Máy đang chạy| Player[Player giữ nguyên trong view tree]
    Player --> Inspector[Cấu hình và công cụ bên cạnh]
```

Chuyển tab khi VM đang chạy chỉ mở inspector; `AndroidVideoView` vẫn giữ nguyên trong nhánh player. Chuyển về Tổng quan đóng inspector. Khi dừng VM, khu vực đang chọn tiếp tục xuất hiện dưới dạng trang đầy đủ. Tách/gắn màn hình tiếp tục dùng cơ chế cửa sổ AppKit hiện có.

Điều hướng và mở panel giải phóng input đang giữ. Các cơ chế Escape, mất focus, thay đổi hình học và nhả đa điểm trong `AndroidVideoView`/`PointerCapture` được giữ nguyên.

## Core

| Thư mục trong `Sources/MandroidCore` | Nội dung |
|---|---|
| `Devices` | Profile, validation, phần cứng, lưu trữ và quy tắc cấu hình |
| `Runtime` | Metadata, tải, cài và commit runtime |
| `Sessions` | Vòng đời emulator và truyền màn hình |
| `Root` | Magisk, Frida, system-write và capture policy |
| `Archives` | Backup, clone và restore |
| `Input` | Game controls, FPS và motion |
| `Infrastructure` | Tiến trình, transaction filesystem và giải nén |

Ở lượt refactor giao diện, các tệp Core hiện có được chuyển thư mục mà không sửa nội dung. Quy tắc bật ghi `/system` trước đây nằm trong binding của view được thêm dưới dạng `DeviceProfile.settingWritableSystem`, có kiểm thử riêng. Những bản sửa Core phát hiện trong hồi quy sau đó được ghi tại [báo cáo hồi quy](regression-2026-12-10.md); schema profile, migration và dữ liệu người dùng được giữ nguyên.

## Kiểm thử

```bash
bash scripts/test.sh
bash scripts/build-app.sh
```

`MandroidCoreTests` kiểm tra domain và dịch vụ bằng fixture/process có kiểm soát. `MandroidEFeatureTests` kiểm tra điều hướng workspace và draft tạo máy mà không khởi tạo AppModel hoặc chạm runtime người dùng. Test vòng đời Core cần mở socket localhost; sandbox chặn socket sẽ làm nhóm này thất bại dù code build thành công.

Các probe và journey trong `Tests/DisplaySmoke`, `Tests/FridaSmoke`, `Tests/GamingSmoke`, `Tests/FPSGameJourney` vẫn dùng Android thật. Unit test không thay thế các lượt này.
