# Nhachill SketchUp Plugin — Product Direction & Technical Brief

> Tài liệu định hướng chính thức dành cho team product, design, frontend, Ruby/SketchUp và backend. Đọc tài liệu này trước khi sửa kiến trúc, UI hoặc luồng API của plugin.

## 1. Tóm tắt sản phẩm

Nhachill SketchUp Plugin là một ứng dụng khách chạy trực tiếp trong SketchUp, giúp nhà thiết kế sử dụng các công cụ AI của Nhachill Studio mà không phải xuất ảnh, chuyển sang trình duyệt, tải ảnh lên và chuyển kết quả ngược lại thủ công.

Plugin không phải là một bản sao toàn bộ website và cũng không phải shortcut mở website. Plugin là một giao diện tác vụ chuyên biệt cho SketchUp, dùng chung tài khoản, catalog công cụ, preset, credits, render job và Project với Nhachill Studio thông qua API.

### Tuyên bố sản phẩm

> Từ góc nhìn đang mở trong SketchUp đến một phương án thiết kế AI có thể sử dụng được — trong một luồng liền mạch.

### Giá trị chính

- Giảm thao tác chuyển đổi giữa SketchUp, trình duyệt và ứng dụng xử lý ảnh.
- Giữ đúng góc camera, tỷ lệ và ngữ cảnh thiết kế của model.
- Cho phép thử nhiều công cụ AI ngay trên scene hiện tại.
- Tái sử dụng tài khoản, credits, phong cách và Project của Nhachill Studio.
- Hiển thị trạng thái render rõ ràng, tránh tình trạng spinner vô hạn hoặc không biết phiên đăng nhập còn hiệu lực hay không.

## 2. Phạm vi và nguyên tắc sản phẩm

### Trong phạm vi

- Đọc model/Scene/camera hiện tại từ SketchUp.
- Chụp viewport thành ảnh PNG.
- Chọn công cụ AI từ catalog Nhachill.
- Chọn preset phong cách, loại không gian và chất lượng.
- Nhập prompt bổ sung.
- Upload ảnh và tạo render job.
- Theo dõi job, hiển thị kết quả, lưu ảnh và gửi vào Project.
- Đăng nhập và quản lý trạng thái tài khoản trong plugin.
- Đồng bộ catalog/quota theo tài khoản.

### Ngoài phạm vi giai đoạn đầu

- Không copy toàn bộ dashboard Studio vào plugin.
- Không dùng website production làm giao diện chính của plugin.
- Không tự động render khi người dùng chưa xác nhận.
- Không lưu mật khẩu, OTP hoặc token trong file văn bản.
- Không thay đổi hình học model SketchUp ngoài những tính năng đã được người dùng xác nhận.
- Không xây một hệ thống credits riêng cho plugin.

### Nguyên tắc bắt buộc

1. **Native-first:** luồng chính phải chạy trong `UI::HtmlDialog`, không điều hướng dialog sang website.
2. **API là nguồn dữ liệu chung:** website và plugin dùng cùng backend, nhưng mỗi client có layout phù hợp.
3. **Không làm mất ngữ cảnh SketchUp:** người dùng luôn biết ảnh lấy từ Scene/camera nào.
4. **Trạng thái minh bạch:** mọi request có trạng thái rõ ràng: chưa đăng nhập, sẵn sàng, đang upload, đang xếp hàng, đang xử lý, hoàn thành hoặc lỗi.
5. **Không tiêu credits ngoài ý muốn:** trước khi tạo job cần hiển thị công cụ và chi phí ước tính.
6. **Graceful degradation:** mất mạng hoặc API lỗi không được làm treo SketchUp; người dùng vẫn có thể đóng plugin và tiếp tục làm việc.
7. **Dữ liệu động:** không hard-code danh sách công cụ/preset khi API đã hỗ trợ catalog metadata.

