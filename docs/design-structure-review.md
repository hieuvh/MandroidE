# Đánh giá design system, cấu trúc và khả năng open source

Ngày đánh giá: **10/12/2026**. Phạm vi: workspace MandroidE, mã Swift và giao diện bản `.app` đang chạy.

> Báo cáo này ghi nhận trạng thái trước refactor. Phần cải tiến giao diện/cấu trúc đã được triển khai; xem [cấu trúc hiện tại](architecture.md), [design system](design-system.md) và [kết quả kiểm tra](design-refactor-validation.md). Các nhận xét về số dòng và đường dẫn bên dưới là bằng chứng tại thời điểm đánh giá ban đầu.

## Nhận định

MandroidE đã có nền tảng tốt cho một công cụ Android native trên Mac: SwiftUI/AppKit, lõi tách riêng, kiểm tra checksum, phục hồi giao dịch tệp và tài liệu kiểm thử thực tế. Tuy nhiên, giao diện đang phát triển theo từng tính năng; hệ thống thiết kế mới ở mức quy ước cục bộ. Bản workspace hiện tại cần bổ sung giấy phép, quy trình đóng góp và kiểm tra tự động trước khi ra mắt công khai dưới dạng dự án open source.

Định hướng đề xuất: **ứng dụng quản lý Android native, gọn và rõ; màn hình Android là nội dung chính; các công cụ chuyên sâu xuất hiện đúng ngữ cảnh**. Giữ nhận diện mint, SF Symbols và các control hệ thống.

| Mảng | Hiện trạng | Ưu tiên |
|---|---|---|
| Nền tảng native | Tốt: split view, menu bar, phím tắt, cửa sổ Android tách riêng | Giữ lại |
| Phân cấp thông tin | Trang quản lý dài; cấu hình chuyên sâu xuất hiện quá sớm | P1 |
| Design system | Màu và kiểu card lặp lại; chưa có token/component dùng chung | P1 |
| Cấu trúc mã | Core độc lập; app tập trung nhiều trách nhiệm ở hai tệp | P1 |
| Accessibility và ngôn ngữ | Có nhãn cho toolbar; ép Dark Mode, còn chữ nhỏ và chuỗi Anh/Việt lẫn nhau | P1 |
| Open source | Có third-party notices; thiếu license dự án, CI và tài liệu cộng đồng | P0/P1 |

P0: xử lý trước khi công bố mã nguồn. P1: nền tảng cho bản public preview. P2: hoàn thiện sau đó. Đây là đánh giá định tính, không phải chứng nhận tuân thủ HIG hay kết quả đo usability.

## Bằng chứng và giới hạn

- Quan sát trực tiếp màn hình quản lý thiết bị và sheet tạo máy mới; mở rồi hủy sheet, không tạo hay khởi động máy.
- Đọc cấu hình package, build/test scripts, các view chính, AppModel, domain, session, cấu hình phần cứng, notices và README.
- `Sources/MandroidE`: **11 tệp, 2.224 dòng**; `MandroidCore`: **23 tệp, 3.817 dòng**. `MainView.swift` có 586 dòng, `AppModel.swift` có 578 dòng: cộng lại khoảng **52% mã target giao diện**. Kích thước là tín hiệu cần phân ranh giới, không tự nó chứng minh lỗi.
- Tìm thấy **116 khai báo `@Test` trong 12 tệp core test**; không chạy lại test trong lượt đánh giá này. Chưa thấy `#Preview`, target UI test, string catalog hay thư mục CI `.github` trong workspace.
- `MandroidCore` không import SwiftUI. Không kết luận rằng mọi luồng đều có thể kiểm thử độc lập: nhiều session vẫn dùng tiến trình, mạng và filesystem thật.
- Workspace không có metadata Git; `git rev-parse` báo không phải Git repository. Không thể xác minh remote, lịch sử, file đã track hay cấu hình GitHub từ bản sao này.
- Không tìm thấy `RTK.md` trong dự án và các thư mục cha, cũng không thấy trong phạm vi dự án lân cận đã tra cứu. Báo cáo dựa trên nguồn hiện có và chỉ dẫn trong chat.
- Chưa đo contrast, chạy VoiceOver đầy đủ, kiểm thử tất cả kích thước cửa sổ hay quan sát lại player đang streaming. Nhận xét player dựa trên mã nguồn. Đây không phải audit bảo mật hoặc kiểm toán giấy phép đầy đủ.

