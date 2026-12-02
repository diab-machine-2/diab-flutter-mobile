# Checklist Docosan trước khi phát hành app DiaB 2.7.0

Gửi: Docosan (BE và người phụ trách dữ liệu), PO DiaB.
Cập nhật: 30/11/2026.
Chi tiết kỹ thuật, request mẫu và script kiểm: [docosan-utility-clinic-booking-request.md](docosan-utility-clinic-booking-request.md).

## Mục tiêu

Trên production, trong luồng **Tiện ích → Khám tại phòng khám** của app DiaB, người dùng chọn nhu cầu khám nào cũng ra **phòng khám 816** và đặt được lịch. Cơ xương khớp **không** hiện ở Tiện ích (app ẩn qua Remote Config), nhưng **vẫn hiện** ở luồng Quyền lợi.

Hiện trạng trên production (kiểm ngày 30/11/2026):
- 7/10 nhu cầu bị chặn vì `id = 0`.
- 3 nhu cầu còn lại (id 2, 29, 42) không ra phòng khám nào.

Luồng Quyền lợi đang chạy đúng.

## A. Bắt buộc trước khi phát hành

Không xong thì luồng Tiện ích trên production không đặt được lịch.

### A1. Đưa danh sách 12 nhu cầu khám lên production (code)

- [ ] Cherry-pick **riêng** thay đổi `DIAB_SPECIALTY_LIST` (12 mục, có `code`) và dòng `'code' => $s['code']` trong `diabDiseasesConfiguration()` (`DiseasesController.php`) từ nhánh `update/diab-booking-flow` (commit `79dcb64`). Không kéo theo code khác của nhánh đó.
- [ ] Tạo MR vào nhánh staging, review, deploy staging.
- [ ] Tạo MR vào `master`, review, deploy production.

Danh sách đích:

| code | Nhu cầu | id | | code | Nhu cầu | id |
|---|---|---|---|---|---|---|
| `dinh-duong` | Dinh dưỡng | 4 | | `rlch` | Rối loạn chuyển hoá | 17 |
| `van-dong` | Vận động | 32 | | `tha` | Tăng huyết áp | 29 |
| `tcbp` | Thừa cân/Béo phì | 49 | | `tm` | Tim mạch | 29 |
| `tt` | Tinh thần | 24 | | `tmt` | Thận mạn tính | 42 |
| `tdtd` | Tiền đái tháo đường | 17 | | `cxk` | Cơ xương khớp | 2 |
| `dtd` | Đái tháo đường | 17 | | | | |
| `dtdtk` | Đái tháo đường thai kỳ | 17 | | | | |

Mọi mục giữ `clinic_ids` và `telemedicine_clinic_ids` là `[1671]`. Phải có tên tiếng Anh khi gọi `language=en`. **Giữ** mục Cơ xương khớp, vì luồng Quyền lợi vẫn dùng.

### A2. Gắn chuyên khoa cho phòng khám 816 rồi cập nhật index tìm kiếm (dữ liệu)

- [ ] **Staging:** thêm `clinic_specialty` cho 816 với id **24, 29, 32, 42** (đã có 4, 17, 49).
- [ ] **Production:** thêm `clinic_specialty` cho 816 với id **4, 24, 29, 32, 42** (đã có 17, 49).
- [ ] **Không** gắn id 2 (Cơ xương khớp) cho 816.
- [ ] Sau khi thêm, cập nhật index phòng khám 816 theo engine đang bật ở từng môi trường: Algolia `update_index('clinic', 816)` hoặc Elasticsearch `updateIndex('clinic', 816)`.

```sql
INSERT INTO clinic_specialty (clinic_id, specialty_id, is_primary)
SELECT 816, s.id, 0 FROM specialty s
WHERE s.id IN (4, 17, 24, 29, 32, 42, 49)
  AND NOT EXISTS (SELECT 1 FROM clinic_specialty cs
                  WHERE cs.clinic_id = 816 AND cs.specialty_id = s.id);
-- Kiểm: phải thấy đủ 4, 17, 24, 29, 32, 42, 49
SELECT specialty_id FROM clinic_specialty WHERE clinic_id = 816 ORDER BY specialty_id;
```

Nếu bảng có cột `created_at`/`updated_at` bắt buộc thì thêm `NOW()` cho khớp schema.

### A3. Kiểm sau khi deploy (làm trên staging trước, rồi production)