## 3. Người dùng mục tiêu và công việc cần hoàn thành

### Nhà thiết kế nội thất

Muốn thử nhanh nhiều mood/phong cách trên cùng một góc camera mà không phá model gốc.

### Kiến trúc sư

Muốn chuyển phác thảo, mặt bằng hoặc viewport thành hình trình bày để trao đổi với khách hàng.

### Studio/agency

Muốn lưu kết quả vào Project, giữ lịch sử và thống nhất công cụ giữa các thành viên.

### Job-to-be-done cốt lõi

> Khi tôi đang ở một Scene trong SketchUp, tôi muốn chụp góc nhìn, chọn một công cụ AI và nhận phương án thiết kế trong cùng cửa sổ để tiếp tục chỉnh sửa nhanh.

## 4. Luồng UX v0.6

```text
Mở plugin
  → Kiểm tra phiên
  → Đăng nhập/OTP nếu cần
  → Tải catalog + preset + room types + quota
  → Chọn Scene hoặc giữ viewport hiện tại
  → Chụp góc nhìn
  → Chọn công cụ
  → Chọn phong cách / không gian / chất lượng
  → Nhập yêu cầu
  → Xác nhận credits
  → Render ngay
  → Uploading → Queued → Processing
  → Hiển thị ảnh kết quả
  → Lưu ảnh / Mở ảnh / Gửi Project / Render lại
```

### 4.1. Trạng thái khởi động

- Hiển thị phiên bản plugin và trạng thái `SketchUp đã kết nối`.
- Gọi `nativeAuthStatus`.
- Nếu đã có session trong bộ nhớ: hiển thị email/trạng thái connected và tải catalog.
- Nếu chưa có session: vẫn cho xem catalog fallback, nhưng khóa Render và hiển thị nút Đăng nhập.
- Nếu API không phản hồi: hiển thị cảnh báo có thể thử lại, không chặn SketchUp.

### 4.2. Đăng nhập

Luồng hiện tại v0.6:

1. Người dùng nhập email và mật khẩu.
2. Plugin gọi `POST /api/auth/login`.
3. Nếu máy chủ yêu cầu 2FA, hiển thị form OTP.
4. Plugin gọi `POST /api/auth/login/verify-otp`.
5. Nhận access token trong bộ nhớ và phát sự kiện connected.
6. Tải catalog/quota.

Luồng production ưu tiên:

- OAuth Device Authorization hoặc PKCE.
- Plugin mở một URL ủy quyền ngắn trong trình duyệt hệ thống.
- Người dùng xác nhận tài khoản ở Nhachill.
- Plugin nhận mã thiết bị/token mà không cần xử lý mật khẩu trực tiếp.

### 4.3. Chụp góc nhìn

- Chụp camera active view hoặc Scene đã chọn.
- Tôn trọng aspect ratio đã chọn.
- Ảnh được ghi vào thư mục tạm của hệ điều hành.
- Preview được truyền sang UI bằng base64 chỉ để hiển thị.
- Chỉ upload ảnh khi người dùng nhấn Render.
- Khi camera, Scene, aspect ratio hoặc FOV thay đổi, preview cũ phải được đánh dấu stale hoặc xóa.

### 4.4. Chọn công cụ và cấu hình

Catalog trả về metadata. UI dựng form dựa trên metadata, ví dụ:

```json
{
  "code": "sketch_to_render",
  "name": "Phác thảo - Render",
  "description": "Chuyển phác thảo thành hình render chân thực.",
  "credit_cost": 20,
  "slot": "3d",
  "input": {
    "allows_style": true,
    "uses_room_type": true,
    "requires_image": true,
    "supports_prompt": true
  },
  "quality_tiers": ["standard", "pro"]
}
```

Quy tắc:

