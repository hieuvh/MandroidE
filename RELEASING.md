# Phát hành và đưa repo lên GitHub

## Phạm vi source

Repo gồm mã MandroidE, tài liệu, script và fixture kiểm thử do dự án quản lý. `google-one-scanner-macos/` là dữ liệu của dự án khác, được giữ trên máy nhưng nằm ngoài Git/source archive. Runtime, AVD, tài khoản, backup máy, APK, cache, khóa ký và `.research/` cũng không được phát hành.

```bash
python3 scripts/check-publication.py
python3 -m unittest discover -s Tests/Publication -p 'test_*.py' -v
python3 -m unittest discover -s Tests/FridaSmoke -p 'test_*.py' -v
bash scripts/test.sh --no-parallel
```

`check-publication.py` kiểm tra tệp được track và tệp chưa track không bị ignore. Khi chưa có Git repo, nó dùng metadata Git tạm để áp dụng đúng `.gitignore`, không tạo `.git` trong workspace. Nó phát hiện payload ngoài phạm vi, một số mẫu credential phổ biến, đường dẫn người dùng chưa ẩn, tệp lớn và liên kết Markdown cục bộ bị thiếu. Đây là bộ kiểm tra có giới hạn, không phải chứng nhận đã kiểm toán mọi nội dung binary hoặc mọi loại secret.

Nếu khởi tạo repo lần đầu, thêm đúng phạm vi sau và kiểm tra index trước khi tạo commit:

```bash
git init -b main
git add .gitignore .gitattributes .github LICENSE README.md README.en.md \
  CHANGELOG.md CONTRIBUTING.md CODE_OF_CONDUCT.md SECURITY.md RELEASING.md \
  THIRD_PARTY.md Package.swift Resources Sources Tests docs scripts
git diff --cached --stat
python3 scripts/check-publication.py
```

Nếu trước đó đã track thư mục bị loại, `.gitignore` không tự gỡ nó khỏi index. Chỉ gỡ khỏi index bằng `git rm -r --cached -- google-one-scanner-macos`, giữ nguyên thư mục trên đĩa; kiểm tra riêng lịch sử trước khi public nếu có dữ liệu nhạy cảm đã commit. Không dùng lệnh xóa thư mục dữ liệu.

Chọn owner/repo và thêm remote khi đã sẵn sàng công bố. Trên GitHub, bật private vulnerability reporting, kiểm tra tab Actions và cấu hình bảo vệ nhánh theo nhu cầu maintainer. Không điền email, URL repo hoặc trạng thái CI giả vào tài liệu trước khi chúng tồn tại.

## CI macOS

[Workflow](.github/workflows/macos.yml) chạy trên push, pull request và khi gọi thủ công, với runner `macos-15` và `macos-15-intel`. Action chính thức được pin bằng commit SHA; token chỉ có quyền đọc nội dung và credential checkout không được lưu lại.

CI kiểm tra phạm vi xuất bản, test Python/Swift, build app release, chữ ký ad-hoc và resource/license đóng gói. Artifact ZIP giữ bundle app cùng checksum, tồn tại bảy ngày. CI không boot AVD, không tải system image và không dùng tài khoản Google hoặc khóa Developer ID. Build/test Intel không phải bằng chứng đã kiểm thử runtime Android trên Intel.

Workflow chỉ được xác nhận chạy trên GitHub sau khi repo được đẩy lên và có run thành công. Kiểm chứng checkout sạch cục bộ được ghi riêng trong [báo cáo chuẩn bị open source](docs/open-source-readiness.md).

## Tạo app và gói phân phối

Build vào đường dẫn riêng, tránh ghi đè bundle đang chạy:

```bash
MANDROIDE_BUILD_APP_PATH="$PWD/dist/MandroidE-release.app" bash scripts/build-app.sh
codesign --verify --strict dist/MandroidE-release.app
cmp LICENSE dist/MandroidE-release.app/Contents/Resources/LICENSE.txt
cmp Resources/ThirdPartyNotices.txt \
  dist/MandroidE-release.app/Contents/Resources/ThirdPartyNotices.txt
ditto -c -k --sequesterRsrc --keepParent \
  dist/MandroidE-release.app dist/MandroidE-macos.zip
shasum -a256 dist/MandroidE-macos.zip
```

App build bằng script được ký ad-hoc để phát triển/thử cục bộ. Artifact CI không được mô tả là Developer ID signed hoặc notarized. Nếu phát hành binary cho người dùng rộng rãi, hoàn tất quy trình Developer ID/notarization theo [hướng dẫn Apple](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution), kiểm tra bundle sau đóng gói và ghi rõ trạng thái ký trong release notes. Khóa ký/chứng chỉ không đưa vào repo; quản lý riêng qua cơ chế secret của môi trường phát hành.

MIT, third-party notices và giấy phép scrcpy phải đi cùng app. Không thêm runtime Google, APK Magisk/Play Store, frida-server hay userdata vào ZIP app. Xem [THIRD_PARTY.md](THIRD_PARTY.md).

## Kiểm chứng và version

- Cập nhật `CFBundleShortVersionString`/`CFBundleVersion` trong `Resources/Info.plist` khi có bản phát hành mới, đồng bộ changelog và release notes.
- Kiểm tra phần thay đổi bằng máy disposable có data root riêng; ghi đúng API/flavor/ABI/revision và phiên bản công cụ. Không tạo lại AVD người dùng đã xóa.
- Với thay đổi Frida/ART, chạy cold boot, spawn, hook và attach/detach theo hướng dẫn fixture. Giữ các thất bại đối chứng và kiểm tra crash của toàn Android.
- Nêu rõ phần chưa chạy: Intel runtime, phần cứng input, UI end-to-end hoặc notarization nếu chưa có bằng chứng. Không gắn nhãn toàn bộ CI/hồi quy là đạt từ một lượt build.
- Chỉ tạo tag và đăng release sau khi kiểm tra commit/source archive, checksum, giấy phép và kết quả CI thực tế. Tạo source archive từ Git bằng `git archive` sau khi kiểm tra phạm vi.
