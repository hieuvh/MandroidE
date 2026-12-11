# Đóng góp cho MandroidE

MandroidE dùng Swift 6, SwiftUI/AppKit và Swift Package Manager. Clone repo từ nút **Code**, mở Terminal tại thư mục có `Package.swift`, rồi chạy các lệnh dưới đây. Không cần Android Studio, Java hay Homebrew để build app và chạy unit test.

## Môi trường

- macOS 14 trở lên; Xcode hoặc Command Line Tools có Swift 6 và macOS SDK.
- Git và Python 3.9+ cho kiểm tra phạm vi xuất bản và bộ test Python.
- Apple Silicon đã được kiểm thử runtime. CI cấu hình build/test trên Apple Silicon và Intel; điều này không thay thế kiểm thử emulator trên Intel.

```bash
swift --version
python3 scripts/check-publication.py
python3 -m unittest discover -s Tests/Publication -p 'test_*.py' -v
python3 -m unittest discover -s Tests/FridaSmoke -p 'test_*.py' -v
bash scripts/test.sh --no-parallel
MANDROIDE_BUILD_APP_PATH="$PWD/dist/MandroidE-dev.app" bash scripts/build-app.sh
```

Các lệnh chuẩn chạy Swift test tuần tự để lịch chạy fixture IPC dễ dự đoán; mọi test vẫn được chạy. Có thể dùng `bash scripts/test.sh` để kiểm tra thêm chế độ song song.

Test Core mở socket localhost và khởi chạy tiến trình fixture. Nếu môi trường sandbox chặn các quyền này, chạy bộ test trong Terminal thông thường. Unit test không khởi động AVD hoặc dùng thư viện Android của bạn.

## Thử giao diện và Android

Dùng data root riêng, luôn truyền đường dẫn tuyệt đối khi mở binary:

```bash
mkdir -p .research/manual-ui
dist/MandroidE-dev.app/Contents/MacOS/MandroidE \
  --data-root "$PWD/.research/manual-ui"
```

Chỉ tạo/cài APK vào máy disposable. Không dùng AVD có tài khoản hoặc dữ liệu cần giữ để thử xóa, restore, root, `/system` hay Frida. Các journey thực tế có hướng dẫn riêng trong [chỉ mục kiểm thử](docs/README.md#kiểm-thử-và-bằng-chứng). Frida smoke cần thêm toolchain Android/JDK và client đúng phiên bản; các phụ thuộc này không cần cho build app.

Thay đổi UI cần kiểm tra light/dark, cửa sổ 920 × 650, bàn phím, inspector hẹp, trạng thái trống/lỗi và việc nhả input khi đổi tab hoặc mất focus. Xem [design system](docs/design-system.md).

## Quy tắc thay đổi

- Giữ session, ADB forward và cleanup theo đúng máy/PID sở hữu; không dùng `adb kill-server`, `killall` hoặc xóa cả thư viện.
- Thay schema, archive, transaction hoặc đường dẫn dữ liệu phải giữ khả năng đọc dữ liệu cũ và có kiểm thử bảo toàn/rollback phù hợp.
- Thay pin Magisk, Frida, bridge, scrcpy hoặc ART cần đối chiếu nguồn/checksum và chạy journey liên quan. Không coi unit test là bằng chứng tương thích với mọi ROM/APK.
- Ghi rõ phần đã kiểm chứng và phần chưa chạy. Thêm test cho hành vi hoặc lỗi có ý nghĩa; không thêm test chỉ lặp lại implementation.
- Cập nhật `CHANGELOG.md` và tài liệu liên quan khi hành vi người dùng thay đổi.

## Pull request và báo lỗi

Mỗi PR nên giải quyết một vấn đề cụ thể, mô tả hành vi trước/sau và lệnh kiểm chứng đã chạy. Với lỗi runtime, ghi phiên bản app, macOS/CPU, Android API/revision/flavor, loại root và cách tái hiện bằng máy thử. Không đính kèm userdata, tài khoản, backup máy, APK không có quyền phân phối hoặc log chưa ẩn dữ liệu cá nhân.

Lỗi bảo mật được báo theo [SECURITY.md](SECURITY.md). Trao đổi cộng đồng theo [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md).

## Phạm vi repo và giấy phép

Mã MandroidE và đóng góp được phát hành theo [MIT](LICENSE). Quyền đối với mã/tài liệu bên thứ ba vẫn theo [giấy phép tương ứng](THIRD_PARTY.md). Chỉ gửi nội dung bạn có quyền đóng góp; không cần ký CLA riêng.

`google-one-scanner-macos/` là dự án cục bộ khác, được loại khỏi Git và source archive. `.research/`, `.build/`, `dist/`, runtime, AVD và khóa ký cũng nằm ngoài phạm vi xuất bản. Đừng dùng `git add -f` để đưa chúng vào repo. Công cụ `check-publication.py` kiểm tra cả tệp đã track, kể cả khi `.gitignore` đã được cập nhật.