- Công cụ không hỗ trợ phong cách thì disable trường phong cách, không ẩn im lặng.
- Công cụ không hỗ trợ room type thì disable trường không gian.
- Công cụ miễn phí phải hiển thị `Miễn phí`.
- Công cụ tính credits phải hiển thị chi phí trước nút Render.
- Công cụ không nhận viewport phải chỉ rõ input cần thiết trong UI.

### 4.5. Render job

Khi người dùng bấm Render:

- Disable nút Render để chống submit trùng.
- Hiển thị ảnh snapshot và cấu hình đã gửi.
- Hiển thị chi phí/credits nếu API trả về.
- Emit trạng thái `uploading` ngay lập tức.
- Tạo job qua multipart request.
- Poll job theo chu kỳ, hoặc chuyển sang SSE/WebSocket khi backend hỗ trợ.
- Không dùng spinner vô hạn không có timeout.
- Khi hoàn thành, hiển thị ảnh và bật Lưu ảnh/Mở ảnh/Gửi Project.

### 4.6. Kết quả

Kết quả tối thiểu:

- Ảnh output.
- Tên công cụ/preset đã dùng.
- Job ID.
- Thời gian hoàn thành.
- Credits đã tiêu tốn nếu API cung cấp.
- Nút lưu ảnh PNG.
- Nút mở ảnh bằng trình duyệt hệ thống.

Giai đoạn tiếp theo:

- So sánh trước/sau.
- Render lại với thông số cũ.
- Gửi vào Project/Library.
- Đưa ảnh vào model như watermark, texture hoặc reference image.

## 5. Kiến trúc kỹ thuật

```text
SketchUp 2024+
  └─ Ruby extension host
      ├─ main.rb
      │   ├─ UI::HtmlDialog lifecycle
      │   ├─ Scene/camera/FOV/aspect ratio
      │   ├─ viewport capture
      │   └─ Ruby ↔ JavaScript callbacks
      ├─ native_api.rb
      │   ├─ auth/session
      │   ├─ catalog/quota
      │   ├─ multipart render
      │   ├─ job polling
      │   └─ result download
      └─ ui/
          ├─ index.html
          ├─ styles.css
          └─ app.js
                  │
                  ▼
          https://api.nhachill.ai
```

### 5.1. Ruby host

Ruby chịu trách nhiệm cho các việc cần quyền SketchUp hoặc file system:

- Tạo và quản lý `UI::HtmlDialog`.
- Đọc active model, Scene, camera, FOV và aspect ratio.
- Gọi `active_view.write_image`.
- Giữ capture path trong bộ nhớ.
- Gọi HTTP API không làm treo UI thread.
- Đưa callback về UI thread bằng `UI.start_timer`.
- Mở URL ngoài qua `UI.openURL` sau khi validate.
- Hiện save panel và ghi ảnh xuống file.

Không được gọi HTTP blocking trực tiếp trên UI thread. Mọi request mạng phải chạy background thread và bắt lỗi đầy đủ.

### 5.2. HTML/JavaScript UI

UI chịu trách nhiệm:

- Render dashboard và workbench.
- Quản lý form, filter, selected tool và modal.
- Hiển thị trạng thái event từ Ruby.
- Không tự gọi API production bằng `fetch` nếu request cần access token; Ruby host là lớp trung gian của v0.6.
- Không lưu password, OTP hoặc token vào `localStorage`.

### 5.3. Callback contract hiện tại

#### UI → Ruby

| Callback | Ý nghĩa |
|---|---|
| `appReady` | UI đã load, yêu cầu bootstrap |
| `capture` | Chụp viewport hiện tại |
| `nativeAuthStatus` | Kiểm tra session trong bộ nhớ |
| `nativeLogin` | Gửi email/password |
| `nativeVerifyOtp` | Gửi OTP |
| `nativeLogout` | Đăng xuất |
| `nativeLoadCatalog` | Tải workflows/presets/rooms/quota |
| `nativeRender` | Tạo render job |
| `nativeSaveResult` | Tải output URL và lưu qua save panel |
| `openExternalUrl` | Mở HTTPS URL đã validate |
| `openStudio` | Mở website Studio có chủ đích |

