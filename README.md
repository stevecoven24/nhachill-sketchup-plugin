# Nhachill Studio for SketchUp

Plugin Nhachill Studio chạy trực tiếp trong SketchUp. Phiên bản `0.6.1` triển khai luồng native và bộ typography Nhachill với Momo Trust Sans, Momo Trust Display và Momo Signature.

Tài liệu định hướng đầy đủ cho team dev: [docs/NHACHILL_SKETCHUP_PLUGIN_DIRECTION.md](docs/NHACHILL_SKETCHUP_PLUGIN_DIRECTION.md).

## Luồng v0.6

1. Đăng nhập tài khoản Nhachill trong plugin và nhập OTP nếu được yêu cầu.
2. Plugin tải danh mục workflow, preset, loại phòng và quota từ `api.nhachill.ai`.
3. Chụp góc nhìn SketchUp hiện tại ở tỷ lệ 16:9.
4. Chọn công cụ, phong cách, loại phòng, chất lượng và nhập yêu cầu thiết kế.
5. Nhấn **Render ngay** để upload viewport và tạo render job.
6. Plugin theo dõi job cho đến khi hoàn thành.
7. Xem kết quả ngay trong plugin, mở ảnh gốc hoặc lưu xuống máy.

Giao diện plugin không nhúng và không chuyển hướng sang website khi chọn công cụ. Nút **Mở Studio** là hành động riêng, dùng để mở website trong trình duyệt hệ thống.

## Chức năng

- Menu và toolbar `Nhachill Studio`.
- Giao diện Công cụ theo nhận diện Nhachill Studio.
- Đăng nhập email/mật khẩu và xác nhận OTP.
- Tải catalog workflow, preset, room type và quota theo tài khoản.
- Chụp viewport SketchUp thành PNG.
- Gửi multipart render request đến Nhachill API.
- Poll trạng thái render job và hiển thị ảnh kết quả.
- Mở hoặc tải ảnh kết quả về máy.
- Tìm kiếm và lọc danh mục công cụ.

Mật khẩu và OTP không được ghi ra file hoặc SketchUp Preferences. Access token của v0.6 chỉ tồn tại trong bộ nhớ và sẽ mất khi đóng SketchUp. Trước khi phát hành production nên thay đăng nhập trực tiếp bằng OAuth Device Authorization/PKCE.

## Cài đặt

1. Mở `Window → Extension Manager` trong SketchUp.
2. Chọn `Install Extension`.
3. Chọn `dist/Nhachill_Studio_v0.6.1.rbz`.
4. Cho phép cài extension nếu SketchUp hỏi xác nhận.
5. Khởi động lại SketchUp một lần vì v0.6 thay đổi cầu nối Ruby.
6. Mở `Extensions → Nhachill Studio` hoặc dùng toolbar.

## Kiểm thử thủ công

1. Mở một model SketchUp và đặt camera vào góc cần render.
2. Mở Nhachill Studio và đăng nhập.
3. Xác nhận plugin tải được credits và danh mục công cụ.
4. Nhấn `Chụp góc nhìn` và kiểm tra preview.
5. Chọn `Phác thảo - Render`, phong cách và loại phòng phù hợp.
6. Nhập prompt rồi nhấn `Render ngay`.
7. Kiểm tra trạng thái tải ảnh, xếp hàng, xử lý và hoàn thành.
8. Nhấn `Lưu ảnh` và kiểm tra file kết quả.

Lưu ý: bước render thật có thể tiêu tốn credits của tài khoản.

## Build RBZ

Chạy từ PowerShell:

```powershell
./scripts/build.ps1
```

Gói RBZ phải có đúng hai mục ở thư mục gốc:

```text
nhachill_studio.rb
nhachill_studio/
```

## Giai đoạn sau v0.6

- OAuth Device Authorization/PKCE và refresh token.
- Chọn Project và gửi kết quả vào Library.
- Lịch sử render, render lại và nhiều Scene.
- Form công cụ hoàn toàn metadata-driven.
- Material/texture và mask theo đối tượng SketchUp.
- Ký extension và cơ chế cập nhật an toàn.

