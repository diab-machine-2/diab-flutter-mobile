# Redesign Home: API đặt khám cần sẵn sàng trên production

Gửi: DiaB Backend, Docosan
Cập nhật: 30/11/2026
Nguồn: [DiaB Docosan API Notes](https://claude.ai/artifact/GWqH5M3BkK9Wms7YWrvNJZ) (kiểm lần cuối 10/11/2026), [DiaB Home API Notes](https://claude.ai/artifact/F2A9BxiESNT84v2HLz2mRn) (mục BE-7, BE-8), mã nguồn app nhánh `merge/improve-into-dev`.

Tài liệu này gom các API mà luồng đặt khám của bản redesign Home gọi tới, chia theo tính năng, và ghi rõ API nào **phải deploy hoặc cấu hình trên production** trước khi phát hành app.

- **Docosan**: `https://api.docosan.com/api/...`. App gọi thẳng, không đi qua DiaB Backend.
- **DiaB Backend**: `https://api.diab.com.vn/App/...`.

---

## 1. Việc chặn release (phải xong trên production trước khi phát hành app)

| # | Bên làm | API | Việc cần làm trên prod | Tính năng bị ảnh hưởng | Hiện trạng |
|---|---|---|---|---|---|
| 1 | Docosan | `GET api/diseases-configuration-diab?language=vi\|en` | **BE-5.** Deploy cấu hình đang có trên staging lên prod: đủ 12 nhu cầu theo Figma, mỗi mục có `code` và `id` khác 0, bỏ "Dạ dày/Tiêu hóa", thêm "Dinh dưỡng" và "Vận động", có đủ tên tiếng Anh, mỗi mục có `clinic_ids` / `telemedicine_clinic_ids` không rỗng. | Màn "Chọn nhu cầu khám" của cả 2 luồng: Quyền lợi (khám tại phòng khám và khám từ xa) và Tiện ích (khám tại phòng khám). | Staging đạt. **Prod chưa deploy** (09/11): 11 mục, 8 mục có `id = 0`, chưa có `code`. App chặn các mục `id = 0` và hiện "Chưa có nơi khám phù hợp yêu cầu". |
| 2 | Docosan | `POST api/seo-static-link-multi` | **BE-9.** Gắn phòng khám cho **Thận mạn tính (id 42)**. Trên prod, cấu hình specialty id và phòng khám giống staging. | Tiện ích → Khám tại phòng khám → danh sách "Chọn nơi khám" sau khi chọn nhu cầu. | Staging: 7/8 specialty id có phòng khám. **id 42 trả 0 phòng khám.** |
| 3 | DiaB BE | `GET/POST/DELETE App/UserBundleOrders/my-benefit/booking-*` | **BE-7.** Deploy lên prod 3 API kiểm, trừ và hoàn lượt đặt khám (chi tiết ở mục 3.1). | Quyền lợi: chặn đặt lịch khi hết lượt, trừ lượt sau khi đặt, hoàn lượt khi huỷ. | Đạt trên staging (09/11) và dev (12/11). **Cần xác nhận đã có trên prod.** Nếu prod trả 404, app quay về `use-service` (chỉ trừ lượt, không kiểm lượt trước và không hoàn lượt). |

---

## 2. API theo từng tính năng

Cột "Thay đổi cho release" có 3 giá trị:
- **Mới / Đổi**: API mới hoặc có thay đổi cho release này, cần deploy prod.
- **Cấu hình**: code không đổi nhưng dữ liệu hoặc cấu hình trên prod phải đúng.
- **Giữ nguyên**: chỉ cần hoạt động như hiện tại.

### 2.1. Dùng chung cho cả 4 luồng

| Mục đích | Method | Endpoint | Bên | Thay đổi cho release |
|---|---|---|---|---|
| Kiểm tra số điện thoại đã có tài khoản Docosan chưa | GET | `api/is-exist-user?phone_number=` | Docosan | Giữ nguyên |
| Tạo tài khoản Docosan và lấy token (khi app chưa có token) | POST | `api/register-internal` | Docosan | Giữ nguyên |
| Lịch sử lịch hẹn | GET | `api/patients/my-appointment-partner?page=` | Docosan | Giữ nguyên |
| Chi tiết lịch hẹn | GET | `api/patients/my-appointment-detail?appointment_id=` | Docosan | Giữ nguyên |
| Huỷ lịch | POST | `api/patients/cancel-appointment` | Docosan | Giữ nguyên |
| Đổi lịch | POST | `api/patients/reschedule-apt` | Docosan | Giữ nguyên |
| Chi tiết phòng khám | GET | `api/clinics/profile?id=` | Docosan | Giữ nguyên |

Header mọi request Docosan: `Authorization: Bearer <docosan token>`, `x-api-key: <organization key>`, `User-Agent: Mobile`, `Content-Type: application/json; charset=UTF-8`.

### 2.2. Quyền lợi (Benefit) · Khám tại phòng khám

| Bước | Method | Endpoint | Bên | Thay đổi cho release |
|---|---|---|---|---|
| Kiểm tra gói còn hiệu lực | GET | `App/UserBundleOrders/my-benefit` | DiaB | Giữ nguyên |
| Kiểm tra lượt còn lại | GET | `App/UserBundleOrders/my-benefit/booking-check?mode=offline` | DiaB | **Mới** (BE-7) |
| Danh sách nhu cầu khám | GET | `api/diseases-configuration-diab?language=` | Docosan | **Cấu hình** (BE-5) |
| Danh sách phòng khám của gói | POST | `api/seo-static-link-multi-diab` | Docosan | **Cấu hình**: phòng khám trong `clinic_ids` phải có dịch vụ và lịch trống |
| **Tạo lịch** | POST | `api/doctors/patient-appointments-partner-diab` | Docosan | Giữ nguyên. Body có `branch_id`, `payment_info.services` rỗng |
| Trừ lượt | POST | `App/UserBundleOrders/my-benefit/booking-use?mode=offline&appointmentId=` (body `{}`) | DiaB | **Mới** (BE-7) |
| Hoàn lượt khi huỷ | DELETE | `App/UserBundleOrders/my-benefit/booking-use/{appointmentId}` | DiaB | **Mới** (BE-7) |

### 2.3. Quyền lợi (Benefit) · Khám từ xa

| Bước | Method | Endpoint | Bên | Thay đổi cho release |
|---|---|---|---|---|
| Kiểm tra gói, kiểm tra lượt | GET | `my-benefit`, `my-benefit/booking-check?mode=online` | DiaB | `booking-check` **Mới** (BE-7) |
| Danh sách nhu cầu khám | GET | `api/diseases-configuration-diab?language=` | Docosan | **Cấu hình** (BE-5) |
| Danh sách phòng khám từ xa của gói | POST | `api/seo-static-link-multi-diab` | Docosan | **Cấu hình**: phòng khám trong `telemedicine_clinic_ids` có dịch vụ (`sale_service_list` khi có voucher) và lịch trống |
| **Tạo lịch** | POST | `api/payment/create-order-partner` | Docosan | Giữ nguyên. `doctor_id: 0`, `booking_for_clinic: 1`. Dịch vụ miễn phí (voucher 100%) thì `payment_type: "local_banking"`, không qua VNPay |
| Thanh toán (chỉ khi có phí) | | Xem mục 2.6 | DiaB | Giữ nguyên |
| Trừ lượt, hoàn lượt | POST / DELETE | `my-benefit/booking-use…` với `mode=online` | DiaB | **Mới** (BE-7) |

### 2.4. Tiện ích (Chăm sóc hằng ngày) · Khám tại phòng khám

Dành cho mọi user, kể cả không có gói. Không kiểm tra hay trừ lượt.

| Bước | Method | Endpoint | Bên | Thay đổi cho release |
|---|---|---|---|---|
| Danh sách nhu cầu khám | GET | `api/diseases-configuration-diab?language=` | Docosan | **Cấu hình** (BE-5) |
| Tìm phòng khám theo nhu cầu | POST | `api/seo-static-link-multi` với `specialty = id` của nhu cầu, `kind: "clinic"` | Docosan | **Cấu hình** (BE-9): mọi specialty id phải ra phòng khám đặt được |
| Đánh giá phòng khám | POST | `api/clinics/rate?clinic_id=` | Docosan | Giữ nguyên |
| **Tạo lịch** | POST | `api/doctors/patient-appointments-partner` | Docosan | Giữ nguyên. Không có `branch_id` |
| Tạo lịch qua màn thanh toán (dịch vụ có phí) | POST | `api/payment/create-order-partner` (sau VNPay) | Docosan | Giữ nguyên |

### 2.5. Tiện ích (Chăm sóc hằng ngày) · Khám từ xa

Mở thẳng danh sách bác sĩ, không có bước chọn nhu cầu, nên không phụ thuộc BE-5 và BE-9.

| Bước | Method | Endpoint | Bên | Thay đổi cho release |
|---|---|---|---|---|
| Danh sách bác sĩ | POST | `api/partner-get-doctor-list` | Docosan | Giữ nguyên |
| Chi tiết bác sĩ | GET | `api/partner-doctor?id=` | Docosan | Giữ nguyên |
| Đánh giá bác sĩ | POST | `api/doctors/rate?doctor_id=` | Docosan | Giữ nguyên |
| Thanh toán | | Xem mục 2.6 | DiaB | Giữ nguyên |
| **Tạo lịch** | POST | `api/payment/create-order-partner` | Docosan | Giữ nguyên. `doctor_id` của bác sĩ, `booking_for_clinic: 0`, `payment_type: "vnpay_<loại thẻ>"` |

### 2.6. Thanh toán VNPay (khi lịch có phí)

| Bước | Method | Endpoint | Bên | Thay đổi cho release |
|---|---|---|---|---|
| Lưu giao dịch trước khi mở VNPay | POST | `/App/PaymentMethodVnpay` (form-data: `phoneNumber, accountId, vnpTmnCode, vnpAmount, vnpOrderInfo, vnpTxnRef, vnpSecureHash`) | DiaB | Giữ nguyên |
| Tra trạng thái giao dịch | GET | `App/PaymentMethodVnpay?txnRef=` | DiaB | Giữ nguyên |
| Gắn lịch hẹn vào giao dịch sau khi tạo lịch | PUT | `/App/PaymentMethodVnpay/update-by-refcode` (`appointmentId, refCode`) | DiaB | Giữ nguyên |

Nếu thanh toán bắt đầu từ luồng Quyền lợi, app gọi thêm `booking-use` sau khi tạo lịch thành công.

---

## 3. Chi tiết API mới

### 3.1. BE-7 · Kiểm, trừ và hoàn lượt đặt khám (DiaB)

`mode`: `offline` = khám tại phòng khám, `online` = khám từ xa.

| Method | Endpoint | Ghi chú |
|---|---|---|
| GET | `App/UserBundleOrders/my-benefit/booking-check?mode=` | Trả `{meta:{success}, data:{mode, allowed, isUnlimited, remaining, message}}`. Gói không giới hạn: `isUnlimited: true`. |
| POST | `App/UserBundleOrders/my-benefit/booking-use?mode=&appointmentId=` | Tham số nằm trên query, nhưng **bắt buộc** `Content-Type: application/json` và body `{}` (không có thì trả 415). Gọi lại cùng `appointmentId` không trừ thêm. |
| DELETE | `App/UserBundleOrders/my-benefit/booking-use/{appointmentId}` | Hoàn lượt khi huỷ. Id không tồn tại thì trả `success:false`. |

Lỗi trả HTTP 200 kèm `meta.success: false`.

### 3.2. BE-8 · Thông tin khách hàng khi tạo lịch: đã chốt, không cần đổi API

BE xác nhận chỉ cần **số điện thoại** để tra Bundle, Campaign, Gói chương trình và Công ty. Cả 3 API tạo lịch Docosan (`patient-appointments-partner`, `patient-appointments-partner-diab`, `create-order-partner`) đã gửi `patient_phone_number`. Docosan không cần thêm field.

Lưu ý cho bên tra cứu: user đăng nhập bằng Google / Apple mà chưa có số điện thoại thì số gửi đi là số user tự nhập. Cần so khớp cả dạng `+84…` và `0…`.

---

## 4. Cần xác nhận (không chặn release)

| # | Hỏi | Bên |
|---|---|---|
| 1 | 4 nhu cầu dùng chung `id 17` (Tiền ĐTĐ, ĐTĐ, ĐTĐ thai kỳ, Rối loạn chuyển hoá) và 2 nhu cầu dùng chung `id 29` (Tăng huyết áp, Tim mạch) có phải cố ý không? User chọn bất kỳ nhu cầu nào trong cùng nhóm sẽ thấy cùng một danh sách phòng khám. | Docosan |
| 2 | Có ẩn phòng khám test trên prod không (staging có 1632 "Dr Strange", 1626 "Dragon Ball" không có hình thức khám nào)? | Docosan |
| 3 | Khi nhận lịch có `sale_services`, Docosan có tự báo DiaB trừ lượt không? Nếu có thì app gọi thêm `booking-use` sẽ thành trừ 2 lần. | Docosan |
| 4 | `booking-use` có cập nhật `remainingQuantity` của item trong `GET my-benefit` không? Màn giới thiệu gói đọc số này. | DiaB BE |
| 5 | User free gọi `booking-check` nhận "Đã hết lượt đặt", nên app không phân biệt được "không có gói" với "hết lượt". Nhờ trả `message` hoặc mã riêng. | DiaB BE |
| 6 | `api/patients/reschedule-apt` có giữ thông tin khách hàng của lịch gốc không? | Docosan |

---

## 5. Kiểm tra trên prod sau khi deploy

- [ ] `GET api/diseases-configuration-diab?language=vi` và `?language=en` trả đủ 12 mục, có `code`, mọi `id` khác 0.
- [ ] Gọi `POST api/seo-static-link-multi` với từng specialty id (4, 32, 49, 24, 17, 29, 42, 2): id nào cũng có ít nhất 1 phòng khám đặt được.
- [ ] Mỗi nhu cầu trong `diseases-configuration-diab` có `clinic_ids` / `telemedicine_clinic_ids`. Gọi `POST api/seo-static-link-multi-diab` cho các phòng khám này thì trả phòng khám có dịch vụ và lịch trống.
- [ ] `GET App/UserBundleOrders/my-benefit/booking-check?mode=offline` trả 200 (không phải 404).
- [ ] Đặt thử 1 lịch cho mỗi luồng: Quyền lợi tại phòng khám, Quyền lợi từ xa, Tiện ích tại phòng khám, Tiện ích từ xa. Sau đó huỷ lịch và kiểm tra lượt được hoàn.

---

## Ngoài phạm vi

Luồng DSMES ("Tư vấn sức khỏe", `NavigatorName.dsmes_booking`) còn dùng `api/clinics/profile-clinic-diab`, `api/clinics/profile-clinic-diab-schedule` và `api/doctors/patient-appointments-partner`. Release này không thay đổi luồng DSMES.