#### Ruby → UI

| Event | Payload tối thiểu |
|---|---|
| `bootstrap` | `version`, `platform`, `sketchupVersion`, aspect/FOV |
| `capture` | `imageBase64`, `mimeType`, `width`, `height`, `sceneIndex` |
| `nativeAuth` | `state`, `email` |
| `nativeAuthError` | `message`, HTTP status nếu có |
| `nativeCatalog` | `workflows`, `presets`, `roomTypes`, `quota` |
| `nativeCatalogError` | `message` |
| `nativeJob` | `id`, `status`, `progress`, `outputUrl`, `error` |
| `nativeSaved` | `path` |
| `nativeSaveError` | `message` |
| `error` | `message` |

Các tên trạng thái backend phải được normalize về nhóm UI:

```text
uploading
queued
processing
done
failed
```

Ví dụ `completed`, `success`, `succeeded` đều quy về `done`; `error`, `cancelled`, `canceled` quy về `failed`.

## 6. API contract đề xuất

### Endpoint đang dùng v0.6

```text
POST /api/auth/login
POST /api/auth/login/verify-otp
GET  /api/render/workflows
GET  /api/render/presets
GET  /api/render/room-types
GET  /api/render/quota
POST /api/render/generate
GET  /api/render/jobs/:jobId
```

### Multipart generate

Các field hiện tại:

```text
slot
mode
workflow_code
image
preset_id                 (optional)
custom_prompt             (optional)
room_type                 (optional)
design_name               (optional)
quality_tier              (optional)
```

### API namespace nên có cho production

```text
POST /api/plugin/auth/device
POST /api/plugin/auth/token
POST /api/plugin/auth/refresh
GET  /api/plugin/me
GET  /api/plugin/catalog
GET  /api/plugin/quota
POST /api/plugin/renders
GET  /api/plugin/renders/:id
POST /api/plugin/projects/:id/assets
```

API nên trả về metadata nhất quán, có `id/code`, label, description, credit cost, input capabilities, supported modes và quality tiers. Không nên bắt plugin đoán field dựa trên tên công cụ.

## 7. Typography và UI design system

Dùng đúng bộ font Nhachill:

```html
Momo Trust Sans
Momo Trust Display
Momo Signature
```

- `Momo Trust Sans`: 80% UI, navigation, forms, cards, buttons, descriptions.
- `Momo Trust Display`: tiêu đề chính, section title, modal title và editorial moments.
- `Momo Signature`: chỉ dùng cho quote/signature/curated-by trong tương lai; không dùng cho button hay body.

Phân bổ weight:

- 200: metadata/timestamp.
- 300: caption/mô tả phụ.
- 400: body.
- 500: button/card title.
- 600: active/tab/important label.
- 700–800: chỉ dùng rất hạn chế cho số liệu nổi bật.

Giao diện cần giữ tinh thần dark premium, cyan/mint accent, khoảng thở rộng và hierarchy rõ. Không biến plugin thành bản dashboard dày đặc như website; workbench render phải là khu vực ưu tiên.

## 8. Bảo mật và quyền riêng tư

### Bắt buộc

- Không ghi password/OTP/token vào log.
- Không đưa token vào URL.
- Không lưu session lâu dài trong file nếu chưa có cơ chế mã hóa an toàn.
- Chỉ mở URL HTTPS và chặn scheme/file/localhost không cần thiết.
- Xóa/ghi đè ảnh tạm khi job kết thúc hoặc dialog đóng, theo chính sách retention.
- Không upload ảnh nếu người dùng chưa bấm Render.
- Hiển thị thông báo khi thao tác sẽ tiêu credits.
- Xử lý HTTP 401 bằng cách chuyển về signed out và yêu cầu đăng nhập lại.