- [ ] `GET api/diseases-configuration-diab?language=vi` trả 12 mục, mọi mục có `code` và `id` khác 0.
- [ ] `POST api/seo-static-link-multi` với `specialty` lần lượt là 4, 17, 24, 29, 32, 42, 49 đều trả `data.providers` **có 816**, cả khi có và không có `lat`/`lng`.
- [ ] `POST api/seo-static-link-multi-diab` với `clinic_ids: ["1671"]` vẫn trả 1671 (luồng Quyền lợi không bị ảnh hưởng).
- [ ] Phòng khám 816 có lịch trống trong 7 ngày tới cho cả khám tại phòng khám và khám từ xa.
- [ ] Gửi output script kiểm (mục 4 của tài liệu chi tiết) cho team DiaB.

## B. Nên làm trước khi phát hành (bảo mật thanh toán)

Không chặn việc phát hành app, nhưng đây là lỗ hổng: có thể đặt miễn phí dịch vụ có phí.

### B1. Server tự kiểm giá ở `create-order-partner`

- [ ] Trong `InvoiceService`, từ chối `api/payment/create-order-partner` khi `payment_type` là `local_banking` (hoặc free) mà tổng tiền **sau voucher hợp lệ** > 0.
- [ ] **Không** áp chặn này cho `api/doctors/patient-appointments-partner-diab` và `api/doctors/patient-appointments-partner`: khám tại phòng khám theo thiết kế không thanh toán trong app.
- [ ] Unit test cho 3 trường hợp:
  - [ ] Gửi `services` (không có `sale_services`) ở phòng khám có voucher thì tính **giá thường**.
  - [ ] `local_banking` với dịch vụ có giá > 0, không có `sale_services`, thì **bị từ chối**.
  - [ ] `sale_services` hợp lệ có `price_discount = 0` (voucher 100%) với `local_banking` thì **được chấp nhận** (luồng Quyền lợi).

### B2. Sửa giá thường của dịch vụ khám từ xa ở 1671

- [ ] Dịch vụ 233173 "Khám và tư vấn" của 1671 đang ghi `from_price = 0` trong `service_list`, nhưng giá gốc trong `sale_service_list` là 350.000đ. PO xác nhận giá thường, Docosan sửa trên production.
- [ ] Nhờ Docosan thêm voucher (`sale_service_list`) cho 1671 trên **staging**, để team DiaB test được luồng voucher của Quyền lợi. Staging hiện không có voucher nào.

## C. Việc bên DiaB (để Docosan nắm)

- [x] Remote Config `BOOKING_SPECIALTY_LIST` có khoá `utility_at_clinic` (không có `cxk`). **Đã thêm.**
- [x] App 2.7.0 sửa luồng khám từ xa:
  - Tiện ích chỉ hiện dịch vụ từ xa.
  - Tổng tiền 0đ thì không mở VNPay.
  - Voucher giảm một phần thì thu đúng `price_discount` và giữ `sale_services`.
- [ ] **DiaB BE:** merge `fix/home-api-notes` (3 API `my-benefit/booking-check`, `booking-use`, hoàn lượt) vào `main`, deploy staging và production. Staging hiện trả 404.
- [ ] **VNPay sandbox:** merchant `FVV111X` báo "Website này chưa được phê duyệt", nên chưa test được thanh toán trên staging. Người quản lý tài khoản VNPay cần kiểm (duyệt merchant, đăng ký return URL `demo.ladipage.diab.vn`).

## D. Cần PO và Docosan xác nhận

Không chặn release.

- [ ] 816 (chi nhánh Sun Avenue) và 1671 (cụm DiaB) là cùng cơ sở: giữ hai id riêng cho hai luồng, hay gộp làm một?
- [ ] 4 nhu cầu dùng chung id 17 và 2 nhu cầu dùng chung id 29 là cố ý? Chọn nhu cầu nào trong nhóm cũng ra cùng danh sách phòng khám.
- [ ] Trên production có phòng khám test nào cần ẩn khỏi kết quả tìm kiếm không?
- [ ] Luồng Quyền lợi · tại phòng khám: app tự gắn voucher đầu tiên của phòng khám vào `sale_services` chỉ để Docosan nhận diện lịch thuộc gói. Docosan xác nhận việc này không làm phát sinh thu phí.

## Thứ tự thực hiện

1. Làm A1 và A2 trên **staging**, chạy A3 trên staging.
2. Team DiaB test app 2.7.0 trên staging.
3. Làm A1 và A2 trên **production**, chạy A3 trên production.
4. Phát hành app 2.7.0.
5. B1, B2 và các việc DiaB BE ở mục C làm song song, càng sớm càng tốt.