## Design system và trải nghiệm

### P1 — Chia màn hình theo tác vụ

**Bằng chứng:** `Sources/MandroidE/MainView.swift:31` đặt device, archive, hardware, game controls, root và Frida trong một trang cuộn. `MainView.swift:71` lại đưa nhiều nhóm này vào sheet Công cụ Android khi máy đang chạy.

**Tác động:** người mới phải đọc nhiều lựa chọn trước khi chạy máy; vị trí cấu hình thay đổi theo trạng thái máy. Ở giao diện đang chạy, cây accessibility của trang quản lý liệt kê 142 mục, gồm nhiều cặp tọa độ game.

**Đề xuất:** giữ sidebar danh sách máy; mỗi máy có bốn khu vực ổn định:

| Khu vực | Nội dung mặc định |
|---|---|
| Tổng quan | Tên máy, trạng thái, Android, phần cứng tóm tắt, nút Khởi động/Mở màn hình |
| Cấu hình | Phần cứng, hiển thị; phần nâng cao thu gọn |
| Điều khiển | Preset game, sửa trực tiếp trên màn hình; tọa độ số trong mục nâng cao |
| Công cụ | ADB, root, Frida, sao lưu/nhân bản; nhật ký có khu vực riêng |

Khi chạy, player chiếm nội dung trung tâm; inspector bên phải cho tác vụ ngắn thay sheet lớn chặn màn hình. Trên cửa sổ hẹp, inspector có thể trở thành sheet. Khi màn hình đã tách, tổng quan vẫn hữu ích và có nút Hiện cửa sổ Android.

