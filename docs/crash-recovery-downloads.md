# Phục hồi giao dịch và tải tiếp runtime

## Giao dịch tệp

`FileTransaction` lưu kế hoạch ở `.transactions/<UUID>/journal.json` trước khi di chuyển tệp. Mỗi mục ghi đường dẫn nguồn, đích và việc đích đã tồn tại hay chưa. Bản cũ nằm trong `originals/<index>` của giao dịch; receipt hoặc danh sách máy được thay cuối cùng. Cài runtime, lưu ramdisk Magisk và xóa máy đều dùng cơ chế này.

Sau khi toàn bộ thay đổi thành công, app ghi commit marker bằng thao tác ghi tệp nguyên tử. Trước marker, recovery khôi phục bản cũ; sau marker, recovery giữ kết quả mới. Rollback suy ra bước đã hoàn tất từ vị trí tệp và bản sao, nên có thể chạy tiếp nếu chính recovery bị gián đoạn. Giao dịch đã xử lý được chuyển nguyên tử sang `.transaction-trash` trước khi xóa đệ quy, tránh một nhật ký bị xóa dở.

App giữ `flock` riêng cho thư mục dữ liệu suốt phiên; descriptor có `O_CLOEXEC`. Phiên khác dùng cùng thư mục bị từ chối trước khi recovery chạy. Recovery hoàn tất trước khi đọc profiles và kiểm tra runtime. Lỗi recovery chặn thao tác ghi và giữ bản sao; nhật ký không hợp lệ hoặc đường dẫn symlink không được dùng để xóa/phục hồi tự động.

Các thư mục staging cũ chưa có nhật ký được giữ nguyên. Phục hồi giao dịch không tự tiếp quản emulator sống sót sau khi app crash, cũng không thay thế sao lưu ổ đĩa.

## Tải tiếp

`RuntimeDownload` ghi từng khối trực tiếp xuống `.downloads/<hash>.part`. Khóa cache bao gồm URL, kích thước và checksum. Sidecar ghi archive và ETag mạnh hoặc Last-Modified. Không dùng resume data opaque của URLSession, nên dữ liệu đã ghi vẫn dùng được sau khi process bị đóng.

- Tải tiếp gửi Range và If-Range khi có validator.
- HTTP 206 phải có Content-Range khớp offset, tổng dung lượng và độ dài phản hồi.
- HTTP 200 thay thế phần cũ từ byte 0; không nối toàn bộ archive vào phần tải dở.
- Validator thay đổi hoặc HTTP 416 bỏ phần cũ rồi thử lại từ đầu.
- Lỗi mạng, HTTP 408/429/5xx được thử lại tối đa ba lần, chờ 1/2/4 giây. Hủy không tự thử lại.
- Hết lượt thử hoặc hủy vẫn giữ phần đã ghi. Người dùng bắt đầu lại cùng luồng thiết lập khi có mạng.
- Mỗi archive hoàn chỉnh, kể cả cache, phải qua kích thước và checksum trước khi giải nén. Cache sai checksum bị loại bỏ. Cache đúng được giữ qua lỗi giải nén/cài đặt và được dọn sau commit thành công.
- Tiến độ toàn kế hoạch được tính theo dung lượng từng gói. Callback dữ liệu được giới hạn khoảng 10 lần/giây.

Callback URLSession, continuation, file handle và yêu cầu hủy được bảo vệ bởi cùng một lock. Không giữ lock qua `await`; continuation chỉ được lấy ra một lần khi tác vụ kết thúc.

## Kiểm tra

`RecoveryTests` dừng ở từng ranh giới di chuyển tệp, rồi tạo recovery mới đọc trạng thái trên đĩa. Bao phủ receipt, runtime cũ/mới, xóa máy trước/sau commit, rollback gián đoạn, lỗi I/O rồi thử lại, nhật ký hỏng, symlink và khóa phiên.

`RuntimeDownloadTests` kiểm tra nối Range, If-Range, hủy, mở downloader mới, phản hồi 200/206/416, lỗi HTTP tạm thời, checksum, cache hỏng và symlink. Một test khởi động HTTP server Python chỉ trên localhost, đóng TCP sau 64 KiB dù Content-Length còn dữ liệu, rồi xác nhận yêu cầu tiếp theo bắt đầu đúng byte 65536 và archive cuối khớp checksum.

Chạy `bash scripts/test.sh`. Các test localhost cần môi trường cho phép mở socket. Test dùng dữ liệu tạm và không khởi động máy ảo của người dùng.

Tham khảo giao thức: [HTTP Semantics — Range và Content-Range](https://www.rfc-editor.org/rfc/rfc9110.html#name-range-requests), [URLSessionDataDelegate](https://developer.apple.com/documentation/foundation/urlsessiondatadelegate).
