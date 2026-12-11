# Frida Java API 32 ARM64 — 11/12/2026

**Cập nhật 0.10.4:** [bản sửa deoptimization Frida 17](frida-api32-deoptimization.md) bổ sung đồng bộ SuspendAll/ResumeAll, tách khỏi [lỗi Zygisk/cold spawn](frida-api32-cold-spawn.md). Báo cáo dưới đây giữ nguyên kết quả lịch sử của 0.10.2; dùng hướng dẫn và phạm vi kiểm chứng trong báo cáo mới.

Đã xác minh offset `Instrumentation::deoptimization_enabled_` là **`0x150` / 336 byte** trên hai ảnh API 32 AOSP và Google Play, bổ sung shim có kiểm tra layout, và đóng gói **MandroidE 0.10.2 (build 14)**. Bốn cấu hình cuối qua spawn, 10 vòng attach/hook/detach cùng PID và ba attach độc lập: **56 phiên hook, 168 callback Java**. **148 test Swift** đều qua. [Tổng hợp JSON](regression-evidence/frida-api32-2026-12-11/summary.json).

Một lỗi native ở lần spawn đầu trên Google Play được giữ nguyên là thất bại. Ba lần spawn mới tiếp theo, CLI và ba lượt khởi động nguội bổ sung đều qua; chưa xác định được nguyên nhân lỗi đầu nên không coi nó đã được sửa. Smoke giao diện release mới chưa hoàn tất vì công cụ computer use hết phiên khi chọn app kiểm chứng; không tính bước này là đạt.

## Cách dùng bản sửa

Trong công cụ Frida của máy **Android 12L / API 32 ARM64**, chọn **Dùng Frida 17.31.1**, dùng client Mac cùng phiên bản rồi chọn **Sao chép mẫu Java API 32**. Dán toàn bộ mẫu và đặt hook trong vị trí được đánh dấu. Shim và hook phải ở **cùng một agent**. Các lựa chọn được áp dụng khi người dùng chọn; app không thay phiên bản Frida hay thư viện Python/npm toàn cục.

CLI Frida có biến `Java` sẵn. Với Python API của Frida 17, cần bundle `import Java from 'frida-java-bridge'` bằng Frida Compiler. Cấu hình kiểm chứng là client/server **17.31.1**, bridge **7.1.0**, CLI **frida-tools 14.13.2**. Không áp dụng mẫu API 32 cho API 31 hoặc kiến trúc khác.

Mẫu đặt `MandroidEApi32.install(Java)`, `Java.deoptimizeEverything()` và hook bên trong `Java.scheduleOnMainThread()`, được gọi từ `Java.perform()`. Deoptimization ảnh hưởng hiệu năng trong tiến trình Android được attach và có thể còn hiệu lực sau unload/detach, đến khi tiến trình khởi động lại. Kiểm thử chứng minh hàm Java gốc được phục hồi sau detach; không đồng nhất việc phục hồi hook với phục hồi trạng thái tối ưu hóa của ART.

## Nguyên nhân và cách kiểm tra offset

Bridge 7.1.0 trong package lock có bảng `_getArtInstrumentationSpec()` đến API 31, thiếu mục API 32. Gọi deoptimization với bridge gốc trên cả hai ảnh trả `Unable to determine Instrumentation field offsets`. Đây là các đối chứng riêng, chạy tuần tự: [AOSP](regression-evidence/frida-api32-2026-12-11/aosp-original-deopt-negative.json), [Google Play](regression-evidence/frida-api32-2026-12-11/play-original-deopt-negative.json).

Không suy ra offset chỉ từ bảng API 31. Đã attach APK thử, đọc hàm native `art::Instrumentation::EnableDeoptimization` trong `/apex/com.android.art/lib64/libart.so` và disassemble đến `ret` đầu tiên, 92 instruction trên mỗi ảnh:

| Ảnh | Offset hàm trong module | Lệnh đọc cờ | Lệnh ghi cờ |
|---|---|---|---|
| AOSP API 32 r2 | `0x53894c` | `0x5389ec: ldrb w8, [x22, #0x150]` | `0x5389f8: strb w8, [x22, #0x150]` |
| Google Play API 32 r4 | `0x538964` | `0x538a04: ldrb w8, [x22, #0x150]` | `0x538a10: strb w8, [x22, #0x150]` |

Trong cả hai hàm, `mov x22, x0` giữ con trỏ Instrumentation. Bằng chứng đầy đủ: [disassembly AOSP](regression-evidence/frida-api32-2026-12-11/art-offset-aosp32.json), [disassembly Google Play](regression-evidence/frida-api32-2026-12-11/art-offset-play32.json). Giá trị `api: "12"` trong payload gốc là `Java.androidVersion`; SDK 32 được ADB kiểm tra riêng trước mỗi lượt client.