### Production authentication

Email/password trực tiếp chỉ là giải pháp cầu nối v0.6. Bản phát hành rộng cần Device Authorization/PKCE, refresh token ngắn hạn, revoke device và quản lý phiên từ tài khoản Nhachill.

## 9. Xử lý lỗi và khả năng phục hồi

Các lỗi phải có thông báo có hành động:

| Lỗi | Thông báo/hành động |
|---|---|
| Chưa đăng nhập | “Đăng nhập để tải công cụ và render” + nút Đăng nhập |
| 401 | Xóa session, yêu cầu đăng nhập lại |
| 403/credits | Hiển thị quota/credits và không retry tự động |
| 413 | Gợi ý giảm kích thước ảnh/chất lượng |
| 429 | Hiển thị retry-after nếu có |
| Timeout | Cho phép thử lại, không tạo job trùng mù quáng |
| Job failed | Hiển thị lỗi backend, giữ lại capture để retry |
| Mất mạng | Hiển thị offline, không khóa thao tác SketchUp khác |
| Kết quả URL hết hạn | Cho phép tải lại job hoặc báo cần tạo link mới |

Không dùng retry vô hạn. Poll job cần giới hạn thời gian, ví dụ 10–15 phút tùy loại công cụ, sau đó chuyển sang timeout có nút kiểm tra lại.

## 10. Roadmap

### V0.6 — Native render loop

- UI workbench trong SketchUp.
- Capture viewport.
- Login/OTP tạm thời.
- Catalog, preset, room type, quota.
- Multipart render và polling job.
- Hiển thị/lưu output.

### V0.7 — Authentication production

- Device Authorization/PKCE.
- Refresh/revoke token.
- Session status rõ ràng.
- Đồng bộ profile và workspace.

### V0.8 — Project và history

- Chọn Project.
- Gửi ảnh vào Project/Library.
- Lịch sử job.
- Render lại.
- Lưu cấu hình thành preset cá nhân.

### V0.9 — SketchUp workflow sâu hơn

- Render hàng loạt nhiều Scene.
- Scene queue và batch progress.
- Chọn vùng/đối tượng làm mask.
- Đưa output vào model dưới dạng reference/texture.

### V1.0 — Production distribution

- OAuth hoàn chỉnh.
- Ký extension và update an toàn.
- Analytics có consent.
- Crash/error reporting không chứa dữ liệu nhạy cảm.
- Hỗ trợ ổn định SketchUp 2024+.

## 11. Cấu trúc repo đề xuất

```text
nhachill-sketchup-plugin/
├─ README.md
├─ docs/
│  └─ NHACHILL_SKETCHUP_PLUGIN_DIRECTION.md
├─ scripts/
│  └─ build.ps1
├─ src/
│  ├─ nhachill_studio.rb
│  └─ nhachill_studio/
│     ├─ main.rb
│     ├─ native_api.rb
│     ├─ auth.rb
│     ├─ remote_bridge.rb
│     ├─ version.rb
│     ├─ icons/
│     └─ ui/
│        ├─ index.html
│        ├─ app.js
│        └─ styles.css
└─ dist/
   └─ Nhachill_Studio_vX.Y.Z.rbz
```

`remote_bridge.rb` có thể giữ để tương thích prototype cũ, nhưng không được trở thành đường đi chính của native render. Mọi feature mới cần ưu tiên `native_api.rb` hoặc một service adapter tương đương.

## 12. Quy tắc triển khai cho agent/team dev

