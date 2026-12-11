# Hướng dẫn sử dụng MandroidE

Chạy các lệnh từ thư mục gốc repo. Các ghi chú phiên bản mô tả mốc thay đổi; ưu tiên bản mới nhất và xem [phạm vi hiện tại](../README.md#phạm-vi-hiện-tại).

## Chạy ứng dụng

Mở `dist/MandroidE.app` sau khi build:

```bash
bash scripts/build-app.sh
open dist/MandroidE.app
```

1. Chọn **Thêm máy ảo**, chọn **Android 12 / 12L / 13 / 14 / 15** và ảnh **Google Play · Play Store + Services** hoặc **AOSP**. Mỗi phiên bản và loại ảnh dùng máy riêng; không đổi system image trên dữ liệu máy cũ.
2. Chọn mẫu thiết bị; mở **Tùy chỉnh phần cứng** nếu muốn đổi RAM, CPU hoặc màn hình. Bật **Tạo và root tự động** nếu cần root, giữ **Cài runtime còn thiếu và khởi động ngay** để thực hiện toàn bộ luồng. App chỉ hỏi lại điều khoản Google khi chưa từng chấp nhận đúng nội dung đó; các điều khoản mới vẫn cần bạn đọc và đồng ý.
3. Ứng dụng tải Android Emulator, ADB và ảnh hệ thống stable trực tiếp từ Google. Dùng lại Emulator/ADB đã cài khi metadata khớp; các ảnh Android cài song song và được dùng chung giữa các máy cùng loại. Android 12 Google Play ARM64 tải ảnh khoảng **1,47 GB**; Android 15 tải toàn bộ runtime lần đầu khoảng **2,23 GB**. Cần ít nhất **12 GB trống** cho Google Play hoặc **8 GB** cho AOSP. Không cần Android Studio, Java, SDK Manager hay Homebrew. Android chạy bằng Hypervisor.Framework, màn hình hiện trong MandroidE. Lần đầu tải thêm scrcpy-server khoảng **734 KB**.
4. Chọn **Cài APK** hoặc kéo một tệp `.apk` vào khu vực công cụ. Mở ứng dụng đã cài từ màn hình Android.
5. Dùng **ADB shell**, chụp màn hình và các nút Quay lại / Home / Đa nhiệm khi máy sẵn sàng.
6. Trên máy Google Play, chọn **Play Store** và đăng nhập tài khoản Google trong Android để tải ứng dụng. Ứng dụng macOS không đọc thông tin đăng nhập của bạn.

Có thể tạo nhiều hồ sơ máy ảo, mỗi máy có dữ liệu riêng và dùng chung runtime. Bản đầu chạy **một máy tại một thời điểm**. Thoát MandroidE sẽ tắt máy ảo do ứng dụng khởi động.

Giao diện có bốn khu vực: **Tổng quan**, **Cấu hình**, **Điều khiển**, **Công cụ**; dùng **⌘1…⌘4** để chuyển. Khi máy đang chạy, cấu hình và công cụ mở trong bảng bên cạnh màn hình Android. Sao lưu, nhân bản và xóa máy cũng có trong menu **•••** cạnh tên máy. Giao diện quản lý theo chế độ sáng/tối của macOS.

Tài liệu phát triển: [cấu trúc và luồng trạng thái](architecture.md), [design system và component catalog](design-system.md).

## Màn hình Android nhúng

Khi khởi động, khu vực chính chuyển thành màn hình Android cùng thanh công cụ bên phải. Nhấp để chạm, kéo để vuốt, cuộn để cuộn nội dung; nhấp phải hoặc Escape để quay lại. Dùng bàn phím khi màn hình Android đang được chọn. **⌘V** dán văn bản từ macOS; **⌘C/⌘X** lấy nội dung đã chọn trong Android. Văn bản Unicode đã nhập được chuyển qua clipboard Android; clipboard macOS chỉ được cập nhật khi bạn chủ động sao chép hoặc cắt.

Thanh bên có Quay lại, Home, Đa nhiệm, xoay màn hình, âm lượng, dán, cài APK, chụp màn hình và xác minh root. Nút **Công cụ Android** mở Play Store, ADB shell, root, Frida và nhật ký; RAM, CPU và hiển thị nằm trong khu vực **Cấu hình**. Khi mất kết nối hình ảnh, chọn **Kết nối lại** để nối lại màn hình của máy đang chạy.

Chế độ nhúng khởi động với `-no-window`. MandroidE tải **scrcpy-server 5.0.1** từ `Genymobile/scrcpy`, xác minh SHA-256 cố định rồi chạy trong Android bằng ADB shell. Hai kết nối TCP qua ADB forward phục vụ video H.264 và điều khiển; AVSampleBufferDisplayLayer hiển thị hình ảnh trong NSView. Không cần scrcpy desktop, SDL, FFmpeg hay Homebrew. Âm thanh tiếp tục do Android Emulator phát. Khi dừng, ứng dụng đóng kết nối, xóa forward và tệp server tạm của chính phiên này.

### Tách màn hình và hiệu năng (0.7)

- **Tách màn hình** ở đầu trình phát, hoặc **⌘⇧D**, chuyển cùng màn hình sang cửa sổ riêng mà không khởi động lại Android. Chọn **Gắn lại** hoặc đóng cửa sổ phụ để quay về cửa sổ chính. Không mở thêm máy ảo hay luồng video.
- Trước khi khởi động, chọn **Hiển thị → Cửa sổ Android Emulator** để dùng giao diện Qt gốc. MandroidE không chạy encoder, decoder hoặc ADB forward video trong chế độ này. Các nút điều hướng, âm lượng, xoay, cài APK và chụp ảnh vẫn dùng ADB. Dán văn bản bằng **⌘V trực tiếp trong cửa sổ Emulator**.
- **Video nhúng** có ba mức: Tiết kiệm (1024 px / 30 FPS / 2 Mbps), Cân bằng mặc định (1280 px / 60 FPS / 4 Mbps), Sắc nét (1920 px / 60 FPS / 8 Mbps). Đây là giới hạn cạnh dài và tốc độ tối đa, không phải FPS được bảo đảm.
- Bộ phát có keyframe mỗi giây. Khi bộ giải mã quá tải, trình phát bỏ chuỗi khung phụ thuộc và chờ keyframe kế tiếp để tránh tích lũy độ trễ hoặc hiển thị khung hỏng. Không tạo thêm bản sao toàn bộ dữ liệu khi quét NAL.
- Di chuột lên biểu tượng để thấy tên và chức năng trong tooltip và thanh trạng thái. Nút chưa sẵn sàng có giải thích. Điều hướng dùng ADB khi video mất kết nối; clipboard cần luồng điều khiển đang kết nối.

### FLAG_SECURE mặc định

**Tắt FLAG_SECURE trong máy ảo** được bật mặc định cho cả cấu hình mới và cấu hình cũ. Tùy chọn chỉ áp dụng sau khi xác minh **root UID 0** trên chính máy ảo do MandroidE khởi động. Nếu chưa root, giao diện báo **FLAG_SECURE vẫn bật**; máy ảo vẫn dùng được. Với Magisk, chọn **Xác minh root** sau khi cấp quyền Shell nếu cần.

Bộ hỗ trợ `frida-inject 16.7.19` tải từ bản phát hành chính thức, kiểm tra SHA-256 cố định và kiến trúc ELF. Hook tạm thời xử lý bit FLAG_SECURE ở WindowState; các hạn chế khác của chính sách thiết bị được giữ theo kết quả gốc. Không sửa APK, system image hoặc bước xác thực. Nội dung bảo vệ, kể cả màn hình thanh toán, có thể xuất hiện trong ảnh chụp và video. Muốn giữ bảo vệ, tắt tùy chọn trước khi khởi động; việc đổi cần khởi động lại để tạo lại các surface. Trạng thái **Đã tắt FLAG_SECURE** chỉ xuất hiện sau khi agent xác nhận chạy.

Thử giao diện với dữ liệu riêng có thể chạy binary bằng `--data-root /đường/dẫn/tuyệt/đối`; thư mục này chứa runtime, AVD và hồ sơ riêng.

Video giữ đúng tỷ lệ màn hình; vị trí chạm được tính theo vùng hình ảnh, bỏ qua viền đen và cập nhật khi Android xoay. Bản 0.9 hỗ trợ nhiều con trỏ chạm và ánh xạ phím chơi game. Chưa hỗ trợ kéo tệp từ Android sang Mac.

### Chơi game và đa điểm (0.9)

- Nhấn biểu tượng **tay cầm** trên trình phát, **F8 / Fn-F8** hoặc **⌘⇧G** để bật/tắt ánh xạ. Nhấp màn hình Android để nhận phím. Chế độ game mặc định tắt; tắt trước khi nhập văn bản.
- **WASD** giữ và di chuyển một ngón chạm trên cần điều khiển ảo, hỗ trợ hướng chéo. **Space, E, Q** là các nút chạm độc lập; có thể bật thêm **R, F**. Giữ phím để giữ ngón, nhả phím để nhả ngón. Chuột vẫn là một ngón khác, nên có thể di chuyển và bấm hành động cùng lúc.
- Chọn **Sắp xếp**, kéo WASD và các nút đến vị trí điều khiển của game rồi chọn **Xong**. Trong **Điều khiển → Vị trí phím và cần điều khiển** có vị trí X/Y, bán kính cần điều khiển và tùy chọn ẩn lớp phím. Cấu hình lưu riêng cho từng máy.
- **Option-kéo chuột** tạo hai ngón đối xứng quanh tâm màn hình để mô phỏng pinch/zoom. Bật **Trackpad đa điểm** để dùng vị trí ngón tuyệt đối: bắt đầu bằng hai ngón trên trackpad, nhấc hết ngón để kết thúc. macOS có thể chiếm cử chỉ hệ thống; phần trackpad chưa được kiểm thử bằng phần cứng thật.
- Tối đa **10 điểm chạm đồng thời**. Mất focus, đổi cấu hình, tách/gắn cửa sổ hoặc dừng luồng hiển thị sẽ nhả các điểm đang giữ. Các điều khiển này dùng màn hình nhúng và cửa sổ tách của MandroidE.

Đã xác minh Android 15 nhận đúng bốn điểm chạm đồng thời ở cả chiều dọc/ngang, tọa độ chính xác và nhả hết khi dừng luồng. Đây là kiểm thử bằng APK đo sự kiện, chưa đo FPS/độ trễ hoặc xác minh game thương mại. Xem [hướng dẫn và bằng chứng](gaming-and-hardware.md).

### Khóa chuột và camera FPS (0.10)

Bật ánh xạ game bằng F8, rồi nhấn **F9 / Fn-F9** hoặc nút **tâm ngắm** để khóa và ẩn con trỏ. Di chuột xoay camera; **chuột trái cho nút bắn**, **chuột phải cho nút ngắm**. Cách giữ hoặc bật/tắt ngắm tùy cài đặt của game. **Escape hoặc F9** mở khóa và nhả các nút đang giữ; Escape khi đang khóa không gửi Quay lại vào Android. Mất focus, mở menu/công cụ, đổi hình học cửa sổ hoặc mất luồng sẽ mở khóa. Trạng thái khóa không lưu sau khi mở lại app.

Trong **Điều khiển → Chuột FPS**, chỉnh độ nhạy **0,1–5×**, đảo chiều dọc, vị trí và phạm vi vùng camera, vị trí bắn/ngắm và bật/tắt chuột phải. Chọn **Sắp xếp** để kéo các mốc **CAM, BẮN, NGẮM** vào vùng tương ứng trong game; camera nên đặt ở vùng trống bên phải. Chế độ FPS dùng chuột tương đối; trackpad đa điểm và cuộn tạm ngưng trong lúc khóa. Xem [cơ chế và kiểm thử](fps-mouse-look.md).

Bản 0.10.1 xử lý thêm chuột gửi tọa độ tuyệt đối với delta bằng 0. Đã kiểm thử WASD, camera ngang/dọc, bắn, ngắm và thao tác phối hợp trên Valu Android 15 với OpenGL tương thích trong máy thử riêng. Xem [báo cáo và bằng chứng](fps-game-testing.md); chưa thử chuột vật lý hoặc đo hiệu năng chơi game.

### Cấu hình thiết bị (0.9)

Khi **Thêm máy ảo** hoặc tại **Cấu hình thiết bị**, chọn mẫu Điện thoại HD, Full HD, Máy tính bảng, Chơi game ngang hoặc tùy chỉnh RAM, CPU, rộng/cao màn hình, DPI và lưu trữ. Dùng **Áp dụng cấu hình** để lưu thay đổi; phần cứng được áp dụng ở lần khởi động tiếp theo.

RAM **1–16 GB**, bước 512 MB; CPU **1–16 nhân**; mỗi cạnh màn hình **320–3840 pixel chẵn**; DPI **120–640**. Lưu trữ chọn **6 / 8 / 16 / 32 / 64 / 128 GB**, chỉ đổi trước lần boot đầu. Máy đã có userdata giữ nguyên dung lượng; tạo máy mới nếu cần dung lượng khác. Hồ sơ cũ giữ cấu hình 1080 × 1920, DPI 420 và 6 GB. Các mức tối đa không bảo đảm hiệu năng trên mọi Mac.

## Root và ghi hệ thống

Ảnh **Google Play** nguyên bản chứa Play Store, Play Services và Google Services Framework nhưng không hỗ trợ `adb root`. MandroidE 0.3 bổ sung **Magisk 30.6** trên cùng máy Google Play, cung cấp quyền root qua `adb shell su`. Ảnh **AOSP** dùng `adb root` / `adb unroot` như trước.

### Tạo và root tự động

Trong hộp **Máy ảo mới**, bật **Tạo và root tự động**. Luồng native của MandroidE thực hiện chức năng tương đương `rootAVD.sh --create`: cài ảnh đúng phiên bản/ABI, tạo AVD riêng, khởi động ảnh gốc, vá ramdisk bằng công cụ Magisk chính thức, khởi động lại với bản vá riêng rồi xác minh UID 0. MandroidE không gọi trực tiếp script `--create` hoặc sửa ramdisk dùng chung. AOSP dùng `adb root`; Google Play dùng **Magisk 26.4 cho API 31–34** và **Magisk 30.6 cho API 35**. APK của cả hai bản được xác minh kích thước và SHA-256 cố định.

Khi Magisk hỏi quyền cho **Shell**, chọn **Grant** trong Android. App giữ màn hình có thể tương tác trong lúc chờ; không tự bỏ qua bước cấp quyền. Nếu chưa cấp quyền kịp, máy vẫn chạy với Magisk và có thể chọn **Xác minh root** sau đó. Root được thực hiện khi khởi động lại máy đã chọn tự động nhưng chưa hoàn tất. Bỏ chọn **Khởi động với Magisk** sẽ tắt cả yêu cầu root tự động cho máy đó.

### Google Play và Magisk trên cùng máy

1. Chọn máy Google Play, để **Khởi động với Magisk** tắt rồi khởi động máy.
2. Chọn **Cài Magisk**. MandroidE chọn phiên bản phù hợp với Android, tải APK từ bản phát hành chính thức của `topjohnwu/Magisk`, xác minh SHA-256 cố định, tạo boot image tạm từ ramdisk chính máy đó và gọi `boot_patch.sh` chính thức bên trong Android. Máy sẽ tắt rồi khởi động lại bằng bản vá.
3. Chọn **Xác minh root**. Nếu Magisk hỏi quyền cho **Shell** trong Android, chọn **Grant**. Chỉ khi Magisk `su -c 'id -u'` trả về `0`, MandroidE mới hiển thị `su · UID 0` và cho mở **Root shell**. Ứng dụng tìm binary trong các vị trí chuẩn, gồm `/debug_ramdisk/magisk` của ảnh API 35 ARM64 đang dùng.
4. Muốn tắt Magisk: tắt máy, bỏ chọn **Khởi động với Magisk** rồi mở lại. Máy dùng ramdisk Google Play gốc; dữ liệu ứng dụng vẫn thuộc cùng máy ảo.

Ramdisk đã vá nằm riêng theo UUID ở `magisk/<device-uuid>/ramdisk.img`. MandroidE truyền `-ramdisk` khi khởi động; không sửa ảnh ramdisk dùng chung trong SDK. Receipt ghi SHA-256 của ramdisk gốc, bản vá, phiên bản Magisk và kiến trúc. Nếu runtime gốc đổi hoặc bản vá bị thay đổi, ứng dụng từ chối dùng bản vá và yêu cầu cài lại. Hỗ trợ ramdisk CPIO, gzip và LZ4 legacy; bản vá giữ gzip khi ảnh gốc dùng gzip.

Sau lần boot đầu, nếu Package Manager chưa thấy ứng dụng quản lý Magisk, MandroidE cài lại APK chính thức từ cache sau khi xác minh lại SHA-256. Nếu ứng dụng đã có, giữ nguyên dữ liệu và quyền đã cấp. Cache thiếu hoặc sai checksum sẽ không được dùng để khôi phục.

Magisk su khác với adbd chạy bằng root: `adb shell id -u` vẫn trả `2000`, còn lệnh dưới đây phải trả `0` sau khi cấp quyền. Công tắc Magisk cần khởi động lại; tắt nó không đồng nghĩa gỡ ứng dụng quản lý Magisk.

```bash
ADB="$HOME/Library/Application Support/MandroidE/sdk/platform-tools/adb"
"$ADB" -s emulator-5580 shell "/debug_ramdisk/magisk su -c 'id -u'"
"$ADB" -s emulator-5580 shell /debug_ramdisk/magisk su
```

Chế độ này không cài module ẩn root hoặc can thiệp Play Integrity. Khả năng chạy của ứng dụng có kiểm tra root phụ thuộc chính ứng dụng đó.

### AOSP với adb root

Sau khi máy Google Play khởi động, MandroidE xác minh ADB shell có UID 2000 và kiểm tra cả ba gói `com.android.vending`, `com.google.android.gms`, `com.google.android.gsf` trước khi báo sẵn sàng. Khi bật Magisk, kiểm tra thêm phiên bản Magisk; quyền `su` được xác minh riêng. Không gọi `adb root` hoặc `adb unroot` trên ảnh Play.

- Công tắc root gọi `adb root` / `adb unroot` **đúng serial máy ảo**, rồi xác minh `adb shell id -u` trả về `0` / `2000`. Chỉ báo root chưa xác minh không được coi là đã bật hoặc đã tắt.
- Lựa chọn root được áp dụng lại mỗi lần khởi động, kể cả khi AOSP khởi động với adbd có sẵn quyền root. Snapshot bị tắt để tránh khôi phục nhầm trạng thái quyền.
- Root này cấp quyền cho **ADB shell**. Ứng dụng Android không tự có `su` hay Magisk, macOS không bị root và không yêu cầu `sudo`.

### Ghi /system trên mọi phiên bản đang hỗ trợ

**0.6.1 sửa tương thích Frida trên Google Play:** lớp ghi được gắn bằng Magisk post-fs-data trước khi zygote chạy. App đồng bộ cờ bật/tắt riêng trong userdata và tự reboot thêm một lần khi cài/nâng cấp helper hoặc đổi trạng thái. Mount muộn của 0.6.0 làm spawn timeout dù attach vẫn chạy. Mẫu Java cũng chuyển deoptimization và hook sang main thread để tránh ART abort. Dùng bản 0.6.1 để quản lý bật/tắt lớp ghi sau khi helper này đã được cài.

Từ **0.6.0**, bật **Cho phép ghi /system** cho **Android 12 / 12L / 13 / 14 / 15**, cả **Google Play + Magisk** và **AOSP**. Bật tùy chọn khi máy đã tắt, rồi khởi động. App chuẩn bị root phù hợp và tự kích hoạt lớp ghi. Có thể chọn **Bật / kiểm tra ghi /system** để xác minh lại; chỉ báo thành công sau khi tạo, đọc và xóa tệp thử thật, đồng thời đọc được tệp từ ADB thường ngoài namespace riêng của su.

Trên Google Play, tùy chọn này bật luồng tạo root tự động bằng Magisk nếu chưa có. Khi Magisk hỏi quyền Shell, cấp quyền rồi xác minh UID 0. Dùng **Root shell** để sửa tệp; ADB production vẫn có UID 2000 nên `adb push` thẳng vào `/system` không được cấp quyền ghi. Trên AOSP, dùng **ADB shell** sau khi xác minh UID 0.

Lớp ghi là **OverlayFS** với ảnh ext4 riêng tối đa **512 MB** nằm trong `/data/adb/mandroide-system-rw/overlay-v1.img` của đúng máy ảo. Dung lượng còn dùng được thấp hơn một chút do metadata/journal. Thay đổi được giữ trong dữ liệu máy và áp dụng lại khi tùy chọn đang bật. Tắt tùy chọn rồi khởi động lại để trở về nội dung hệ thống gốc; dữ liệu lớp ghi vẫn được giữ để bật lại. Xóa máy ảo sẽ xóa cả lớp ghi theo userdata.

Đây là lớp ghi được hợp nhất tại `/system`; ảnh hệ thống SDK gốc vẫn chỉ đọc. App không dùng `adb remount` trên production, không tạo bản sao tạm `-writable-system` và không tắt AVB/verity hoặc SELinux. Root vẫn cần thiết để thay tệp do Android kiểm soát. Các đường dẫn riêng như `/vendor`, `/product` và `/apex` không được đổi thành writable bởi tùy chọn này.

Đã kiểm tra thực tế với Android 12 Google Play + Magisk, Android 15 AOSP và cả AOSP/Google Play API 32–34 trong [lượt hồi quy bổ sung](regression-api32-34.md); kiểm thử cấu hình bao phủ API 31–35. [Báo cáo kiểm tra ghi /system](system-write-verification.md) ghi rõ môi trường và giới hạn. [Kiểm tra Frida khi /system bật ghi trên Android 12](frida-after-system-write.md) đã qua spawn, ba lần attach lại cùng PID, attach độc lập và 18 lời gọi Java. Kernel phải có OverlayFS cùng các công cụ filesystem sẵn trong ảnh Android; nếu thiếu, app báo lỗi thay vì báo ghi thành công.

Để chạy lệnh ADB từ Terminal của macOS:

```bash
ADB="$HOME/Library/Application Support/MandroidE/sdk/platform-tools/adb"
# Thay serial bằng giá trị hiển thị trong ứng dụng.
"$ADB" -s emulator-5580 shell id -u
"$ADB" -s emulator-5580 logcat
```

## frida-server

Mở biểu tượng **Frida** hoặc **Công cụ Android**, nhập phiên bản Frida client trên Mac rồi chọn **Cài và chạy frida-server**. **Dò client Mac** thử đọc `frida --version`; để trống sẽ dùng phiên bản client tìm thấy, hoặc release mới nhất nếu chưa có client. Có thể nhập phiên bản cũ như `16.7.19` khi cần khớp môi trường kiểm thử.

App chọn archive ARM64/x86_64 từ release chính thức `frida/frida`, kiểm tra kích thước và SHA-256 khi GitHub công bố, giải nén XZ bằng libarchive có sẵn trong macOS và kiểm tra ELF đúng ABI trước khi đẩy vào Android. Server phải tự báo đúng phiên bản và tiến trình phải có UID 0. Nếu chưa xác minh Magisk su, app yêu cầu quyền Shell trước khi cài/chạy server.

Server dùng chế độ daemon chính thức, chỉ nghe một **cổng loopback riêng trong Android**. MandroidE tạo ADB forward riêng với cổng trống trên Mac. Chọn **Sao chép lệnh kết nối**, ví dụ `frida-ps -H 127.0.0.1:51234`. Cài Frida client riêng trên Mac nếu chưa có; client và server phải cùng phiên bản. App không cài Python/Frida CLI toàn cục.

**Android 12 / API 31:** bản 0.5.1 thêm nút **Dùng Frida 16.7.19 cho Android 12** và **Sao chép mẫu Java**. Cấu hình đã kiểm chứng là client/server 16.7.19, frida-tools 13.7.1 và đặt `Java.deoptimizeEverything()` cùng hook trong `Java.scheduleOnMainThread()` bên trong `Java.perform()`. Đã qua spawn, attach vào ứng dụng đang chạy và ba lần nạp lại hook cùng PID. Deoptimization có thể giảm hiệu năng ứng dụng Android. Frida 17.31.1 chạy được spawn/hook và attach độc lập, nhưng vẫn crash ART trong chu kỳ nạp lại hook trên ảnh API 31 đã kiểm tra; deoptimization với bản 17 này cũng không khắc phục. Không tự đổi phiên bản client trên Mac; chọn đúng cặp phiên bản khi dùng cấu hình tương thích.

**API 32 / Android 12L ARM64:** dùng client/server **17.31.1**, bridge **7.1.0** và **Sao chép mẫu Java API 32**. Mẫu kiểm tra layout ART/offset `0x150`, đồng bộ deoptimization bằng SuspendAll/ResumeAll từ **0.10.4**, rồi đặt hook trên main thread. Giữ shim và hook trong **cùng một agent**; deoptimization có thể giảm hiệu năng đến khi tiến trình Android khởi động lại. **Google Play + Magisk** cần **Tắt Zygisk và khởi động lại** trước khi chạy server; userdata được giữ lại, các module cần Zygisk ngừng hoạt động. Lựa chọn **16.7.19** vẫn có sẵn với Java đi kèm; mẫu khớp phiên bản đang chọn. Mẫu từ chối phiên bản Frida khác chưa được xác minh. Không thay thư viện Frida toàn cục. Xem [bản sửa deoptimization và kiểm chứng mới](frida-api32-deoptimization.md), [offset ART](frida-api32-compatibility.md) và [lịch sử cold spawn](frida-api32-cold-spawn.md).

Bộ [kiểm thử Frida Android 12](../Tests/FridaSmoke/README.md) dùng APK riêng, kiểm tra ba lời gọi Java thực tế mỗi phiên, xác nhận Activity nhận giá trị đã thay và hàm gốc được phục hồi sau detach. [Kết quả và giới hạn](../Tests/FridaSmoke/RESULTS.md) có kèm JSON. Python API của Frida 17 cần bundle `frida-java-bridge`; biến `Java` không tự có như trong CLI REPL.

App chỉ báo đang chạy sau khi daemon đã mở cổng thành công và PID có UID 0. Kiểm tra định kỳ dùng thời điểm sinh tiến trình trong `/proc/<pid>/stat`, không gọi su liên tục. **Dừng Frida** chỉ dừng PID có đường dẫn executable khớp server của phiên này, rồi dọn forward và thư mục server tạm. Thoát app hoặc tắt máy cũng dừng Frida. Server không tự chạy sau reboot. Server khác ở cổng Android 27042 được giữ độc lập; dùng lệnh kết nối `-H` do MandroidE cung cấp để kết nối đúng phiên. Khả năng attach/spawn vẫn phụ thuộc phiên bản Android, Frida và ứng dụng đang kiểm thử.

## Sao lưu, khôi phục và nhân bản (0.8)

Tắt máy ảo, rồi dùng thẻ **Sao lưu và nhân bản**, menu chuột phải trên máy hoặc menu **Android**:

- **Sao lưu máy…** tạo gói `.mandroidebackup` ở vị trí bạn chọn. Gói gồm cấu hình, ứng dụng, tài khoản, dữ liệu Android, khóa mã hóa, SD card nếu có, dữ liệu modem và bản vá Magisk riêng. Lớp ghi `/system` nằm trong userdata nên cũng được giữ. Runtime SDK, cache, snapshot, tệp khóa và nhật ký không được đóng gói.
- **Nhân bản máy…** tạo máy mới có tên bạn đặt, UUID và dữ liệu riêng; bản vá Magisk được gắn lại đúng máy mới. Dữ liệu phía Android, kể cả tài khoản và định danh Android, được sao chép theo máy gốc. Đây không phải thao tác tạo tài khoản hoặc danh tính Android mới.
- **Khôi phục bản sao lưu…** trong thanh bên dùng được cả khi danh sách máy trống. Xem thông tin bản sao lưu rồi đặt tên để tạo máy mới. Có thể bật **Thay dữ liệu máy đang chọn** nếu cùng phiên bản Android và loại ảnh; app yêu cầu xác nhận trước khi thay dữ liệu máy đó. Bản sao lưu và các máy khác được giữ nguyên. Nhấp đúp gói sao lưu cũng mở màn hình khôi phục.

Gói sao lưu không mã hóa; dữ liệu tài khoản trong máy được giữ nguyên nên cần lưu gói ở nơi riêng. Các ảnh QCOW2 được hợp nhất thành ảnh raw độc lập, không phụ thuộc tệp nền của máy gốc. Ảnh raw dùng sparse file khi filesystem hỗ trợ; dung lượng logic hiển thị có thể lớn hơn dung lượng thực dùng trên đĩa.

Khôi phục yêu cầu đúng kiến trúc CPU và đúng revision/checksum system image đã cài khi sao lưu. Bản này không tự tải runtime lịch sử từ gói sao lưu. Từng tệp được kiểm tra kích thước và SHA-256 trong khi sao chép vào staging; chỉ sau khi xác minh mới commit cấu hình, dữ liệu và danh sách máy bằng nhật ký phục hồi sau crash. Hủy thao tác hoặc gói hỏng không thay máy hiện có. Không ghi đè gói sao lưu đã tồn tại; chọn tên mới. Nếu app crash trong lúc xuất gói, có thể còn thư mục ẩn `.UUID.mandroidebackup.partial` cạnh nơi lưu; gói hoàn chỉnh chỉ xuất hiện sau khi xuất xong.

Bản 0.10 xuất định dạng sao lưu **3**, giữ cấu hình phần cứng, phím và camera FPS; vẫn khôi phục được định dạng 1 từ bản 0.8 và định dạng 2 từ bản 0.9. Bản cũ sẽ từ chối định dạng mới hơn khả năng hỗ trợ.

Xem [thiết kế và kiểm tra sao lưu](device-archives.md).

## Xóa máy ảo

Chọn **Xóa máy…** trong thẻ máy, menu chuột phải ở danh sách máy hoặc **Xóa máy ảo và dữ liệu…** trong công cụ. Hộp xác nhận liệt kê dữ liệu sẽ xóa. Sau khi xác nhận, app dừng Frida, màn hình và emulator nếu đó là máy đang chạy; xóa AVD/config, APK/tài khoản/dữ liệu trong máy, ramdisk và receipt Magisk riêng cùng nhật ký mang UUID máy. Runtime, công cụ và cache tải dùng chung được giữ lại. Xóa máy cuối cùng để lại danh sách trống, không tự tạo lại hồ sơ mặc định.

Thao tác xóa ghi nhật ký giao dịch trước khi đưa dữ liệu riêng vào vùng sao lưu rồi lưu danh sách mới. Nếu lỗi hoặc app bị đóng đột ngột trước khi commit, lần mở tiếp theo khôi phục cả dữ liệu và danh sách máy. Sau commit, lần mở tiếp theo chỉ dọn phần sao lưu còn lại. Không đi theo symlink trong đường dẫn giao dịch.

## Dữ liệu và cài đặt runtime

Tất cả dữ liệu riêng của ứng dụng nằm ở:

```text
~/Library/Application Support/MandroidE/
├── sdk/                   # Emulator, ADB và system image
├── avd/                   # Cấu hình và dữ liệu từng máy ảo
├── logs/                  # Nhật ký emulator và script mở shell
├── magisk/                # Ramdisk đã vá và receipt riêng theo UUID máy
├── tools/                 # Magisk, scrcpy-server và cache Frida
├── .downloads/            # Runtime tải dở và metadata để tải tiếp
├── .transactions/         # Nhật ký và bản sao phục hồi các thao tác đang commit
├── .staging/              # Tệp giải nén/vá tạm, dọn sau khi phục hồi
├── devices.json           # Hồ sơ thiết bị
├── runtime-receipt.json   # Runtime AOSP và điều khoản đã chấp nhận
├── runtime-receipt-google-play.json # Runtime Google Play API 35 và điều khoản
└── runtime-receipt-31-google_apis_playstore.json # Ví dụ runtime Android 12
```

Ứng dụng không đọc/sửa AVD của Android Studio và không gọi `adb kill-server`. Dùng ADB server mặc định trên máy, mọi lệnh thiết bị đều có `-s <serial>`. Khi tắt, chỉ quản lý tiến trình emulator do phiên này khởi động.

Android 12/12L tự thêm `-feature -Vulkan` và tắt **microphone đầu vào** (`hw.audioInput=no`) khi khởi động. Ảnh ARM cũ với emulator mới bị treo khi bật microphone trên Mac kiểm thử; âm thanh đầu ra vẫn được cấu hình bật, không thêm `-no-audio`. Tăng tốc CPU bằng Hypervisor.Framework vẫn được dùng. Lựa chọn đồ họa phần mềm vẫn có thể bật riêng khi cần.

Installer chọn đúng kiến trúc CPU và kênh stable, kiểm tra kích thước và checksum Google công bố, giải nén vào staging rồi chuyển các thành phần hoàn chỉnh sang SDK. Emulator và ADB được dùng chung; cài Google Play giữ ảnh AOSP, hồ sơ và dữ liệu các máy cũ. Phải tắt máy ảo đang chạy trong ứng dụng trước khi cài thêm runtime.

**Tải tiếp runtime:** mất mạng sẽ tự thử lại tối đa ba lần với khoảng chờ 1/2/4 giây. Phần tải dở vẫn được giữ khi hết lượt thử, khi chọn Hủy hoặc khi app bị crash. Khi có mạng, chọn **Thiết lập Android** lại, hoặc khởi động lại luồng tạo máy, để tiếp tục cùng archive. Cache được phân biệt bằng URL, kích thước và checksum; nếu Google đổi metadata, gói mới được tải riêng. HTTP Range/If-Range chỉ nối đúng phần còn lại; nếu máy chủ trả toàn bộ tệp, app tải lại từ đầu thay vì nối sai. Tệp đủ kích thước vẫn phải qua checksum trước khi giải nén. Cache của kế hoạch được dọn sau khi cài thành công. Tiến độ tính theo dung lượng từng gói và hiển thị số byte đã tải.

**Phục hồi sau crash:** cài runtime, lưu ramdisk Magisk và xóa máy đều ghi kế hoạch giao dịch trước khi thay đổi tệp. Khi mở app, giao dịch chưa commit được rollback; giao dịch đã commit giữ kết quả mới và dọn bản sao. Bước phục hồi hoàn tất trước khi đọc danh sách máy hoặc xác định runtime sẵn sàng. Nếu nhật ký hỏng hoặc phục hồi gặp lỗi I/O, app giữ dữ liệu, báo đường dẫn và chặn thao tác thay đổi dữ liệu cho đến khi khắc phục rồi mở lại. Một thư mục dữ liệu chỉ được một phiên app sử dụng. Các thư mục `.install-*`, `.magisk-install-*` hoặc `.delete-*` từ bản cũ không có nhật ký được giữ nguyên để xử lý thủ công. Cơ chế này phục hồi giao dịch tệp, không tự nối lại máy ảo đã chạy trước khi app crash và không cam kết phục hồi khi ổ đĩa hỏng.

[Chi tiết thiết kế và kiểm thử phục hồi/tải tiếp](crash-recovery-downloads.md).