Tên trường và ngữ nghĩa enable/deoptimize được đối chiếu với mã ART [Android 12L instrumentation.h](https://android.googlesource.com/platform/art/+/android-12.1.0_r1/runtime/instrumentation.h). Giá trị 336 ở đây được chứng minh bằng binary đang chạy, không coi offset C++ là ABI ổn định giữa các bản Android.

## Phạm vi shim

[Source shim](../Sources/MandroidE/Resources/Frida/api32-compat.js) được đóng gói cùng app và dùng trực tiếp trong driver kiểm thử. Shim chỉ sửa wrapper `Java.deoptimizeEverything()` trong agent hiện tại. Trước khi cài, nó yêu cầu SDK 32, ARM64, con trỏ 8 byte, native interface phù hợp, con trỏ hàm thuộc `libart.so`, instruction đọc/ghi byte ở 336 qua alias của `x0`, kết thúc trong phạm vi quét có giới hạn và cờ hiện tại bằng 0 hoặc 1. Alias bị loại khi register bị ghi hoặc bị clobber qua lời gọi native. Layout không nhận diện phải báo lỗi trước khi thay API.

Wrapper vẫn gọi luồng gốc của bridge để giữ `withRunnableArtThread()`, VM và các khóa ART. Bên trong lời gọi đó, nó kiểm tra lại cờ, gọi native `EnableDeoptimization` nếu chưa bật, rồi gọi native `DeoptimizeEverything`. Native API được phục hồi trong `finally`, kể cả khi có exception. Không ghi thẳng byte vào đối tượng ART và không vá file `libart.so`.

Các test JavaScriptCore kiểm tra khóa bridge, tính idempotent, phục hồi API sau exception, kiểm tra lại cờ ở mỗi lần gọi, bỏ qua runtime khác và từ chối layout/kiến trúc/con trỏ/module/cờ chưa xác minh. Mẫu Java được chạy trong harness để kiểm tra kết nối giữa resource và đoạn khởi tạo. Source: [FridaAPI32Tests.swift](../Tests/MandroidEFeatureTests/FridaAPI32Tests.swift).

## Ma trận thực tế

Hai AVD mới dùng data root riêng trên cùng Mac Apple Silicon; không dùng userdata, tài khoản hoặc SDK gốc. AOSP r2 dùng ADB root; Google Play r4 dùng Magisk **26.4**, adbd vẫn UID 2000 và su UID 0. Emulator **37.3.10.0**, platform-tools **37.0.3**. SDK images được tải mới bằng RuntimeInstaller từ Google; license được đối chiếu với nội dung đã chấp nhận từ trước. [Revision, URL và checksum](regression-evidence/frida-api32-2026-12-11/runtime-packages.json).

| Cấu hình | Spawn + 10 attach lại cùng PID | Ba attach vào tiến trình mới | Callback đã xác minh |
|---|---|---|---|
| AOSP · hệ thống gốc | [Qua](regression-evidence/frida-api32-2026-12-11/aosp-stock-cycles.json) | [Qua](regression-evidence/frida-api32-2026-12-11/aosp-stock-fresh.json) | 42 |
| Google Play · hệ thống gốc | [Qua sau lần lỗi đầu](regression-evidence/frida-api32-2026-12-11/play-stock-cycles-retry.json) | [Qua](regression-evidence/frida-api32-2026-12-11/play-stock-fresh.json) | 42 |
| AOSP · bật ghi `/system` | [Qua](regression-evidence/frida-api32-2026-12-11/aosp-writable-cycles.json) | [Qua](regression-evidence/frida-api32-2026-12-11/aosp-writable-fresh.json) | 42 |
| Google Play · bật ghi `/system` | [Qua](regression-evidence/frida-api32-2026-12-11/play-writable-cycles.json) | [Qua](regression-evidence/frida-api32-2026-12-11/play-writable-fresh.json) | 42 |

Mỗi phiên nhận đúng baseline `original:control`, ba callback có token riêng, lời gọi gốc trả đúng giá trị, Activity thực sự nhận kết quả `hooked:<token>`, và sau unload/detach Activity cùng PID tiếp tục nhận `original:<token>`. Shim phải báo đã áp dụng layout ARM64 API 32, offset 336 ở mỗi phiên. Kết quả không chỉ dựa vào trạng thái server UID 0 hoặc RPC.

Ngoài ma trận chính, mỗi ảnh stock có hai lần spawn mới thành công; CLI đọc shim từ app đã đóng gói và nhận ba callback trên [AOSP](regression-evidence/frida-api32-2026-12-11/aosp-cli-template.log) và [Google Play](regression-evidence/frida-api32-2026-12-11/play-cli-template.log). Ba lần khởi động nguội Google Play tiếp theo đều qua spawn, hook và hai vòng attach lại; mỗi lượt kết thúc server exit 0, forward trống và SELinux `Enforcing`. [Cold boots](regression-evidence/frida-api32-2026-12-11/cold-boots.json).

## Lỗi ban đầu và giới hạn

[Lần spawn Google Play đầu](regression-evidence/frida-api32-2026-12-11/play-stock-cycles.json) kết thúc bằng `TransportError` trước khi nhận sự kiện Java hoặc shim. [Crash log](regression-evidence/frida-api32-2026-12-11/play-initial-native-crash.txt) có SIGSEGV ở Signal Catcher / `art::FaultManager::HandleFault`. Chưa có bằng chứng quy lỗi này cho offset 336; không tính lượt lỗi là đạt hoặc tuyên bố shim sửa nó. Những lượt bổ sung ở trên không tái hiện lỗi.

Chỉ xác minh hai ảnh ARM64, bridge 7.1.0 và cặp client/server đã nêu. Không suy rộng thành bảo đảm cho mọi APK, ROM, bản Frida, Intel hoặc ARM32. Không hạ SELinux hay thay cấu hình USAP để đạt kết quả.

## Build và dữ liệu

Toàn bộ **134 Core + 14 feature test** qua, gồm 6 test mới của shim với các trường hợp tham số. [Log Swift](regression-evidence/frida-api32-2026-12-11/swift-tests.log). Python drivers qua `py_compile`; wrapper journey tự thêm shim/deoptimization cho đúng API 32 / 17.31.1, giữ cấu hình các API khác.

App local ở `dist/MandroidE.app`, bản trước ở `dist/MandroidE-before-frida32-20261211.app`. Bundle được thay bằng rename, không ghi đè executable đang được tiến trình cũ sử dụng. Không gửi lệnh dừng app người dùng; mở lại app để nhận công cụ mới. Bản release qua `codesign --verify --strict`; Foundation tìm được resource shim trong bundle và SHA-256 trùng source. Chữ ký vẫn là ad-hoc. [Build](regression-evidence/frida-api32-2026-12-11/build.json), [log](regression-evidence/frida-api32-2026-12-11/release-build.log).

Smoke native UI mới bị hết phiên ở bước chọn app có bundle ID/data root riêng. Chưa thao tác sao chép mẫu trên UI mới; không ghi nhận thành công cho giao diện hoặc clipboard từ lượt này. Các test resource/template và CLI ở trên đã qua độc lập.

Đối chiếu cuối xác nhận **542/542 tệp thư viện hiện có giữ nguyên SHA-256, kích thước và mtime**, không thêm hoặc mất tệp. Đã dừng các phiên thử, xác nhận ADB/forward trống và dọn AVD cùng hai system image tải mới trong đúng root disposable. Giữ log, JSON, SDK tools/licenses và cache công cụ. [Preservation](regression-evidence/frida-api32-2026-12-11/preservation.json), [cleanup](regression-evidence/frida-api32-2026-12-11/cleanup.json). Hash/đường dẫn thư viện gốc đầy đủ được giữ riêng trong `.research/`, không đưa dữ liệu người dùng vào bằng chứng công khai.

## Chạy lại

Chuẩn bị một AVD disposable API 32 có root, hoàn tất Magisk/Shell trên chính máy thử nếu dùng Google Play. Khởi động server 17.31.1 và lấy serial/cổng hiện tại từ app. Build APK/agent bằng `bash scripts/build-frida-smoke.sh`; package lock pin bridge 7.1.0. Ví dụ với các giá trị phải thay bằng phiên thử của bạn:

```bash
.research/frida-venv/bin/python scripts/test-frida-android12.py \
  --adb /absolute/disposable/sdk/platform-tools/adb \
  --serial emulator-NNNN --avd mandroide_UUID_WITHOUT_DASHES \
  --host 127.0.0.1:PORT --server-version 17.31.1 --api 32 \
  --api32-compat --deoptimize --main-thread --attach-cycles 10 \
  --out .research/frida-smoke/api32-cycles.json
```

Chạy lượt riêng với `--attach-only --fresh-attach --attach-cycles 3` để kiểm tra ba tiến trình mới. Giữ đúng ràng buộc AVD; driver chỉ cài/force-stop APK `app.mandroide.fridaprobe`. Không dùng serial hoặc root của thư viện thật để chạy bộ thử.
