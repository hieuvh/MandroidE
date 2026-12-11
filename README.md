# MandroidE

**Android Emulator native trên macOS, cùng Play Store, Magisk và công cụ phát triển.**

[English](README.en.md) · [Hướng dẫn sử dụng](docs/user-guide.md) · [Tài liệu](docs/README.md) · [Changelog](CHANGELOG.md) · [Đóng góp](CONTRIBUTING.md)

MandroidE dùng SwiftUI/AppKit để quản lý máy Android riêng, hiển thị Android ngay trong app hoặc cửa sổ tách. Runtime được tải từ nguồn upstream khi cần; không cần Android Studio để dùng app.

## Bắt đầu

Cần **macOS 14+**, Xcode hoặc Command Line Tools có **Swift 6** để build. Người dùng app đã build không cần JDK, Android SDK Manager hay Homebrew. Chuẩn bị tối thiểu 12 GB trống cho máy Google Play.

```bash
bash scripts/build-app.sh
open dist/MandroidE.app
```

1. Chọn **Thêm máy ảo**, Android 12/12L/13/14/15 và ảnh Google Play hoặc AOSP.
2. Chọn phần cứng và tùy chọn root. Đọc/chấp nhận điều khoản Google khi được hỏi; app tải runtime còn thiếu.
3. Khởi động, cài APK hoặc mở Play Store. Dữ liệu được giữ riêng theo từng máy.

## Có gì trong app?

| Nhóm | Khả năng |
|---|---|
| Máy ảo | Nhiều hồ sơ, preset RAM/CPU/màn hình/DPI/dung lượng; một máy chạy tại một thời điểm |
| Màn hình | H.264 nhúng, cửa sổ tách hoặc cửa sổ Emulator gốc; chuột, bàn phím, clipboard |
| Android | Google Play + Magisk su hoặc AOSP + adb root; công cụ ADB và lớp ghi `/system` riêng |
| Kiểm thử | frida-server, mẫu Java API 31/32, chụp màn hình và kiểm chứng root |
| Điều khiển | WASD/đa điểm, camera FPS, bắn/ngắm và nhả input khi mất focus |
| Dữ liệu | Backup, restore, clone và xóa có xác nhận; runtime dùng chung |

## Bố cục workspace

```mermaid
flowchart LR
    Library[Danh sách máy] --> Workspace[Máy đang chọn]
    Workspace --> Overview[Tổng quan]
    Workspace --> Configuration[Cấu hình]
    Workspace --> Controls[Điều khiển]
    Workspace --> Tools[Công cụ]
    Overview --> Player[Màn hình Android]
    Configuration --> Inspector[Bảng bên cạnh khi máy chạy]
    Controls --> Inspector
    Tools --> Inspector
```

Sơ đồ mô tả điều hướng. Khi đổi tab trong lúc Android đang chạy, player được giữ nguyên; công cụ mở trong inspector. Xem [design system](docs/design-system.md) và [kiến trúc](docs/architecture.md).

## Phạm vi hiện tại

- **0.10.4**, giao diện tiếng Việt. Apple Silicon đã kiểm thử runtime; Intel có nhánh ABI và cấu hình CI build/test nhưng chưa được xác minh runtime Android.
- Android API 31–35, Google Play/AOSP. Khả năng chạy APK phụ thuộc ABI, Android và yêu cầu của ứng dụng; không cam kết Play Integrity hoặc mọi game/ứng dụng ngân hàng.
- CI macOS kiểm tra source, test và build; không thay thế journey Android hoặc kiểm thử chuột/trackpad thật.
- Build script ký **ad-hoc**. Binary từ CI là artifact phát triển, chưa phải bản Developer ID/notarized.
- Frida API 32 ARM64 dùng cặp đã xác minh **17.31.1 + bridge 7.1.0**, hoặc lựa chọn **16.7.19**. Google Play + Magisk cần tắt Zygisk và cold restart. [Hướng dẫn và giới hạn](docs/frida-api32-deoptimization.md).

Bản sửa Frida 17 qua **20 cold boot, 100 spawn, 40 attach lại, 420 callback** không native crash trên cấu hình thử Google Play API 32. Phạm vi UI và các đối chứng thất bại được ghi riêng; không suy rộng kết quả cho mọi APK/ROM.

## Dữ liệu và bảo mật

Mặc định, hồ sơ/runtime/AVD nằm trong `~/Library/Application Support/MandroidE`. App không quản lý AVD Android Studio. Tùy chọn root, Frida và tắt `FLAG_SECURE` có tác động bên trong máy Android; gói backup giữ dữ liệu tài khoản và không tự mã hóa. Đọc [hướng dẫn dữ liệu](docs/user-guide.md#dữ-liệu-và-cài-đặt-runtime) và [SECURITY.md](SECURITY.md) trước khi chia sẻ log/backup.

Để thử riêng, mở binary với `--data-root` là một đường dẫn tuyệt đối. Không dùng thư viện có dữ liệu cần giữ để chạy journey phá hủy dữ liệu. [Hướng dẫn đóng góp và môi trường disposable](CONTRIBUTING.md).

## Phát triển và kiểm thử

```bash
python3 scripts/check-publication.py
python3 -m unittest discover -s Tests/Publication -p 'test_*.py' -v
python3 -m unittest discover -s Tests/FridaSmoke -p 'test_*.py' -v
bash scripts/test.sh --no-parallel
```

Workflow [macOS CI](.github/workflows/macos.yml) cấu hình cho Apple Silicon và Intel, action được pin bằng SHA, không cần tài khoản Google hoặc signing secret. Journey Android cần toolchain riêng và máy thử; xem [chỉ mục kiểm thử](docs/README.md#kiểm-thử-và-bằng-chứng).

## Đóng góp, giấy phép và phát hành

- [CONTRIBUTING.md](CONTRIBUTING.md): build, kiểm thử, phạm vi dữ liệu và pull request.
- [SECURITY.md](SECURITY.md): báo lỗi riêng tư; [quy tắc cộng đồng](CODE_OF_CONDUCT.md).
- [RELEASING.md](RELEASING.md): phạm vi Git, artifact, ký app và checklist phát hành.
- [MIT](LICENSE) cho mã MandroidE; [THIRD_PARTY.md](THIRD_PARTY.md) ghi giấy phép của các thành phần khác.

`google-one-scanner-macos/` là dự án cục bộ khác và không thuộc repo/source archive MandroidE. `.research/`, runtime, AVD, APK, cache và khóa ký cũng được loại khỏi phạm vi Git; các tệp trên máy được giữ nguyên.
