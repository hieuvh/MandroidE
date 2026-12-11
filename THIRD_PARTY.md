# Giấy phép và thành phần bên thứ ba

[MIT](LICENSE) áp dụng cho mã và tài liệu MandroidE do người đóng góp của dự án tạo ra. Giấy phép này không cấp lại quyền cho Android SDK, APK, công cụ tải riêng, thư viện hệ thống hoặc nội dung game trong bằng chứng thử nghiệm.

| Thành phần | Phân phối trong repo/app | Nguồn và giấy phép |
|---|---|---|
| scrcpy-server 5.0.1 | Tải riêng khi dùng màn hình nhúng; app mang notice và bản giấy phép | [Upstream v5.0.1](https://github.com/Genymobile/scrcpy/tree/v5.0.1), Apache-2.0; [bản giấy phép đi kèm](Resources/Apache-2.0-scrcpy.txt) |
| Magisk 26.4 / 30.6 | Tải riêng từ release chính thức; không commit APK/ramdisk | [Magisk](https://github.com/topjohnwu/Magisk), GPL-3.0; [v26.4 LICENSE](https://github.com/topjohnwu/Magisk/blob/v26.4/LICENSE) |
| frida-server / frida-inject | Tải riêng theo phiên bản/ABI, không kèm client Python toàn cục | [Frida 17.31.1 COPYING](https://github.com/frida/frida/blob/17.31.1/COPYING), wxWindows Library Licence 3.1; [Frida 16.7.19 COPYING](https://github.com/frida/frida/blob/16.7.19/COPYING) |
| frida-java-bridge 7.1.0 | Dependency npm của fixture kiểm thử; `node_modules` và agent bundle sinh ra nằm ngoài Git | [Source được pin](https://github.com/frida-packages/frida-java-bridge/tree/f9d1620947f926fa0f5c8ba2095666be74fb2e36); package khai báo `LGPL-2.0 WITH WxWindows-exception-3.1` |
| libarchive, SwiftUI/AppKit, AVFoundation, Hypervisor.Framework | Do macOS/SDK cung cấp; không đóng gói lại thư viện hệ thống | Theo giấy phép và điều khoản của nhà cung cấp |
| Android Emulator, Platform Tools, system images | Tải riêng từ Google sau khi người dùng chấp nhận đúng điều khoản | [Android SDK](https://developer.android.com/studio/terms); không thuộc giấy phép MIT của MandroidE |

App đóng gói [ThirdPartyNotices.txt](Resources/ThirdPartyNotices.txt). Checksum công cụ được giữ trong source và receipt runtime; khi đổi phiên bản phải kiểm tra lại cả nguồn, giấy phép và hành vi thực tế.

App icon dùng monogram M hình học tự vẽ trong `scripts/generate-icon.swift`. SF Symbols chỉ dùng cho control trong giao diện, không được xuất thành app icon/logo; xem [hướng dẫn Apple](https://developer.apple.com/design/human-interface-guidelines/sf-symbols). Repo không phân phối font hoặc bộ asset SF Symbols.

Fixture trong `Tests/` do dự án tạo ra. Hai ZIP và hai fixture gzip/XZ dưới `Tests/MandroidCoreTests/Fixtures/` là dữ liệu thử giải nén, không phải runtime hoặc APK để phân phối. Video/ảnh trong `docs/` là bằng chứng thao tác trên môi trường thử; quyền đối với game/giao diện bên thứ ba vẫn thuộc chủ sở hữu tương ứng.

`google-one-scanner-macos/` là dự án cục bộ riêng và không thuộc phạm vi repo MandroidE. Không đưa APK, cache, môi trường Python hoặc dữ liệu của thư mục đó vào source archive hay release app. Nếu cần phân phối thêm binary bên thứ ba, phải kiểm tra riêng điều kiện của đúng phiên bản đó trước khi phát hành.