1. Trước khi sửa, đọc file này và xác định feature thuộc luồng nào.
2. Không thêm navigation website vào flow native để “chữa cháy”. Nếu API thiếu, ghi rõ blocker và tạo adapter/mock có giới hạn.
3. Không hard-code catalog nếu có thể lấy từ API.
4. Không chạy network blocking trên UI thread.
5. Mọi callback mới phải cập nhật bảng contract và có event lỗi tương ứng.
6. Mọi form phải có disabled/loading/error/success state.
7. Mọi thay đổi UI cần kiểm tra ở kích thước HtmlDialog khoảng 1060×680 và 1420×860.
8. Mọi thay đổi Ruby/API phải tăng patch/minor version phù hợp và build RBZ.
9. Không gửi render thật trong CI hoặc test tự động nếu có nguy cơ tiêu credits.
10. Không commit token, password, ảnh người dùng hoặc file tạm.

## 13. Definition of Done

Một feature được coi là hoàn thành khi:

- Luồng UI có trạng thái loading, empty, success và error.
- Ruby callback không làm treo SketchUp.
- API error được chuyển thành thông báo dễ hiểu.
- Không có callback name lệch giữa JS và Ruby.
- Không có credential/PII trong log hoặc source.
- `node --check src/nhachill_studio/ui/app.js` chạy thành công.
- RBZ build thành công và có đúng loader + plugin directory ở root archive.
- Giao diện được kiểm tra ở cửa sổ nhỏ và lớn.
- README/version/changelog được cập nhật.
- Có hướng dẫn test thủ công và nêu rõ thao tác nào tiêu credits.

## 14. Checklist kiểm thử v0.6

### UI

- [ ] Mở plugin khi chưa đăng nhập.
- [ ] Mở/đóng modal đăng nhập.
- [ ] Login lỗi hiển thị rõ.
- [ ] OTP lỗi và thành công.
- [ ] Catalog load thành công và fallback khi lỗi.
- [ ] Search/filter tool.
- [ ] Chụp ảnh preview.
- [ ] Form disable đúng theo capability của tool.
- [ ] Progress không quay vô hạn.
- [ ] Kết quả hiển thị, lưu ảnh và mở ảnh.

### SketchUp host

- [ ] Model không có Scene.
- [ ] Model có nhiều Scene.
- [ ] Đổi Scene trước khi capture.
- [ ] Đổi aspect ratio/FOV.
- [ ] Đóng dialog khi request đang chạy.
- [ ] Mở lại plugin sau khi đóng.
- [ ] Mất mạng trong lúc catalog/render/poll.
- [ ] HTTP 401/403/429/5xx.

### Packaging

- [ ] Version Ruby, loader và UI khớp nhau.
- [ ] Build RBZ sạch.
- [ ] Archive có đúng cấu trúc.
- [ ] Không chứa token, ảnh tạm hoặc file phát triển.
- [ ] Cài được qua Extension Manager.

## 15. Các quyết định còn cần xác nhận với backend/product

- Tên chính thức và schema của catalog endpoint production.
- Có hỗ trợ Device Authorization/PKCE hay chưa.
- Job status/output URL chuẩn cuối cùng.
- Cơ chế upload ảnh lớn: multipart trực tiếp hay presigned URL.
- Quota response chuẩn và cách hiển thị credits.
- API gửi asset vào Project.
- Thời gian sống của output URL.
- Chính sách xóa ảnh tạm và retention.
- Danh sách công cụ được phép chạy từ SketchUp.
- Có cho phép batch render và mức giới hạn concurrency hay không.

## 16. Kết luận

Nhachill SketchUp Plugin nên được phát triển như một native client nhỏ, tập trung vào một nhiệm vụ có giá trị cao: **camera SketchUp → cấu hình AI → render → kết quả**. Website Nhachill Studio vẫn là nơi khám phá, quản lý Project, thanh toán và các workflow sâu; plugin là nơi thực thi nhanh ngay trong ngữ cảnh model.

Mọi quyết định kỹ thuật mới cần bảo vệ nguyên tắc này: không bắt nhà thiết kế rời SketchUp cho những thao tác mà plugin có thể hoàn thành trực tiếp, nhưng cũng không biến plugin thành một bản sao khó bảo trì của website.
