# Deoptimization Frida 17 trên Google Play API 32 — 11/12/2026

**MandroidE 0.10.4 (build 16) đã được cập nhật ở `dist/MandroidE.app`.** Bản sửa native qua 20 cold boot, 100 spawn, 40 attach lại và 420 callback Java, không native crash; 157 test Swift và ba test Python qua. **542/542 tệp thư viện gốc không đổi.** Người dùng xác nhận đã chủ động xóa AVD thử sau ma trận native; máy được giữ ở trạng thái đã xóa. UI đã kiểm tra chọn phiên bản và thông báo sao chép; luồng server/VM qua UI chưa được chạy lại.

## Nguyên nhân và đối chứng

Crash deoptimization được tách khỏi lỗi Zygisk ở [lượt trước](frida-api32-cold-spawn.md). Zygisk vẫn tắt rõ ràng và máy được khởi động nguội; offset Instrumentation vẫn là **336 / `0x150`**, đã xác minh bằng disassembly.

Trong [ART Android 12L, instrumentation.cc](https://android.googlesource.com/platform/art/+/android-12.1.0_r1/runtime/instrumentation.cc), `UpdateStubs` yêu cầu giữ mutator lock độc quyền trước khi thay instrumentation và duyệt stack của các thread. [ThreadList::SuspendAll/ResumeAll](https://android.googlesource.com/platform/art/+/android-12.1.0_r1/runtime/thread_list.cc) cung cấp khoảng dừng và quyền sở hữu đó. Bridge **7.1.0** gọi deoptimization từ `withRunnableArtThread`, nhưng nhánh API ≥30 không bao bọc native instrumentation bằng cặp suspend/resume. Bridge đã dùng cặp này bên trong cùng cơ chế chuyển trạng thái thread khi liệt kê class loader. [Phân tích và hash source](regression-evidence/frida-api32-deopt-2026-12-11/art-lock-analysis.json).

Fixture bổ sung hai thread Java thuần, liên tục thay đổi độ sâu stack. Chúng được khởi động **trước deoptimization**, không gọi callback JavaScript. Với shim cũ, cold boot đối chứng crash ngay spawn đầu: ART phát hiện frame không hợp lệ khi duyệt `Probe-deopt-0`, rồi SIGSEGV trong đường dump sau abort. Cùng APK, agent, client/server, VM và tải Java, shim có suspend/resume qua hai cold boot, 20 spawn và bốn attach lại, không có native crash. Các đối chứng thất bại được giữ riêng, không cộng vào ma trận đạt. [Đối chứng shim cũ](regression-evidence/frida-api32-deopt-2026-12-11/stress-original-control/summary.json), [crash](regression-evidence/frida-api32-deopt-2026-12-11/stress-original-control/cold-01-all-crashes.txt), [đối chứng suspend/resume](regression-evidence/frida-api32-deopt-2026-12-11/stress-suspend-all-control/summary.json).

## Bản sửa

[api32-compat.js](../Sources/MandroidE/Resources/Frida/api32-compat.js) vẫn gọi wrapper gốc để bridge quản lý VM và chuyển trạng thái thread. Bên trong callback native của bridge, shim gọi `SuspendAll`, kiểm tra lại cờ Instrumentation, enable nếu cần, deoptimize, rồi `ResumeAll` trong `finally`. Không gọi Java API trong khoảng suspend. Native API gốc được phục hồi ở `finally` ngoài cùng, kể cả khi có lỗi; từ chối gọi lồng trước khi lấy khóa lần hai.

Mẫu chỉ chấp nhận API 32 ARM64, con trỏ 8 byte và hai phiên bản đã pin **17.31.1 / 16.7.19**. Đường Frida 17 thêm kiểm tra hàm suspend/resume thuộc `libart.so` và ThreadList không null, ngoài kiểm tra layout offset hiện có. Phiên bản chưa xác minh bị từ chối trước khi thay wrapper để tránh lồng khóa với bridge tương lai. Bridge Frida 17 được kiểm chứng là **7.1.0**; không suy rộng cho bridge khác. Đường Frida 16 giữ hành vi của cấu hình đã kiểm chứng trước.

Chỉ thay wrapper trong agent hiện tại. Không ghi byte trực tiếp vào đối tượng ART hoặc sửa binary hệ thống. Main thread vẫn được dùng cho deoptimization và cài hook. Deoptimization có thể làm tiến trình chậm đi và còn hiệu lực sau detach đến khi tiến trình khởi động lại; kiểm tra phục hồi hàm gốc không có nghĩa đã phục hồi trạng thái tối ưu hóa.

## Ma trận khởi động nguội

Máy riêng Google Play API 32 ARM64 r4, emulator 37.3.10, platform-tools 37.0.3, 2 CPU / 2 GB RAM, Magisk core/ramdisk 26.4, Zygisk tắt, SELinux Enforcing. Fingerprint `SE1B.240122.005/11418786`, ART build ID `2b417e2566f5eb686666666b6ee952ea`. Magisk manager APK 30.6 được giữ lại từ đối chứng trước; không coi nó là bản core đang chạy. Không thay SELinux hoặc USAP.

| Cấu hình | Cold boot | Spawn | Attach lại | Callback Java | Native crash |
|---|---:|---:|---:|---:|---:|
| `/system` ghi được · thường | 5 | 25 | 10 | 105 | 0 |
| `/system` ghi được · hai thread Java | 5 | 25 | 10 | 105 | 0 |
| `/system` mặc định · thường | 5 | 25 | 10 | 105 | 0 |
| `/system` mặc định · hai thread Java | 5 | 25 | 10 | 105 | 0 |
| **Tổng** | **20** | **100** | **40** | **420** | **0** |

[Tổng hợp và hash đầu vào](regression-evidence/frida-api32-deopt-2026-12-11/summary.json). Chi tiết: [ghi được/thường](regression-evidence/frida-api32-deopt-2026-12-11/writable-normal/summary.json), [ghi được/tải Java](regression-evidence/frida-api32-deopt-2026-12-11/writable-stress/summary.json), [mặc định/thường](regression-evidence/frida-api32-deopt-2026-12-11/stock-normal/summary.json), [mặc định/tải Java](regression-evidence/frida-api32-deopt-2026-12-11/stock-stress/summary.json). Chỉ tính boot cuối đã sẵn sàng Frida trong mỗi lượt; restart chuẩn bị khi chuyển chế độ `/system` không được cộng thêm.

Mỗi lượt có boot ID mới và marker userdata cũ. Mỗi spawn phải trả PID mới của đúng fixture sau resume. Mỗi phiên xác minh offset, `suspendAll: true`, phiên bản Frida, baseline gốc, ba callback với token riêng, Activity nhận giá trị hook, và cùng PID tiếp tục nhận hàm gốc sau unload/detach. Driver lưu SHA-256 của APK, agent và shim thực sự được nạp. **Bất kỳ native Fatal signal nào trong toàn Android đều làm lượt thất bại**, kể cả tiến trình nền. Log được đọc nguyên trạng, không xóa để làm sạch kết quả. Sau từng lượt phải dừng đúng server/probe và hết forward của serial thử.

Đây là kiểm chứng fixture trên ảnh và cặp phiên bản nêu trên; không bảo đảm cho mọi APK, module Magisk hoặc ROM. AOSP và các API khác không được chạy lại trong lượt tập trung Google Play này; kết quả lịch sử được giữ ở báo cáo riêng.

## Build, giao diện và dữ liệu

**157 test Swift** (141 Core, 16 feature) và **3 test Python** qua. Kiểm thử JavaScriptCore bao phủ thứ tự khóa, idempotence, lỗi enable/deoptimize/đọc cờ, suspend thất bại, nhả khóa, phục hồi native API, chống gọi lồng và từ chối phiên bản/interface/layout chưa xác minh. Hai mẫu Java đóng gói đều được chạy trong harness. [Log Swift](regression-evidence/frida-api32-deopt-2026-12-11/swift-tests.log), [log Python](regression-evidence/frida-api32-deopt-2026-12-11/python-tests.log).

App **0.10.4 (build 16)** có nút chọn Frida 17.31.1 cho Google Play API 32, giữ lựa chọn 16.7.19. Mẫu Java khớp phiên bản đang chọn. Quy tắc tắt Zygisk và cold restart của 0.10.3 được giữ. Không thay client Python/npm toàn cục. Resource trong bundle trùng SHA-256 với source; chữ ký ad-hoc được kiểm tra bằng `codesign --verify --strict`. [Build và hash](regression-evidence/frida-api32-deopt-2026-12-11/build.json), [log build](regression-evidence/frida-api32-deopt-2026-12-11/release-build.log).

App local **0.10.4 (build 16)** ở `dist/MandroidE.app`; bản **0.10.3 (build 15)** được giữ nguyên tại `dist/MandroidE-before-deoptimization-20261211.app`. Candidate trong `.research` vẫn được giữ. Bundle được kiểm tra hash/chữ ký trước khi staging và sau khi thay bằng rename; không ghi đè executable đang chạy. Không khởi động app hoặc tạo lại AVD đã xóa. [Bằng chứng cập nhật app](regression-evidence/frida-api32-deopt-2026-12-11/promotion.json).

Lựa chọn Frida 16.7.19 qua thêm một cold boot riêng, năm spawn, hai attach lại và 21 callback, không native crash. [Hồi quy Frida 16](regression-evidence/frida-api32-deopt-2026-12-11/legacy-regression/summary.json). Các lượt này không được cộng vào số liệu Frida 17.

Danh sách rỗng ở lần quan sát UI đầu là trạng thái sau khi người dùng chủ động xóa máy thử; người dùng đã xác nhận thao tác này sau lượt kiểm chứng. Ma trận 20 cold boot và lượt hồi quy Frida 16 đã hoàn tất trước đó. AVD, userdata và profile đã xóa không được tạo lại.

Kiểm tra tiếp trên một root canary mới, chỉ có profile và tệp đánh dấu, không có userdata: startup và các thao tác chọn **17.31.1 → 16.7.19 → 17.31.1** giữ nguyên profile/tệp. Nút sao chép hiện thông báo thành công cho cả hai phiên bản; nội dung clipboard không được đọc lại. Executable UI khớp candidate sau khi loại chữ ký trên bản sao, resource khớp nguyên byte. **Không kiểm chứng lại luồng server/VM qua UI trong lượt này.** [Phạm vi và kết quả UI](regression-evidence/frida-api32-deopt-2026-12-11/ui-verification.json).

Đối chiếu thư viện **gốc của người dùng** xác nhận 542/542 tệp giữ nguyên SHA-256, kích thước và mtime, không thêm/mất tệp. Hai app thử đã dừng bằng đúng PID; không còn emulator hoặc forward thuộc AVD thử. Root canary và log/hash được giữ. Báo cáo cleanup ghi rõ AVD đã được người dùng xóa và không yêu cầu khôi phục; các trường quan sát ban đầu vẫn được giữ để đối chiếu. [Dữ liệu gốc](regression-evidence/frida-api32-deopt-2026-12-11/preservation.json), [cleanup](regression-evidence/frida-api32-deopt-2026-12-11/cleanup.json). Hash/đường dẫn tệp người dùng được giữ riêng trong `.research`, không đưa vào bằng chứng công khai.

## Chạy lại

Dùng thư viện **disposable riêng**, đúng một profile Regression Google Play API 32 và marker `.regression-root` có nội dung `disposable`. Chuẩn bị quyền Magisk Shell, đặt Zygisk tắt và cold restart trên chính VM thử. Build fixture bằng `bash scripts/build-frida-smoke.sh`; agent pin bridge 7.1.0. Venv Frida 17 phải trùng server 17.31.1.

```bash
python3 scripts/test-frida-cold-start.py \
  --root /absolute/disposable/root --id UUID_CUA_MAY_THU \
  --probe /absolute/path/to/MandroidEProbe \
  --version 17.31.1 --client-python .research/frida-venv/bin/python \
  --agent .research/frida-smoke/agent.js --require-suspend-all \
  --iterations 10 --spawn-cycles 5 --deopt-stress \
  --out-dir .research/frida17-cold-results
```

Bỏ `--deopt-stress` để chạy hành trình thường. Kiểm tra riêng cả `writableSystem` tắt/bật khi VM đã dừng, giữ nguyên userdata và trả lại profile sau thử. Không chạy hai driver/app cùng data root. `--compat-script` cho phép chỉ định shim đối chứng riêng; không cần sửa resource sản phẩm để tái hiện lỗi. Driver dừng ngay khi thất bại và trả mã lỗi. Các lần thử thất bại phải được giữ như bằng chứng.
