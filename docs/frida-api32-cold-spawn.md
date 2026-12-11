# Crash spawn đầu Google Play API 32 — 11/12/2026

**Cập nhật 0.10.4:** xem [sửa deoptimization Frida 17](frida-api32-deoptimization.md). Kết quả và lựa chọn 16.7.19 dưới đây là lịch sử của 0.10.3; cấu hình tắt Zygisk vẫn được giữ.

**Kết quả cuối:** cấu hình Frida 16.7.19 + Zygisk tắt qua **18 cold boot**, **90 spawn**, **36 attach lại** và **378 callback Java**, không có native crash. Kiểm chứng UI thêm ba spawn, hai attach lại và 15 callback. **155 test Swift + 3 test Python** qua; **542/542 tệp thư viện gốc** giữ nguyên SHA-256, kích thước và mtime. Các thất bại Frida 17 và timeout trước sửa được giữ riêng.

MandroidE 0.10.3 (build 15) bổ sung cấu hình tương thích có chủ đích cho Google Play API 32 ARM64: **tắt Zygisk và khởi động nguội lại máy đang chọn**, rồi dùng client/server Frida 16.7.19 cùng mẫu Java API 32. Java có sẵn trong runtime Frida 16; shim vẫn kiểm tra layout native trước khi deoptimize. Offset ART `0x150` / 336 của bản 0.10.2 được giữ nguyên. Đây là cách tránh xung đột Zygisk/ART trên ảnh đã kiểm chứng; không vá binary ART hoặc mã upstream Magisk.

## Điều tra và đối chứng

Bộ thử cũ kiểm tra hook của APK nhưng chưa kiểm tra log crash của toàn Android. Lượt mới cho thấy **5/12 cold boot trước sửa có tổng 8 native crash**, dù cả 78 spawn của fixture đều qua. Vì vậy, hook thành công chưa chứng minh môi trường Android ổn định. [Đối chiếu baseline](regression-evidence/frida-api32-coldspawn-2026-12-11/baseline-audit.json).

Crash điển hình là SIGSEGV ở `art::FaultManager::HandleFault+68`, fault address `0xd`, trong lúc tạo tiến trình/khởi tạo thread ART. Có lượt lỗi ngay trước khi client nhận sự kiện Java. Tombstone có thể còn cmdline Gboard hoặc `<pre-initialized>`; `/proc` và UID của lượt được đo xác nhận đây có thể là tên kế thừa trước specialize. Sau resume, driver yêu cầu `pidof app.mandroide.fridaprobe` khớp PID Frida. Không suy từ cmdline sớm rằng Frida đã chọn nhầm ứng dụng.

Các đối chứng dùng cùng AVD và userdata thử, boot ID mới, không snapshot:

| Cấu hình | Kết quả |
|---|---|
| Magisk 26.4, không chạy Frida | 1/3 lượt có cùng crash ART; Frida và shim không phải điều kiện cần để tái hiện |
| Ramdisk gốc, không Magisk/Frida | 9 lượt, mỗi lượt 12 lần mở fixture bình thường, không thấy native crash |
| Magisk 30.6 | Fixture qua nhưng vẫn có native crash ART; không đưa nâng cấp này vào app |
| Một vCPU | Fixture thất bại; có crash ART và các EGL abort; không áp dụng thay đổi CPU |
| Emulator 36.2.12 chính thức | Fixture qua nhưng vẫn có hai native crash; không hạ phiên bản backend |

Bằng chứng: [không Frida](regression-evidence/frida-api32-coldspawn-2026-12-11/control-no-frida.json), [crash](regression-evidence/frida-api32-coldspawn-2026-12-11/control-no-frida-02-crash.txt), [stock](regression-evidence/frida-api32-coldspawn-2026-12-11/control-stock.json), [stock bổ sung](regression-evidence/frida-api32-coldspawn-2026-12-11/control-stock-extended.json), [Magisk 30.6](regression-evidence/frida-api32-coldspawn-2026-12-11/magisk30-batch-01.json), [CPU](regression-evidence/frida-api32-coldspawn-2026-12-11/cpu1-batch-01.json), [emulator cũ](regression-evidence/frida-api32-coldspawn-2026-12-11/emulator36-batch-01.json).

