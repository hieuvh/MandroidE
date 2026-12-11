import MandroidCore
import SwiftUI

struct DeviceSettingsView: View {
    @Bindable var model: AppModel
    let profile: DeviceProfile
    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            SectionHeading(title: "Phần cứng và hiển thị", subtitle: "Thay đổi được áp dụng ở lần khởi động tiếp theo.")
            if model.configurationLocked { InlineNotice(message: "Tắt máy và chờ thao tác hiện tại hoàn tất để đổi cấu hình.", symbol: "lock") }
            HardwareSettingsView(model: model, profile: profile).id(profile.id).sectionSurface()
            VStack(alignment: .leading, spacing: 16) {
                SectionHeading(title: "Hiển thị")
                Picker("Chế độ hiển thị", selection: Binding(get: { profile.displayMode }, set: { model.setDisplayMode($0, for: profile) })) {
                    ForEach(EmulatorDisplayMode.allCases) { Text($0.title).tag($0) }
                }.disabled(model.configurationLocked)
                Text("Chế độ nhúng hỗ trợ tách màn hình khi máy đang chạy. Cửa sổ Android Emulator dùng hiển thị gốc, giảm tải truyền video.")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Picker("Chất lượng video", selection: Binding(get: { profile.displayQuality }, set: { model.setDisplayQuality($0, for: profile) })) {
                    ForEach(DisplayQuality.allCases) { Text($0.title).tag($0) }
                }.disabled(model.configurationLocked || profile.displayMode == .nativeWindow)
                DisclosureGroup("Đồ họa tương thích") {
                    Toggle("Dùng đồ họa phần mềm khi GPU gặp lỗi", isOn: Binding(get: { profile.softwareGraphics }, set: { model.setSoftwareGraphics($0, for: profile) }))
                        .disabled(model.configurationLocked).padding(.top, 10)
                }
            }.sectionSurface()
        }
    }
}
