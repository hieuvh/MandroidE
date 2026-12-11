# Báo lỗi bảo mật

## Phiên bản được theo dõi

Ưu tiên bản mới nhất trong dòng 0.10.x. Khi báo lỗi ở bản cũ, hãy nêu rõ phiên bản; maintainer có thể đề nghị tái hiện trên bản mới bằng data root disposable. Dự án chưa cam kết thời hạn hỗ trợ hoặc SLA phản hồi.

## Báo riêng tư

Trong repo GitHub, mở **Security → Report a vulnerability** để gửi báo cáo riêng tư. Maintainer cần bật private vulnerability reporting khi tạo repo công khai; xem [hướng dẫn GitHub](https://docs.github.com/en/code-security/security-advisories/working-with-repository-security-advisories/configuring-private-vulnerability-reporting-for-a-repository).

Nếu chưa có nút báo riêng tư, mở issue chỉ với yêu cầu thiết lập kênh liên hệ riêng. Không đưa exploit, token, tài khoản, thông tin nhạy cảm hoặc chi tiết giúp khai thác vào issue công khai. Không có địa chỉ email bảo mật giả định trong dự án này.

Báo cáo nên có phiên bản/commit, nền tảng, thành phần bị ảnh hưởng, tác động và các bước tái hiện tối thiểu trên dữ liệu thử. Chỉ gửi fixture/log đã làm sạch; phối hợp với maintainer trước khi công bố chi tiết.

## Ranh giới bảo mật và dữ liệu

- App chạy với quyền người dùng macOS; Magisk/ADB root áp dụng bên trong AVD được chọn. Root và Frida cho phép thay đổi sâu trong máy Android.
- Frida server chỉ nghe loopback Android và được truy cập qua ADB forward của phiên. Một tiến trình cục bộ có quyền truy cập ADB vẫn là thành phần cần tin cậy.
- Tùy chọn tắt `FLAG_SECURE` mặc định bật nhưng chỉ áp dụng khi xác minh root. Nội dung bảo vệ có thể xuất hiện trong ảnh/video. Tắt tùy chọn nếu cần giữ bảo vệ đó.
- Backup `.mandroidebackup` giữ cả dữ liệu tài khoản và khóa mã hóa Android, không tự mã hóa gói. Không gửi backup hoặc userdata vào issue/PR/CI artifact.
- Runtime và công cụ được tải từ nguồn upstream, có kiểm tra metadata/checksum/ABI theo từng thành phần. CI thông thường không cần tài khoản Google, AVD hay dữ liệu người dùng.

Chỉ kiểm thử trên máy và ứng dụng bạn được phép kiểm thử. Sự cố bên trong Android Emulator, Magisk, Frida hoặc scrcpy có thể cần báo trực tiếp upstream; vẫn báo cho MandroidE nếu cách tích hợp làm tăng tác động.
