# Kiểm thử Frida trên Android 12

Lượt [hồi quy API 32–34](../../docs/regression-api32-34.md) bổ sung ma trận AOSP/Google Play và giữ rõ các mốc Frida Java thất bại trên API 32. `test-frida-android12.py` giữ mặc định API 31, nhận `--api 31…35`, `--avd` để ràng buộc danh tính AVD và `--server-version` để kiểm tra đúng cặp client/server trước khi cài APK.

Từ 0.10.2, [bản sửa ART API 32 ARM64](../../docs/frida-api32-compatibility.md) đã qua spawn, 10 vòng attach lại cùng PID và ba attach độc lập trên cả AOSP/Google Play, stock và bật ghi `/system`. Dùng client/server 17.31.1, bridge 7.1.0 và cả ba cờ `--api32-compat --deoptimize --main-thread` với `--api 32`. Shim được lấy từ cùng resource đóng gói trong app; mỗi phiên phải chứng minh layout hợp lệ và offset 336. Wrapper `test-regression-journey.py` tự thêm cấu hình này cho đúng API 32 / 17.31.1. Các kết quả API 31 dưới đây vẫn áp dụng riêng cho API 31.

Từ 0.10.4, [bản sửa deoptimization Frida 17](../../docs/frida-api32-deoptimization.md) bổ sung SuspendAll/ResumeAll cho cặp 17.31.1 / bridge 7.1.0. Mẫu API 32 chỉ nhận Frida 17.31.1 hoặc 16.7.19; từ chối phiên bản chưa kiểm chứng trước khi thay wrapper. Dùng `--require-suspend-all` để yêu cầu bằng chứng runtime của bản sửa. `--deopt-stress` khởi động hai thread Java thuần thay đổi độ sâu stack trước deoptimization, và kiểm tra cả hai đã chạy; cleanup dừng chúng sau mỗi phiên.


APK `app.mandroide.fridaprobe` được tạo từ mã Java trong thư mục này, không xin quyền và không có mã truy cập mạng. Activity gọi `Probe.marker(String)` mỗi 500 ms. Agent thay giá trị `original:<token>` thành `hooked:<token>`. Test kiểm tra cả sự kiện từ hook lẫn log của Activity sau khi nhận giá trị trả về; không chỉ gọi hàm bằng RPC để kết luận hook hoạt động.

## Spawn

Test dùng `device.spawn([package])`, attach khi PID đang tạm dừng, nạp script rồi resume. Kiểm tra PID, ARM64 và ba lời gọi Java thực tế.

## Attach

Sau khi gỡ hook và detach, test giữ Activity chạy rồi attach lại cùng PID ba lần. Mỗi lần phải nhận lại giá trị gốc trước khi hook, nhận ba callback mới và khôi phục hàm gốc sau khi gỡ script. Cờ `--fresh-attach` kiểm tra thêm attach vào Activity được mở bình thường bằng Android Activity Manager, với PID khác.

## Hook Java

Cấu hình đã qua toàn bộ chu kỳ trên **Android 12 Google Play ARM64 / API 31, Magisk 26.4**:

- Client/server **Frida 16.7.19**, frida-tools **13.7.1**.
- Gọi `Java.deoptimizeEverything()` và đặt hook bên trong `Java.scheduleOnMainThread()`, được gọi từ `Java.perform()`.
- Gỡ `.implementation` trước khi unload script. Test xác nhận Activity tiếp tục gọi hàm gốc sau detach.

Nếu không deoptimize, hook lần đầu chạy nhưng hook lại cùng PID gây SIGSEGV trong ART trên ảnh đã kiểm tra. Deoptimization chỉ áp dụng trong tiến trình được attach và có thể giảm hiệu năng. Đây là cách xử lý tương thích đã kiểm chứng với APK này, chưa phải bảo đảm cho mọi APK.

Frida **17.31.1** cùng Java bridge **7.1.0** chạy được spawn/hook và attach độc lập vào PID mới, nhưng hook lại cùng PID vẫn crash. Thử bridge 7.0.13 không khắc phục; `deoptimizeEverything()` với cặp 17.31.1/7.1.0 còn gây abort ART ngay khi spawn. Vì vậy không chọn cấu hình này cho luồng nạp lại hook trên API 31. Xem [kết quả](RESULTS.md).

