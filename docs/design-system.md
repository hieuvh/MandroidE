# Design system MandroidE

Mục tiêu: giao diện quản lý native, bốn khu vực ổn định, màn hình Android làm nội dung chính. Hệ thống sử dụng SwiftUI/AppKit và SF Symbols; không có dependency giao diện bên ngoài.

## Token

`Sources/MandroidE/DesignSystem/Theme.swift` là nơi định nghĩa màu và thang khoảng cách.

- Nền và separator dùng màu semantic AppKit, thích ứng với appearance và các tùy chọn accessibility của macOS.
- Mint có biến thể sáng/tối. `onAccent` đi cùng nền accent cho nút primary; không dùng mint sáng làm chữ trên nền trắng.
- Khoảng cách layout: 4, 8, 12, 16, 24, 32 pt. Control native giữ cách bố trí của hệ thống.
- Typography dùng text style hệ thống. Mono dành cho log, lệnh và định danh kỹ thuật.
- Canvas Android giữ nền tối; các phần quản lý không ép Dark Mode.

## Component

| Component | Khi sử dụng |
|---|---|
| `StatusBadge` | Trạng thái ngắn, kết hợp nhãn và biểu tượng |
| `InlineNotice` | Hướng dẫn hoặc kết quả thao tác tại vị trí liên quan |
| `OperationProgressView` | Tiến độ xác định/không xác định và Hủy |
| `SectionHeading` | Tiêu đề nhóm với mô tả tùy chọn |
| `ShortcutCard` | Truy cập nhanh đến một khu vực |
| `SheetHeader` | Tiêu đề và mô tả sheet |
| `PrimaryActionStyle` | Hành động chính với cặp màu accent/onAccent |
| `.sectionSurface()` | Nền và border dùng chung cho nhóm nội dung |

`ComponentCatalog.swift` có preview sáng/tối, trạng thái disabled, busy, lỗi và empty. Component catalog không tạo session hoặc dùng dữ liệu thiết bị.

Không bọc mọi `Text` hay `Button` thành component. Chỉ thêm abstraction khi có ngữ nghĩa hoặc hành vi lặp lại.

## Quy tắc bố cục

Sidebar chọn máy; bốn khu vực là Tổng quan, Cấu hình, Điều khiển và Công cụ. `⌘1…⌘4` chuyển khu vực. Khi VM chạy, cấu hình/công cụ xuất hiện trong inspector và giữ player hoạt động. Công cụ xóa máy nằm trong menu quản lý, có bước xác nhận cũ.

Sheet tạo máy dùng preset khớp với thông số thật. Phần cứng chi tiết nằm trong disclosure. Root tự động và lựa chọn khởi động ngay vẫn được thể hiện rõ; mặc định root/capture của bản cũ được giữ để tránh đổi hành vi ngoài phạm vi refactor. Lựa chọn chụp nội dung bảo vệ có mô tả tác động.

Tên máy, thông số số và phiên bản Frida có accessibility label. Icon thiết bị trang trí không tham gia tên được đọc của sidebar row. Các trạng thái không dựa vào màu đơn lẻ.

## Trước khi thêm giao diện

Kiểm tra cửa sổ tối thiểu 920 × 650, light/dark, bàn phím và panel hẹp. Không tạo lại `AndroidVideoView` khi đổi tab. Kiểm tra mất focus và giải phóng input nếu thay đổi vị trí hoặc hình học player. Đo contrast với màu đã composite trên nền thật; không coi dùng màu semantic là bằng chứng tự động đạt chuẩn.

Ngôn ngữ hiện tại của app vẫn là tiếng Việt. Catalog dịch en/vi toàn ứng dụng, bao gồm lỗi trong Core, là công việc riêng tiếp theo.