## Zygisk mặc định và bản sửa

Trong [mã Magisk 26.4 chính thức](https://raw.githubusercontent.com/topjohnwu/Magisk/v26.4/native/src/core/db.cpp), constructor `db_settings` lấy mặc định Zygisk từ `is_emulator()`. Khi database chưa có khóa `zygisk`, daemon trên emulator có thể bật Zygisk. Do đó, database không có khóa này **không có nghĩa Zygisk đã tắt**. Không thấy tên Zygisk trong `/proc/maps` cũng không đủ để kết luận trạng thái.

Thử nghiệm đặt rõ `zygisk=0`, giữ ramdisk Magisk 26.4, emulator 37.3.10 và userdata cũ của máy thử, sau đó cold boot lại. [Cấu hình thử](regression-evidence/frida-api32-coldspawn-2026-12-11/disable-zygisk-trial.txt). Dữ liệu đối chứng khoanh vùng xung đột Zygisk/ART của cấu hình này; chưa xác định instruction upstream gây race để đưa ra bản vá Magisk.

Trong **Công cụ → Frida**, Google Play API 32 ARM64 có nút **Tắt Zygisk và khởi động lại**. Thao tác xác minh root, dừng Frida của phiên hiện tại, chỉ đặt khóa `zygisk=0`, dừng màn hình và VM đang chọn, rồi khởi động nguội lại cùng hồ sơ. App xác minh lại root và cấu hình trước khi báo sẵn sàng. Hồ sơ, userdata, APK, grants và module được giữ lại. **Module cần Zygisk sẽ ngừng hoạt động**; có thể bật lại Zygisk trong Magisk rồi khởi động lại khi cần dùng chúng.

App không tự đổi thiết lập này khi mở thư viện hoặc khi chọn phiên bản Frida. Trước khi chạy server trên cấu hình bị ảnh hưởng, app từ chối trạng thái mặc định, bật, kết quả database không nhận diện hoặc thay đổi đang chờ restart. Nếu đổi Zygisk trực tiếp ngoài app, cần khởi động nguội lại trước khi chạy Frida. Các ảnh AOSP, API khác và Intel không áp dụng quy tắc mới.

Source: [cấu hình và parser](../Sources/MandroidCore/Root/FridaAPI32Compatibility.swift), [vòng đời VM](../Sources/MandroidCore/Sessions/EmulatorSession.swift), [thao tác giao diện](../Sources/MandroidE/Features/Tools/AppModel+Tools.swift). Không thay ART shim, USAP, SELinux, CPU mặc định hoặc nguồn SDK.

## Crash deoptimization riêng của Frida 17

Với Zygisk tắt và Frida 17.31.1 / bridge 7.1.0, sáu cold boot qua nhưng lượt thứ bảy thất bại ở spawn thứ năm. ART báo `cur_depth_ != num_frames_` trong `Instrumentation::DeoptimizeEverything`. Đây là chữ ký khác với lỗi `FaultManager + 0xd` ban đầu. Thử chuyển deoptimization sang thread Frida, kể cả sau một lượt đồng bộ main loop, vẫn abort ngay trong cold boot đầu. Các thử nghiệm thread này không được đưa vào app. [Frida 17 trên main](regression-evidence/frida-api32-coldspawn-2026-12-11/frida17-main/summary.json), [crash deoptimization](regression-evidence/frida-api32-coldspawn-2026-12-11/frida17-main/crash.txt), [worker trực tiếp](regression-evidence/frida-api32-coldspawn-2026-12-11/zygisk-off-worker-stock/summary.json), [worker sau main-loop barrier](regression-evidence/frida-api32-coldspawn-2026-12-11/zygisk-off-barrier-stock/summary.json).

Cấu hình Google Play được kiểm tra tiếp với Frida 16.7.19, Java bridge đi kèm, cùng shim offset 336 và deoptimization trên main thread. App chỉ thay phiên bản khi người dùng chọn nút tương ứng; không cài hoặc thay client Python/Frida toàn cục. AOSP giữ hướng dẫn 17.31.1 trước đó.

## Kiểm thử khởi động nguội

Ma trận và số lượt thực tế nằm trong [summary JSON](regression-evidence/frida-api32-coldspawn-2026-12-11/summary.json). Mỗi lượt phải có boot ID mới, SELinux Enforcing, marker userdata còn nguyên, năm spawn mới với PID khác nhau, hai attach lại cùng PID, hook Java nhận ba callback, Activity nhận giá trị thay thế và hàm gốc được phục hồi sau detach. Bất kỳ native Fatal signal nào trong log crash Android, kể cả tiến trình nền, đều làm lượt thất bại.

| Ma trận cuối | Cold boot | Spawn | Attach lại | Callback Java | Native crash |
|---|---:|---:|---:|---:|---:|
| Hệ thống gốc | 12 | 60 | 24 | 252 | 0 |
| Bật ghi `/system` | 6 | 30 | 12 | 126 | 0 |
| Tổng | 18 | 90 | 36 | 378 | 0 |

Hai chế độ được kiểm tra riêng: [hệ thống gốc](regression-evidence/frida-api32-coldspawn-2026-12-11/stock/summary.json) và [bật ghi /system](regression-evidence/frida-api32-coldspawn-2026-12-11/writable/summary.json). Không xóa log crash để làm sạch kết quả. Mỗi lượt dừng đúng probe và kiểm tra forward của serial thử đã được dọn.

Môi trường: emulator 37.3.10, platform-tools 37.0.3, Magisk core 26.4, Google Play API 32 ARM64 r4, fingerprint `SE1B.240122.005/11418786`, ART build ID `2b417e2566f5eb686666666b6ee952ea`, Frida client/server 16.7.19 với Java đi kèm. APK manager Magisk trong máy thử là 30.6, còn lại từ đối chứng nâng cấp; ramdisk/core đã trả về 26.4 trước ma trận cuối. App giữ quy tắc chọn Magisk 26.4 cho API 32. [Metadata runtime](regression-evidence/frida-api32-coldspawn-2026-12-11/runtime-packages.json), [metadata UI/Magisk](regression-evidence/frida-api32-coldspawn-2026-12-11/ui-verification.json). Kết quả chỉ áp dụng cho fixture và cấu hình này, không bảo đảm cho mọi APK, ROM hoặc bản/module Magisk.

## Khởi động với cache đã xác minh

Trong chuỗi bật ghi `/system`, lượt thứ năm dừng trước spawn vì truy vấn GitHub hết thời gian dù server đã có trong cache. Lượt này vẫn là thất bại, không tính là đạt hoặc native crash của fixture. Bản sửa cho phiên bản được chọn rõ ràng kiểm tra receipt, phiên bản, ABI, SHA-256 và header ELF rồi dùng cache hợp lệ trước khi truy vấn mạng. Cache thiếu hoặc hỏng vẫn đi qua tải/xác minh từ release chính thức; yêu cầu bản mới nhất vẫn cần mạng. Bộ test mới kiểm tra các trường hợp cache bị sửa, sai ABI/phiên bản/ELF và checksum không hợp lệ. [Lượt timeout được giữ nguyên](regression-evidence/frida-api32-coldspawn-2026-12-11/writable-network-failure/summary.json), [log](regression-evidence/frida-api32-coldspawn-2026-12-11/writable-network-failure/server.log).

## Bộ kiểm thử và chạy lại

Toàn bộ 141 Core + 14 feature test Swift qua. Test mới phân biệt khóa vắng mặt với giá trị 0, từ chối phản hồi database không hợp lệ, giới hạn nền tảng và chạy SQL trên database thử để kiểm tra tính idempotent, giữ thiết lập khác và root grants. Ba test Python bảo đảm crash tiến trình nền không bị kết quả hook thành công che khuất. [Log Swift](regression-evidence/frida-api32-coldspawn-2026-12-11/swift-tests.log).

Driver [test-frida-cold-start.py](../scripts/test-frida-cold-start.py) chỉ nhận thư viện có marker disposable và đúng một hồ sơ Regression Google Play API 32. Nó từ chối thư viện MandroidE gốc, giữ data lock và kiểm tra Python venv/phiên bản trước khi boot. Driver cấp thấp có timeline thụ động, `--spawn-cycles`, `--diagnostics` và tùy chọn đọc `/proc` gây thay đổi timing. Hướng dẫn và lệnh chạy lại nằm trong [FridaSmoke](../Tests/FridaSmoke/README.md#khởi-động-nguội-google-play-api-32).

## Giao diện và bảo toàn cấu hình

Thao tác tương thích chỉ cập nhật khóa Zygisk khi người dùng chọn nút, rồi khởi động nguội lại máy đang chọn. Cờ yêu cầu restart được đặt trước khi gửi SQL: nếu ADB mất phản hồi sau khi cập nhật đã commit, app vẫn chặn Frida cho đến khi khởi động lại. Không đổi phiên bản client/server hoặc thiết lập Zygisk toàn bộ thư viện khi mở app.

Đã thao tác trên bản app ứng viên có bundle ID và data root riêng. Đặt cấu hình Zygisk chờ bằng 1 trên máy đang boot với Zygisk tắt để kiểm tra guard; app chặn chạy Frida và hiển thị hướng dẫn đúng. Sau khi chọn nút sửa, boot ID thay đổi, key trở về 0, các settings khác và toàn bộ root grants khớp snapshot trước thử. Marker userdata, root UID 0, SELinux Enforcing và OverlayFS được giữ nguyên. Đây là kiểm tra cấu hình chờ; không tính là một lượt ổn định với Zygisk đang bật.

Sau restart, chọn cặp 16.7.19 và sao chép mẫu Java API 32 từ UI có notice thành công; resource đóng gói khớp source. Server do UI khởi động qua thêm ba spawn và hai attach/hook/detach, 15 callback, không có native crash. Dừng Frida xóa đúng cổng/server, giữ forward scrcpy và hình ảnh hoạt động; dừng VM sau đó dọn hết forward. [Kiểm chứng UI](regression-evidence/frida-api32-coldspawn-2026-12-11/ui-verification.json), [fixture](regression-evidence/frida-api32-coldspawn-2026-12-11/ui-client.json), [log crash sau cùng](regression-evidence/frida-api32-coldspawn-2026-12-11/ui-final-crash.txt).

## Build và dữ liệu

App local **0.10.3 (build 15)** ở `dist/MandroidE.app`, bản trước ở `dist/MandroidE-before-coldspawn-20261211.app`. Bundle được thay bằng rename sau khi các ma trận và UI đạt; không ghi đè executable đang chạy. Chữ ký ad-hoc qua `codesign --verify --strict` sau rename; hash resource khớp source. [Build](regression-evidence/frida-api32-coldspawn-2026-12-11/build.json), [log](regression-evidence/frida-api32-coldspawn-2026-12-11/release-build.log).

Đối chiếu cuối xác nhận **542/542 tệp thư viện thật giữ nguyên SHA-256, kích thước và mtime**, không thêm/mất tệp. Không khởi động hoặc thay thiết lập thư viện thật. Đã dừng VM và app kiểm thử riêng, dọn forward; giữ AVD, userdata, SDK và bằng chứng của máy thử để có thể xem lại. [Preservation](regression-evidence/frida-api32-coldspawn-2026-12-11/preservation.json), [cleanup](regression-evidence/frida-api32-coldspawn-2026-12-11/cleanup.json). Manifest chứa đường dẫn/hash dữ liệu gốc chỉ nằm trong `.research/`, không đưa vào bằng chứng công khai.