Trong Frida 17, Python `create_script()` không tự cung cấp biến `Java`. Agent hiện đại phải `import Java from 'frida-java-bridge'` và bundle bằng Frida Compiler; CLI REPL có bridge sẵn. Đây là thay đổi API được mô tả trong [tài liệu bridge chính thức](https://frida.re/docs/bridges/). Agent Frida 16 dùng bridge đi kèm runtime, không nạp thêm bridge 7.x.

## Chạy lại trong workspace này

Trong MandroidE, chọn đúng máy **Android 12 / API 31**, bật root và xác minh UID 0. Trong công cụ Frida chọn **Dùng Frida 16.7.19 cho Android 12**, rồi **Cài và chạy frida-server**. Lấy cổng Mac từ lệnh `frida-ps -H 127.0.0.1:<port>` do app cung cấp. Không giả định cổng 27042 hoặc số serial cũ.

Chuẩn bị client biệt lập nếu chưa có:

```bash
python3 -m venv .research/frida16-venv
.research/frida16-venv/bin/python -m pip install -r Tests/FridaSmoke/requirements-frida16.txt
FRIDA_SMOKE_LEGACY_ONLY=1 bash scripts/build-frida-smoke.sh
```

Chạy với serial và cổng hiện tại (ví dụ minh họa; thay hai giá trị bằng phiên đang chạy):

```bash
bash scripts/test-frida-android12.sh emulator-5580 52077
```

Kết quả mặc định: `.research/frida-smoke/result.json`. Mã thoát khác 0 nếu spawn, attach, hook, khôi phục hàm hoặc cleanup thất bại. Test force-stop đúng APK kiểm thử khi kết thúc; giữ APK để chạy lại. Không xóa máy ảo, không xóa log toàn hệ thống, không inject vào ứng dụng khác.

Kiểm tra attach độc lập:

```bash
bash scripts/test-frida-android12.sh emulator-5580 52077 --fresh-attach --attach-cycles 1 --out .research/frida-smoke/result-fresh.json
```

Mẫu script người dùng có thể chép từ nút **Sao chép mẫu Java**:

```js
Java.perform(() => {
  Java.scheduleOnMainThread(() => {
    Java.deoptimizeEverything();
    // Đặt các hook Java của bạn tại đây.
  });
});
```

## Công cụ build APK

Chỉ bộ kiểm thử cần JDK và Android build tools; app MandroidE và runtime Android không thêm phụ thuộc này. Script không cần Gradle hay Android Studio, không cài công cụ toàn cục. Các công cụ thử nghiệm nằm trong `.research/frida-smoke-toolchain`:

| Công cụ | Nguồn đã tải | Checksum đã xác minh |
| --- | --- | --- |
| Android platform 31 | [Google platform-31_r01.zip](https://dl.google.com/android/repository/platform-31_r01.zip) | SHA1 `ca5bcaa565cb37e9d287051d6dd0e49a5426ec29` |
| Build tools 37.0.0 | [Google build-tools_r37_macosx.zip](https://dl.google.com/android/repository/build-tools_r37_macosx.zip) | SHA1 `eb080751b2b2028eb3604f571027d6f7b3c46321` |
| Temurin 21.0.13.1+2 ARM64 | [Eclipse Adoptium release](https://github.com/adoptium/temurin21-binaries/releases/tag/jdk-21.0.13.1%2B2) | SHA256 `48067f2b7c958ed104a9d8a5749be7d25220b0a356b4d2d1bcfaab3e16ad0b14` |

Script hỗ trợ `FRIDA_SMOKE_JAVA_HOME`, `FRIDA_SMOKE_ANDROID_JAR`, `FRIDA_SMOKE_BUILD_TOOLS` để dùng toolchain khác đã cài. Khóa ký APK test được tạo riêng trong `.research/frida-smoke/test-key.p12`, chỉ dùng với fixture này.

Để build agent Frida 17 phục vụ so sánh, cài `npm ci --prefix Tests/FridaSmoke/agent`, đặt `FRIDA_SMOKE_PYTHON` thành Python chứa Frida 17 Compiler rồi chạy build script không có `FRIDA_SMOKE_LEGACY_ONLY`. Package lock pin Java bridge 7.1.0. Build dùng Compiler API trực tiếp để tránh vòng đọc stdin tương tác của CLI trong môi trường automation.

Từ 0.6.1, [kiểm tra khi /system đang bật ghi](../../docs/frida-after-system-write.md) dùng mount trước zygote và đặt Java hook trên main thread. Script cũng có `--attach-only` để tách kiểm tra attach khỏi spawn, và luôn dọn đúng APK fixture kể cả khi spawn timeout chưa trả PID.

## Khởi động nguội Google Play API 32

`scripts/test-frida-cold-start.py` dành riêng cho một thư viện disposable: phải có file `.regression-root` chứa `disposable`, đúng một profile API 32 Google Play có tên bắt đầu bằng `Regression `, và UUID khớp `--id`. Driver từ chối thư viện MandroidE hiện có và giữ khóa dữ liệu trong suốt ma trận. Chuẩn bị runtime, APK/agent và quyền Magisk Shell trên chính máy thử trước khi chạy. Với ARM64 API 32, dùng thao tác **Tắt Zygisk và khởi động lại** trong app; Magisk 26.4 mặc định bật Zygisk trên emulator khi database chưa có khóa này.

```bash
python3 scripts/test-frida-cold-start.py \
  --root /absolute/disposable/root --id UUID_CUA_MAY_THU \
  --client-python .research/frida16-venv/bin/python \
  --out-dir .research/cold-start-results --iterations 12 --spawn-cycles 5
```

Mặc định dùng client/server Frida **16.7.19** và `agent-legacy.js` cho Google Play API 32. Có thể ghi đè đồng thời `--version`, `--client-python`, `--agent` để thu thập đối chứng. Driver giữ đường dẫn venv và kiểm tra import/phiên bản trước khi boot. Output directory phải chưa tồn tại. Mỗi lượt phải có boot ID mới, SELinux Enforcing, marker userdata giữ nguyên, spawn/hook thành công và hai attach/hook/detach cùng PID. Chỉ APK `app.mandroide.fridaprobe` được cài/force-stop; log crash Android được đọc nguyên trạng. **Bất kỳ native Fatal signal nào, kể cả từ tiến trình nền, đều làm lượt thất bại.** Không đồng nhất hook thành công với máy Android ổn định.

Để kiểm tra Frida **17.31.1**, thêm đồng thời `--version 17.31.1 --client-python .research/frida-venv/bin/python --agent .research/frida-smoke/agent.js --require-suspend-all`; thêm `--deopt-stress` cho tải Java đồng thời. Mặc định `--compat-script` trỏ tới resource sản phẩm; có thể chỉ định bản shim đối chứng bên ngoài. Kết quả client ghi SHA-256 của APK, agent và shim đã nạp để gắn kết quả với đúng source.

Venv Frida 17 có thể tái tạo bằng `python3 -m venv .research/frida-venv` và `.research/frida-venv/bin/python -m pip install -r Tests/FridaSmoke/requirements-frida17.txt`. Chạy `npm ci --prefix Tests/FridaSmoke/agent` rồi `bash scripts/build-frida-smoke.sh` để build đúng APK/agent; không đặt `FRIDA_SMOKE_LEGACY_ONLY` cho lượt Frida 17.

Driver dừng đúng probe và kiểm tra forward của serial thử sau mỗi lượt; không xóa AVD, userdata hay SDK. Mặc định dừng ngay khi có lỗi. `--continue-after-failure` chỉ dùng để thu thập đối chứng và vẫn trả mã lỗi cho ma trận có thất bại. Không chạy tiếp nếu cleanup của probe hết thời gian. `--diagnostics` trong driver cấp thấp ghi timeline thụ động; `--process-snapshots` đọc thêm `/proc` và có thể làm thay đổi thời điểm spawn.