Không tạo thêm tầng điều hướng cho mỗi nhóm nhỏ. Mục đích là giảm trang cuộn dài và giữ vị trí tác vụ nhất quán. Hướng này phù hợp với khuyến nghị macOS về mật độ thông tin, hạn chế modality và hỗ trợ cửa sổ linh hoạt của [Apple HIG](https://developer.apple.com/design/human-interface-guidelines/designing-for-macos).

### P1 — Tạo máy bằng preset, mở rộng khi cần

**Bằng chứng:** `MainView.swift:519` hiển thị ngay API, loại ảnh, tên, RAM, CPU, kích thước, DPI, lưu trữ và root. Giá trị khởi tạo RAM/CPU/lưu trữ hiện không khớp preset Full HD, nên sheet mở với “Tùy chỉnh” (`MainView.swift:526`, `DeviceHardware.swift:35`).

**Đề xuất:** dùng một sheet ngắn với tên máy, Android, loại ảnh và preset khớp dữ liệu mặc định. “Tùy chỉnh phần cứng” mở RAM/CPU/DPI. Chỉ dùng wizard nhiều bước nếu kiểm thử cho thấy sheet này vẫn quá tải.

Sau xác nhận, trình bày tiến độ theo giai đoạn **Chuẩn bị → Tải → Xác minh → Cài → Khởi động**, có dung lượng và Hủy/Tiếp tục phù hợp với khả năng hiện có. Giữ bước đọc và chấp nhận license SDK hiện tại; không tự chấp nhận thay người dùng.

Đặt nhãn cố định cho Tên máy và Phiên bản Frida thay vì chỉ dựa vào placeholder. Đưa giải thích ABI/API dài vào help hoặc tài liệu; những thông tin ảnh hưởng lựa chọn như có Play Store và dung lượng trống vẫn hiện tại chỗ.

### P1 — Tập trung token và component

**Bằng chứng:** mint được khai báo riêng trong `MainView.swift:5` và `EmbeddedPlayerView.swift:6`. `MainView.swift:476` có `cardStyle()` riêng; `FridaToolsView.swift:53` lặp lại padding/background/border. Các sheet có kích thước và padding riêng.

**Đề xuất cho phiên bản đầu:**

| Thành phần | Quy ước đề xuất |
|---|---|
| Màu | `accent`, `surface`, `surfaceSecondary`, `separator`, `textPrimary`, `textSecondary`, `success`, `warning`, `error`; ưu tiên màu semantic của AppKit |
| Khoảng cách | Thang 4, 8, 12, 16, 24, 32 pt cho layout tùy chỉnh; không ép lại padding control native |
| Typography | Title, section heading, body, caption và mono; control dùng font hệ thống, mono dành cho lệnh/ID/log |
| Hình khối | Một kiểu section container, border nhẹ; giảm card lồng nhau |
| Trạng thái | `StatusBadge`, `InlineNotice`, `OperationProgress`, `EmptyState`, `ErrorState` |
| Control | Button native: primary, secondary, destructive; field row có label và thông báo validation |
| Tài liệu | Một trang catalog với trạng thái thường, disabled, busy, lỗi và các appearance |

Chỉ thêm component khi có ý nghĩa dùng chung; không bọc mọi `Text` và `Button`. DS ban đầu có thể nằm trong target app, chưa cần phát hành thành Swift package riêng.

### P1 — Appearance và accessibility có tiêu chí kiểm chứng

**Bằng chứng:** `.preferredColorScheme(.dark)` xuất hiện ở root, sheet và cửa sổ tách. Có chữ 9 pt tại `MainView.swift:119`; license/log dùng 11 pt. Toolbar player đã có `.help`, `accessibilityLabel` và hint — đây là điểm nên giữ.

**Đề xuất:** giao diện quản lý theo appearance hệ thống; canvas Android có thể tiếp tục màu đen. Dùng nền/chữ semantic, bổ sung biến thể accent phù hợp nếu cần. Giảm chữ quá nhỏ trong phần thông tin thiết yếu; không kết luận mọi caption hiện tại đều không đạt chuẩn.

Kiểm tra Light/Dark, Increase Contrast, Reduce Transparency, bàn phím và VoiceOver. Nhãn thiết bị nên được đọc là tên máy và trạng thái, bỏ mô tả trang trí “Iphone, Third Generation” khỏi ảnh biểu tượng. Với form số, xác minh label được liên kết đúng với field thay vì chỉ có `Text` đặt cạnh nhau.

Chốt mục tiêu contrast cho text thường là 4,5:1; đo màu sau khi composite với nền thật. Apple khuyến nghị kiểm tra cả hai appearance và sử dụng màu hệ thống có biến thể accessibility. Xem [Dark Mode](https://developer.apple.com/design/human-interface-guidelines/dark-mode) và [Accessibility](https://developer.apple.com/design/human-interface-guidelines/accessibility).

### P1 — Phân biệt cấu hình và trạng thái đã xác minh

**Bằng chứng:** sheet tạo máy mặc định `automaticRoot = true` (`MainView.swift:524`). `disableSecureFlag` mặc định true cho hồ sơ mới và dữ liệu migration (`Domain.swift:144`, `Domain.swift:175`). Mô tả tác động đang nằm sâu trong phần cấu hình.

**Đề xuất khi hướng tới người dùng rộng:** preset mặc định dùng Android gốc; người dùng chủ động bật root và tùy chọn cho phép chụp nội dung được bảo vệ. Có thể cung cấp preset Kiểm thử dành cho người dùng chuyên môn, với lựa chọn được giải thích rõ. Không tự đổi hồ sơ cũ trong một thay đổi giao diện.

Badge nên phân biệt **Đã cấu hình Magisk**, **Root đã xác minh** và **Chưa xác minh**. Tiếp tục chỉ hiển thị trạng thái thành công của hook khi agent xác nhận như cơ chế hiện có. Đây là đề xuất về khả năng hiểu và niềm tin khi phát hành công khai, không phải kết luận rằng bản hiện tại báo sai root.

### P2 — Ngôn ngữ nhất quán, trạng thái dễ hiểu

Chuỗi “Create and root AVD automatically” đang lẫn vào giao diện tiếng Việt (`MainView.swift:552`). Core cũng chứa chuỗi lỗi/nhãn hiển thị tiếng Việt.

Đề xuất catalog `en`/`vi` được đóng gói bằng SwiftPM resources; README tiếng Anh cho cộng đồng quốc tế và README tiếng Việt liên kết rõ ràng. Giữ nguyên thuật ngữ chuẩn ADB, APK, Magisk. Lỗi domain nên có mã/kiểu rõ ràng; UI ánh xạ sang thông điệp có thể dịch. Không cần chuyển toàn bộ một lần.

Các notice như cài APK xong cần vùng thông báo ổn định, có thể đọc bằng accessibility. Lỗi thao tác thường có nút Thử lại/Xem nhật ký; tránh dùng một alert chung cho mọi tình huống nếu có cách phục hồi tại chỗ.

## Cấu trúc và kiến trúc

### Bản đồ hiện tại

1. `Package.swift` đã phân target App, Core, Probe, CArchive và CoreTests.
2. App composition dùng `@State AppModel`; các view nhận `@Bindable`.
3. Core có domain, service/session và hạ tầng; không phụ thuộc SwiftUI.
4. `AppModel` điều phối thiết bị, runtime, root, Frida, archive và player.
5. Cùng model còn quản lý sheet, clipboard, native panels và cửa sổ AppKit.
6. Các service cụ thể được tạo ngay trong `AppModel.init(paths:)`.
7. Chỉ đường dẫn dữ liệu được inject ở app boundary; chưa có môi trường fake cho preview.
8. Core tests dùng fixture và tiến trình giả; UI chưa có target kiểm thử riêng trong package này.
9. Một số rule cập nhật hồ sơ nằm trong binding của view, ví dụ bật writable system.
10. Cấu trúc hiện tại phù hợp prototype, nhưng ranh giới giữa điều phối và trình bày cần rõ hơn để nhiều người cùng đóng góp.

### P1 — Tách trách nhiệm theo feature, giữ Core

**Bằng chứng:** `AppModel.swift:53` khởi tạo trực tiếp các session, video view và archive service. `MainView.swift:347` chứa rule bật root/Magisk khi bật ghi system; `AppModel.swift:550` quản lý một cờ busy cho nhiều loại tác vụ.

**Đề xuất:** giữ `AppModel` làm composition root mỏng. Tách `DeviceLibraryModel`, `ProvisioningModel`, `PlayerModel` và `ToolsModel` khi chuyển từng feature. Những service runtime, archive và session có sẵn tiếp tục được tái sử dụng. Không thêm coordinator hoặc protocol chỉ để đủ tầng.

Rule như `setWritableSystem(_:for:)` nên đi qua model/service với validation domain, giúp CLI/probe và UI dùng chung. Thêm dependency injection tại các ranh giới cần fake: session actions, runtime provisioning, archive, native panels. Không cần trừu tượng hóa mọi thao tác FileManager.

Thay dần `isWorking`/`workStatus` bằng trạng thái operation có kiểu: đang làm gì, thuộc máy nào, tiến độ, có thể hủy không, lý do khóa. Giữ giới hạn một VM chạy tại một thời điểm; thay đổi cách biểu diễn state không đồng nghĩa mở chạy song song.

Tổ chức thư mục gợi ý, ban đầu vẫn giữ nguyên các target SwiftPM:

```text
Sources/
  MandroidE/
    App/                  # entry point, composition, commands
    DesignSystem/         # tokens, shared components, catalog
    Features/
      DeviceLibrary/      # sidebar, overview, create/edit
      Provisioning/       # install, licenses, progress
      Player/             # embedded display, detached window
      Controls/           # mapping, FPS, visual editor
      Tools/              # ADB, root, Frida
      Archives/           # backup, clone, restore
    Platform/             # AppKit panels, clipboard, pointer bridge
    Resources/            # localized resources
  MandroidCore/
    Devices/              # profile, hardware, validation, storage
    Runtime/              # repository, download, installation
    Sessions/             # emulator and display lifecycle
    Root/                 # Magisk and system-write behavior
    Archives/
    Infrastructure/       # command runner, file transaction
  CArchive/
  MandroidEProbe/
Tests/
  MandroidCoreTests/
  FridaSmoke/
  DisplaySmoke/
  GamingSmoke/
```

Không đề xuất chuyển sang TCA, micro-packages hoặc viết lại render/input pipeline. Rủi ro thay đổi vòng đời emulator cao hơn lợi ích của một cuộc viết lại toàn bộ.

### P1 — Preview và kiểm thử có mục tiêu

Thêm preview bằng dữ liệu giả cho device row, status badge, progress và các form trước. Sau đó kiểm thử trạng thái thiếu runtime, đang boot, mất video nhưng VM vẫn chạy, root chưa được cấp và lỗi có thể thử lại.

Giữ core tests hiện có. Thêm test cho rule vừa chuyển khỏi view và state transition quan trọng; không tạo test chỉ để kiểm tra padding hay mirror nội dung component. Journey UI tối thiểu nên bao gồm tạo máy, validate cấu hình, hiển thị busy và phục hồi từ lỗi. Ghi rõ smoke test nào cần Android thật và không chạy mặc định trong CI thuần unit.

## Sẵn sàng open source

### P0 — Giấy phép và phạm vi phát hành

Chưa có `LICENSE` cho MandroidE. `Resources/Apache-2.0-scrcpy.txt` và `ThirdPartyNotices.txt` mô tả bên thứ ba, không cấp phép cho mã do dự án sở hữu. Theo [GitHub Docs](https://docs.github.com/en/repositories/managing-your-repositorys-settings-and-features/customizing-your-repository/licensing-a-repository), repository public cần giấy phép phù hợp để người khác có quyền dùng, sửa và phân phối theo mô hình open source.

Nếu mục tiêu là tái sử dụng rộng, **Apache-2.0 là ứng viên nên xem xét** cho phần mã bạn có quyền cấp phép; đây là license permissive có điều khoản cấp quyền bằng sáng chế. Nếu muốn nghĩa vụ chia sẻ mã nguồn các bản phân phối phái sinh, cần cân nhắc license copyleft. Xem [mô tả Apache-2.0](https://choosealicense.com/licenses/apache-2.0/).

Trước khi quyết định, lập danh mục nguồn gốc cho mã tham khảo hoặc chuyển thể từ scrcpy, rootAVD, Magisk, Frida và công cụ scanner; kiểm tra license theo đúng phiên bản. Việc tải binary riêng không tự xác định toàn bộ nghĩa vụ cấp phép của mã đã sao chép/chuyển thể. Báo cáo này chưa xác nhận tính tương thích license của toàn bộ dự án và không tự áp license.

`google-one-scanner-macos/` có README, runtime Python/Node và test riêng, không thuộc target package MandroidE. Đề xuất phát hành thành repository độc lập hoặc để ngoài đợt public đầu, với tài liệu tích hợp riêng. Không xóa thư mục hiện tại để thực hiện đề xuất này.

### P0 — Chuẩn bị tập tin công bố

Tạo Git repository hoặc xác định checkout gốc trước, rồi duyệt danh sách file sẽ đưa vào commit. `.gitignore` hiện đã loại `.research`, `.build`, `dist`; thư mục scanner cũng có ignore cho `.venv`/`.cache`.

Cần rà **tập file định công bố và lịch sử nếu có** để loại runtime/AVD/userdata, tài khoản trong Android, log có định danh, ảnh chụp có dữ liệu cá nhân và khóa ký thử nghiệm. Workspace nghiên cứu hiện chứa các nhóm artifact này; chưa có bằng chứng chúng đã được track hoặc đã lộ. Không đưa các tệp `test-key.p12` sinh ra trong `.research` vào bản source distribution.

### P1 — Làm cho người khác build và đóng góp được

| Hạng mục | Nội dung cần có |
|---|---|
| README | Mô tả ngắn, ảnh sản phẩm đã làm sạch, yêu cầu macOS/CPU, cài đặt, build, test, giới hạn, license, đóng góp |
| CONTRIBUTING | Cài toolchain, sơ đồ code, chạy test, quy ước PR, thay đổi UI cần ảnh minh họa |
| SECURITY | Cách báo lỗi riêng tư, phạm vi phiên bản hỗ trợ, đầu mối liên hệ thực tế |
| CODE_OF_CONDUCT | Quy tắc cộng đồng và người thực thi có thể liên lạc |
| Issue/PR templates | CPU/macOS/Android, bước tái hiện, log đã xóa dữ liệu riêng; ảnh với thay đổi UI |
| CI | Build/test trên macOS với phiên bản Xcode được ghi nhận; tách smoke test cần emulator thật |
| Release | Tag, changelog, checksum, nguồn tải, khác biệt giữa source build và binary phát hành |
| Support matrix | Apple Silicon đã kiểm chứng; Intel/Android chưa E2E ghi đúng mức hỗ trợ |

README hiện dài 257 dòng, chứa nhiều lịch sử kiểm chứng từng phiên bản. Giữ phần này nhưng chuyển sang `docs/verification/` hoặc changelog; trang đầu tập trung giúp người mới chạy app và biết giới hạn. README tiếng Anh và bản Việt nên liên kết qua lại.

Nguồn đối chiếu: [hướng dẫn đóng góp của GitHub](https://docs.github.com/en/communities/setting-up-your-project-for-healthy-contributions/setting-guidelines-for-repository-contributors), [hướng dẫn khởi tạo dự án open source](https://opensource.guide/starting-a-project/).

### P1/P2 — Tách phát hành source và binary

Script build hiện ký ad-hoc (`scripts/build-app.sh`). Có thể công bố source preview trước; với binary cho người dùng phổ thông, cần chuẩn bị quy trình Developer ID/notarization để có trải nghiệm phân phối phù hợp. Không coi notarization là điều kiện để mã nguồn trở thành open source. Đối chiếu [hướng dẫn notarization của Apple](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution).

## Thứ tự triển khai đề xuất

| Đợt | Công việc | Điều kiện hoàn thành |
|---|---|---|
| 1 — Chuẩn bị công khai | Chốt phạm vi, nguồn gốc, license; lọc tập file; README/CONTRIBUTING; CI | Một checkout sạch build/test được; nội dung phát hành đã được duyệt |
| 2 — Nền tảng giao diện | Tokens, component dùng chung, appearance hệ thống, nhãn form và tiếng Anh/Việt | Catalog thể hiện đủ trạng thái; kiểm tra Light/Dark/Contrast/keyboard |
| 3 — Tác vụ và kiến trúc | Tổng quan gọn, form tạo máy bằng preset, cấu hình/công cụ theo khu vực; tách model dần | Người dùng tìm được thao tác chính mà không đọc trang cấu hình dài; rule domain có test |
| 4 — Public preview | Ảnh/demo sạch, support matrix, release notes, binary workflow nếu phát hành app | Công khai đúng khả năng đã xác minh, có kênh báo lỗi và cách đóng góp |

Không cần chờ hoàn thiện toàn bộ design system mới mở source preview. Ưu tiên đợt 1 trước, công khai lộ trình UI, sau đó cải tiến theo phản hồi.

## Tiêu chí nghiệm thu giao diện

- Ở kích thước tối thiểu hiện tại 920 × 650, tên/trạng thái máy và hành động chính hiển thị ngay, không bị che bởi card cấu hình.
- Tạo máy mặc định bằng preset hợp lệ, không phải nhập RAM/CPU/DPI; phần nâng cao vẫn truy cập được.
- Mỗi khu vực chỉ có một hành động primary; xóa máy nằm trong menu quản lý hoặc vùng riêng, giữ confirmation hiện có.
- Cấu hình không đổi vị trí bất ngờ khi VM chuyển từ tắt sang chạy; lý do khóa có thể đọc được bằng bàn phím và VoiceOver.
- Phân biệt “VM đang chạy”, “video đã kết nối” và “root đã xác minh”; mất video có cách kết nối lại.
- Kiểm tra Light/Dark, contrast đã đo, không mất label khi field có dữ liệu, không dùng màu làm dấu hiệu trạng thái duy nhất.
- Escape tiếp tục giải phóng chuột FPS, mất focus nhả input; các thay đổi bố cục không làm hỏng pipeline input hiện có.

## Tài liệu tham chiếu

Các đề xuất được đối chiếu với Apple HIG và tài liệu GitHub nêu tại từng mục. Báo cáo sử dụng skill Axiom Design làm khung rà soát, ưu tiên hướng dẫn macOS hiện hành khi có khác biệt với checklist đa nền tảng.

Bản minh họa tương tác đi kèm thể hiện điều hướng bốn khu vực, sheet tạo máy rút gọn và trạng thái chạy giả lập. Đã kiểm tra chuyển tab, mở/hủy sheet, đổi trạng thái chạy/tắt; không ghi nhận lỗi console trong các thao tác này. Các lựa chọn cấu hình chỉ mang tính minh họa, không kết nối emulator và chưa phải bản triển khai SwiftUI. Chưa kiểm thử đầy đủ appearance sáng, responsive hoặc accessibility của bản minh họa.
