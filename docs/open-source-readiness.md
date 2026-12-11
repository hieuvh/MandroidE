# Chuẩn bị open source — 11/12/2026

**Source đã sẵn sàng để đưa lên repo công khai:** đã bổ sung MIT, tài liệu cộng đồng/phát hành, README Việt/Anh và CI macOS; loại dự án scanner cùng dữ liệu runtime khỏi phạm vi Git. Không tạo repo/remote hoặc đẩy dữ liệu lên GitHub trong lượt này.

## Thay đổi

- [MIT](../LICENSE) cho MandroidE; [third-party notices](../THIRD_PARTY.md) giữ ranh giới giấy phép của công cụ/SDK tải riêng.
- [Đóng góp](../CONTRIBUTING.md), [bảo mật](../SECURITY.md), [quy tắc cộng đồng](../CODE_OF_CONDUCT.md), [changelog](../CHANGELOG.md), [phát hành](../RELEASING.md) và issue/PR templates.
- README gọn hơn, có bản tiếng Anh, sơ đồ workspace, [hướng dẫn sử dụng](user-guide.md) và [lịch sử kiểm chứng](validation-history.md) riêng.
- `.gitignore`, `.gitattributes` và publication gate loại scanner, APK, môi trường/cache, runtime, AVD, backup và khóa ký. Bốn fixture nén cần cho unit test được giữ rõ ràng.
- Bằng chứng công khai dùng đường dẫn đã ẩn; bản gốc được giữ riêng ngoài Git. Generator app icon dùng monogram M tự vẽ thay SF Symbol, theo [hướng dẫn Apple](https://developer.apple.com/design/human-interface-guidelines/sf-symbols).

## Kiểm chứng cục bộ

| Kiểm tra | Kết quả |
|---|---|
| Git clone sạch từ source trong phạm vi xuất bản | Qua; không dùng `.build`, `.research`, SDK, scanner hoặc cache của workspace gốc |
| Publication gate và liên kết Markdown cục bộ | Qua; quét mẫu credential/đường dẫn cá nhân có giới hạn, không in giá trị secret |
| Test publication | 9 test qua, gồm tệp bị force-track và việc giữ nguyên dữ liệu bị ignore |
| Test Python Frida | 3 test qua |
| Test Swift tuần tự | 141 Core + 16 feature qua |
| YAML và actionlint 1.7.12 | Qua |
| Release build từ clone sạch | Qua; chữ ký ad-hoc, MIT/notice và shim đóng gói khớp source |
| Dữ liệu scanner | 958/958 tệp giữ nguyên hash/kích thước/mtime |
| Thư viện người dùng | 542/542 tệp giữ nguyên hash/kích thước/mtime |
| App local đang dùng | 7/7 tệp giữ nguyên; không thay bundle hoặc khởi động app/AVD |

Lượt Swift song song đầu gặp một lỗi cấp cổng emulator. Test đó chạy riêng đã qua; toàn bộ suite chạy tuần tự đã qua. CI và lệnh chuẩn dùng `--no-parallel` để lịch fixture IPC dễ dự đoán; không bỏ test hoặc ghi đè kết quả thất bại. [Log lượt đầu](open-source-evidence/swift-tests-parallel-first.log), [suite tuần tự](open-source-evidence/swift-tests-serial.log).

[Bằng chứng tổng hợp](open-source-evidence/verification.json), [publication tests](open-source-evidence/publication-tests.log), [Python Frida](open-source-evidence/frida-python-tests.log), [build](open-source-evidence/release-build.log), [bảo toàn dữ liệu](open-source-evidence/preservation.json).

## Phạm vi CI và phát hành

[Workflow](../.github/workflows/macos.yml) cấu hình macOS 15 Apple Silicon/Intel, action pin bằng SHA và quyền contents read. Workflow kiểm tra source, test, build, chữ ký/resource và artifact phát triển có checksum. Không boot AVD, dùng tài khoản Google hoặc signing secret.

**Chưa chạy GitHub-hosted workflow**, vì repo chưa được xuất bản. Cần quan sát run thật và bật private vulnerability reporting khi tạo repo. Runtime Intel và UI/Android journey không được kiểm thử lại trong lượt chuẩn hóa source này. Không suy diễn build ad-hoc là Developer ID signed/notarized.

Gói source kiểm chứng được tạo bằng `git archive` từ bản chụp Git tạm; không mang metadata Git riêng tư, scanner, APK hoặc userdata. Các dữ liệu bị loại vẫn ở nguyên trên máy; AVD người dùng đã xóa không được tạo lại.
