import SwiftUI

struct ComponentCatalog: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                SectionHeading(title: "MandroidE · Design system", subtitle: "Màu semantic, control native và trạng thái dùng chung.")
                HStack {
                    StatusBadge(title: "Đã tắt")
                    StatusBadge(title: "Đang chạy", symbol: "checkmark.circle", tone: .success)
                    StatusBadge(title: "Chưa xác minh", symbol: "exclamationmark.circle", tone: .warning)
                    StatusBadge(title: "Mất kết nối", symbol: "xmark.circle", tone: .error)
                }
                InlineNotice(message: "Cấu hình phần cứng được áp dụng ở lần khởi động tiếp theo.")
                OperationProgressView(title: "Đang tải Android · 1,2 GB / 2,3 GB", fraction: 0.52, cancel: {})
                HStack {
                    Button("Khởi động") {}.buttonStyle(PrimaryActionStyle())
                    Button("Khởi động") {}.buttonStyle(PrimaryActionStyle()).disabled(true)
                    Button("Thứ cấp") {}
                    Button("Xóa máy…", role: .destructive) {}
                }
                ShortcutCard(title: "Điều khiển game", subtitle: "Ánh xạ phím và chuột theo từng trò chơi.", symbol: "gamecontroller", action: {})
                ContentUnavailableView("Chưa có máy ảo", systemImage: "iphone.gen3", description: Text("Tạo máy Android đầu tiên để bắt đầu."))
            }.padding(32)
        }.frame(width: 760, height: 600).tint(AppTheme.accent)
    }
}

#Preview("Light") { ComponentCatalog().environment(\.colorScheme, .light) }
#Preview("Dark") { ComponentCatalog().environment(\.colorScheme, .dark) }
