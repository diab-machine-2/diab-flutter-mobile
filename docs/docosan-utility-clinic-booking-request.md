# Yêu cầu Docosan: sửa luồng "Tiện ích → Khám tại phòng khám" của app DiaB trên production

Người nhận: agent (Claude) hoặc dev có quyền truy cập mã nguồn và dữ liệu Docosan.
Người yêu cầu: team app DiaB (mobile).
Ngày kiểm: 30/11/2026, trên app production 2.7.0 (nhánh `merge/improve-into-dev` của repo DiaB mobile) và gọi thẳng API Docosan.

## 1. Tóm tắt

Trên production, người dùng app DiaB vào **Chăm sóc hàng ngày → Khám tại phòng khám** và chọn một nhu cầu khám thì **không có nhu cầu nào ra được nơi khám**:

- 7/10 nhu cầu hiện trong app có `id = 0` trong cấu hình `diseases-configuration-diab`, app chặn và hiện "Chưa có nơi khám phù hợp yêu cầu".
- 3 nhu cầu còn lại có id thật (2, 29, 42), nhưng `POST api/seo-static-link-multi` trả **0 phòng khám**.

Luồng **Quyền lợi** vẫn chạy, vì nó lọc theo `clinic_ids` trong cấu hình (hiện đều là `[1671]`) qua `api/seo-static-link-multi-diab`, không phụ thuộc specialty id. **Không cần đổi luồng Quyền lợi.**

Để luồng Tiện ích **hiện được nơi khám**, việc cần làm nằm hoàn toàn ở phía Docosan (cấu hình và dữ liệu, có thể cả logic tìm kiếm). App không cần ra bản mới.

Về **thanh toán khi khám từ xa** (Quyền lợi miễn phí qua voucher, Tiện ích trả tiền qua VNPay), xem mục 7: có việc cho Docosan BE và việc cho app. Khám tại phòng khám không chọn dịch vụ và không thanh toán trong app, ở cả hai luồng.

## 2. Việc cần làm

### Việc 1. Deploy cấu hình nhu cầu khám từ staging lên production (BE-5)

API: `GET https://api.docosan.com/api/diseases-configuration-diab?language=vi` (và `language=en`)

| | Staging (đúng) | Production (hiện tại) |
|---|---|---|
| Số nhu cầu | 12 | 11 |
| Trường `code` | Có ở mọi mục | **Không có** |
| Mục có `id = 0` | Không có | **8 mục**: Thừa cân/Béo phì, Dạ dày/Tiêu hóa, Tăng huyết áp, Tiền ĐTĐ, ĐTĐ, Rối loạn chuyển hoá, Tinh thần, ĐTĐ thai kỳ |
| "Dạ dày/Tiêu hóa" | Đã bỏ | Còn |
| "Dinh dưỡng", "Vận động" | Có | **Chưa có** |

Cấu hình đích, lấy theo staging:

| code | Tên | specialty id |
|---|---|---|
| `dinh-duong` | Dinh dưỡng | 4 |
| `van-dong` | Vận động | 32 |
| `tcbp` | Thừa cân/Béo phì | 49 |
| `tt` | Tinh thần | 24 |
| `tdtd` | Tiền đái tháo đường | 17 |
| `dtd` | Đái tháo đường | 17 |
| `dtdtk` | Đái tháo đường thai kỳ | 17 |
| `rlch` | Rối loạn chuyển hoá | 17 |
| `tha` | Tăng huyết áp | 29 |
| `tm` | Tim mạch | 29 |
| `tmt` | Thận mạn tính | 42 |
| `cxk` | Cơ xương khớp | 2 |

Mọi mục giữ `clinic_ids` và `telemedicine_clinic_ids` không rỗng, hiện là `[1671]`, để luồng Quyền lợi không đổi. Phải có tên tiếng Anh khi gọi `language=en`.

App lọc và sắp xếp các nhu cầu theo `code`, dùng danh sách mặc định sau trong Remote Config `BOOKING_SPECIALTY_LIST`:

```json
{"at_clinic":["dinh-duong","van-dong","tcbp","tt","tdtd","dtd","dtdtk","rlch","tha","tm","tmt","cxk"],
 "telemedicine":["dinh-duong","van-dong","tcbp","tt","tdtd","dtd","dtdtk","rlch","tha","tm","tmt"]}
```

`code` phải khớp **chính xác** các giá trị trên (chữ thường).

### Việc 2. Mọi specialty id phải ra phòng khám đặt được khi tìm bằng `seo-static-link-multi` (BE-9)

Kết quả hiện tại với đúng request app gửi (mục 3). Số trong ngoặc là id phòng khám trả về:

| specialty id | Nhu cầu | Staging | Production |
|---|---|---|---|
| 2 | Cơ xương khớp | `[]` | `[]` |
| 4 | Dinh dưỡng | `[816]` | `[]` |
| 17 | Nhóm Đái tháo đường (4 nhu cầu) | `[816]` | `[816]` |
| 24 | Tinh thần | `[]` | `[]` |
| 29 | Tăng huyết áp, Tim mạch | `[]` | `[]` |
| 32 | Vận động | `[]` | `[]` |
| 42 | Thận mạn tính | `[]` | `[]` |
| 49 | Thừa cân/Béo phì | `[816]` | `[816]` |

Gửi kèm toạ độ (`lat=10.7769`, `lng=106.7009`) hay để trống thì kết quả như nhau.

**Yêu cầu (PO chốt 30/11/2026):** trên cả staging và production, chọn **bất kỳ nhu cầu nào** trong luồng Tiện ích cũng ra **phòng khám 816** "DiaB - Giải Pháp Toàn Diện…". Tức là `seo-static-link-multi` với mỗi id 4, 17, 24, 29, 32, 42, 49 phải trả `data.providers` **chứa 816**. Phòng khám 816 phải có dịch vụ và lịch trống để:
- tạo lịch tại phòng khám bằng `api/doctors/patient-appointments-partner`;
- tạo lịch khám từ xa bằng `api/payment/create-order-partner`.

Nếu kết quả có thêm phòng khám khác ngoài 816, cần báo lại để PO quyết định giữ hay ẩn.

**Cơ xương khớp (id 2):** PO muốn ẩn khỏi luồng Tiện ích. Docosan **không cần** xoá mục này khỏi `diseases-configuration-diab`, vì luồng Quyền lợi vẫn dùng. App sẽ ẩn bằng danh sách `code` trong Remote Config (xem mục 7.3, phần App). Docosan cũng không cần gắn 816 cho id 2.

Cần tìm hiểu trong mã nguồn Docosan:

1. `seo-static-link-multi` chọn phòng khám theo `specialty` thế nào? Qua bảng liên kết phòng khám–chuyên khoa, qua dịch vụ của phòng khám, hay qua index tìm kiếm (response có `attr.is_es`)? Có lọc theo đối tác hoặc tổ chức suy ra từ header `x-api-key` không?
2. Vì sao phòng khám **1671** "Trung tâm điều trị tích hợp cân nặng và bệnh mạn tính DiaB" (phòng khám của luồng Quyền lợi) **không** xuất hiện khi tìm theo bất kỳ specialty nào, trong khi **816** "DiaB - Giải Pháp Toàn Diện…" lại xuất hiện?
3. Cần thêm dữ liệu gì (gắn chuyên khoa cho phòng khám, dịch vụ, cập nhật index…) để mỗi id ở trên ra đúng phòng khám mong muốn.

## 3. Request app gửi (để tái hiện)

Header chung cho mọi request Docosan từ app:

```
x-api-key: <organization API key của DiaB; production và staging khác nhau>
User-Agent: Mobile
Content-Type: application/json; charset=UTF-8
Authorization: Bearer <docosan token của user>   (app gửi khi đã có token; các API ở đây vẫn trả 200 khi không có header này)
```

Tuyệt đối không ghi key thật vào file, log hay commit.

**Danh sách nhu cầu**

```
GET {host}/api/diseases-configuration-diab?language=vi
```

**Tìm phòng khám, luồng Tiện ích.** App gọi request này sau khi người dùng chọn một nhu cầu có `id != 0`:

```
POST {host}/api/seo-static-link-multi
{
  "type": "location", "language": "vi", "url_keywords": [],
  "specialty": "<id của nhu cầu, dạng chuỗi>",
  "name": "", "keyword": "", "page": "1", "sv_available": [], "sell_type": "",
  "parent_term": "", "lng": "<kinh độ hoặc rỗng>", "lat": "<vĩ độ hoặc rỗng>",
  "kind": "clinic", "timeframes": [], "clinic_types": [],
  "is_filter_distance": 1, "clinic_ids": []
}
```

App đọc danh sách phòng khám từ `data.providers`. Mảng rỗng thì app hiện "Chưa có nơi khám phù hợp yêu cầu".

**Tìm phòng khám, luồng Quyền lợi** (để tham khảo, hiện đang chạy đúng):

```
POST {host}/api/seo-static-link-multi-diab
(cùng body, nhưng "specialty": "<id>", "clinic_ids": ["1671"])
```

Host: production `https://api.docosan.com/`, staging `https://api.staging.docosan.com/`.

## 4. Tiêu chí hoàn thành

Chạy đủ trên **staging trước**, rồi mới trên **production**:

1. `diseases-configuration-diab?language=vi` trả đủ 12 mục như bảng ở Việc 1. Mọi mục có `code` đúng, `id != 0`, `clinic_ids` và `telemedicine_clinic_ids` không rỗng. `language=en` có tên tiếng Anh.
2. Với từng id 4, 17, 24, 29, 32, 42, 49: request ở mục 3 trả `data.providers` **có phòng khám 816**, cả khi có và không có `lat`/`lng`.
3. Với mỗi phòng khám trả về: `GET api/clinics/profile?id=<id>` trả đủ thông tin, và phòng khám có dịch vụ cùng khung giờ trống trong 7 ngày tới.
4. `seo-static-link-multi-diab` với `clinic_ids: ["1671"]` vẫn trả phòng khám 1671 cho mọi id (luồng Quyền lợi không bị ảnh hưởng).

Script kiểm nhanh bằng Node 18 trở lên, chỉ đọc. Key lấy từ biến môi trường `DOCOSAN_KEY`:

```js
// node check.js prod|staging
const env = process.argv[2] || 'staging';
const host = env === 'prod' ? 'https://api.docosan.com/' : 'https://api.staging.docosan.com/';
const H = { 'x-api-key': process.env.DOCOSAN_KEY, 'User-Agent': 'Mobile', 'Content-Type': 'application/json; charset=UTF-8' };
const body = (o) => JSON.stringify({ type: 'location', language: 'vi', url_keywords: [], specialty: '', name: '', keyword: '',
  page: '1', sv_available: [], sell_type: '', parent_term: '', lng: '', lat: '', kind: 'clinic', timeframes: [],
  clinic_types: [], is_filter_distance: 1, clinic_ids: [], ...o });
(async () => {
  const cfg = await (await fetch(host + 'api/diseases-configuration-diab?language=vi', { headers: H })).json();
  for (const s of cfg.data) {
    const r = await (await fetch(host + 'api/seo-static-link-multi', { method: 'POST', headers: H, body: body({ specialty: String(s.id) }) })).json();
    const ids = ((r.data || {}).providers || []).map((p) => p.id);
    const ok = s.code && s.id && s.clinic_ids?.length && s.telemedicine_clinic_ids?.length && ids.length;
    console.log(ok ? 'OK  ' : 'FAIL', `id=${s.id} code=${s.code} ${s.name} -> clinics [${ids}]`);
  }
})();
```

## 5. Câu hỏi cần Docosan xác nhận

1. Trong luồng Tiện ích, nhu cầu nào nên ra phòng khám nào? Hiện id 17 và 49 ra **816**, còn luồng Quyền lợi dùng **1671**. 816 và 1671 có phải cùng một cơ sở không? Nếu cùng, nên giữ một id.
2. 4 nhu cầu dùng chung id 17 và 2 nhu cầu dùng chung id 29 có phải cố ý không? Người dùng chọn nhu cầu nào trong cùng nhóm cũng thấy cùng danh sách phòng khám.
3. Trên production có phòng khám test nào cần ẩn khỏi kết quả tìm kiếm không? Staging có 1632 "Dr Strange" và 1626 "Dragon Ball".

## 6. Phạm vi và lưu ý cho người thực hiện

- **Không tạo lịch hẹn thật trên production** khi kiểm. Chỉ dùng các API đọc ở mục 3 và 4.
- Mọi thay đổi dữ liệu hoặc deploy lên production cần người phụ trách Docosan duyệt. Làm và kiểm trên staging trước.
- Không cần sửa app DiaB. Khi Việc 1 và Việc 2 đạt, luồng Tiện ích trên app production tự chạy.
- Khi xong, gửi lại cho team DiaB:
  - Kết quả script ở mục 4 cho staging và production.
  - Danh sách phòng khám theo từng specialty id.
  - Câu trả lời cho mục 5.
  - Kết quả kiểm mục 7.4.

## Chốt việc cần làm để lên production (cập nhật 30/11/2026, sau báo cáo của Docosan)

Theo báo cáo đọc code Docosan:

- **Cấu hình nhu cầu khám nằm trong code, không ở DB.** Nó là hằng số `DIAB_SPECIALTY_LIST` trong `DiseasesController.php`. Bản đúng (12 mục, có `code`) nằm ở nhánh `update/diab-booking-flow` (commit `79dcb64`), chưa vào `master`.
- **Tìm phòng khám theo chuyên khoa dùng index tìm kiếm** (Elasticsearch hoặc Algolia), dựng từ bảng `clinic_specialty`, rồi lọc theo danh sách phòng khám của đối tác suy từ `x-api-key`. Phòng khám 816 mới có dòng `clinic_specialty` cho id 17 và 49.
- **1671 là cụm DiaB, 816 là chi nhánh con** (Sun Avenue) của cụm đó, theo `DIAB_CLUSTER_MAP`. Cụm 1671 không được đưa vào index, nên không bao giờ xuất hiện ở luồng Tiện ích.
- **Voucher chỉ áp khi request có `sale_services`**, xét theo `clinic_id` và thời hạn của campaign. Gửi `services` thì tính giá thường.
- **Server không chặn `local_banking` khi tổng tiền > 0**, tức là hiện đang tin giá do app gửi.
- Docosan **không** tự báo DiaB trừ lượt, nên app gọi `booking-use` không gây trừ 2 lần.

| # | Việc | Bên làm | Loại | Bắt buộc trước release app 2.7.0? |
|---|---|---|---|---|
| 1 | Đưa `DIAB_SPECIALTY_LIST` 12 mục và trường `code` từ `update/diab-booking-flow` vào nhánh prod (chỉ cherry-pick phần `DiseasesController.php`), deploy staging rồi prod | Docosan | Code | **Có**. Không có thì Tiện ích chặn 7/10 nhu cầu |
| 2 | Thêm `clinic_specialty` cho 816 rồi reindex phòng khám 816: staging thêm id 24, 29, 32, 42 (đã có 4, 17, 49); prod thêm id 4, 24, 29, 32, 42 (đã có 17, 49). Không gắn id 2 | Docosan (người có quyền DB) | Dữ liệu | **Có**. Không có thì các nhu cầu này ra danh sách trống |
| 3 | Chặn `create-order-partner` khi `payment_type` là `local_banking` mà tổng tiền sau voucher hợp lệ > 0 (`InvoiceService.php`) | Docosan | Code | Nên làm, vì đây là lỗ hổng bảo mật; không chặn việc release app |
| 4 | Sửa giá thường của dịch vụ 233173 "Khám và tư vấn" ở 1671 từ 0đ thành giá thật (350.000đ?) | Docosan, **PO xác nhận giá** | Dữ liệu | Nên làm cùng việc 3. Hiện bất kỳ ai gửi `services` (không `sale_services`) cho 1671 đều được khám từ xa miễn phí |
| 5 | Merge `fix/home-api-notes` (commit `082bea50`, 3 API `booking-check`/`booking-use`) vào `main` rồi deploy; staging hiện cũng trả 404 | DiaB BE | Code | Nên làm. Thiếu thì app bỏ qua kiểm lượt và hoàn lượt (BE-7) |
| 6 | Remote Config `BOOKING_SPECIALTY_LIST` có `utility_at_clinic` (không có `cxk`) | DiaB | Cấu hình | **Đã thêm** trên Firebase |
| 7 | 4 sửa lỗi phía app (mục 7.3), đang test trên staging | DiaB mobile | Code | **Có**. Phải commit vào bản build release |
| 8 | Xác nhận nghiệp vụ: gộp 816 và 1671 làm một id hay giữ riêng; 4 nhu cầu dùng chung id 17 và 2 nhu cầu dùng chung id 29; ẩn phòng khám test trên prod | PO, Docosan | Quyết định | Không |

Thứ tự lên prod: việc 1 và 2 trên **staging** → chạy script kiểm ở mục 4 → test app trên staging → việc 1 và 2 trên **prod** → chạy lại script trên prod → phát hành app. Việc 3, 4, 5 làm song song.

## 7. Thanh toán khi đặt lịch: Quyền lợi và Tiện ích khác nhau thế nào

### 7.1. Yêu cầu nghiệp vụ (theo PO)

- **Khám tại phòng khám (cả Quyền lợi và Tiện ích):** chỉ đặt lịch. **Không chọn dịch vụ, không thanh toán trong app**; người dùng trả tại phòng khám nếu có phát sinh. Đây là thiết kế, không phải thiếu sót.
- **Khám từ xa:** người dùng chọn dịch vụ.
  - **Quyền lợi:** voucher đã được áp từ portal Docosan cho phòng khám của gói, nên dịch vụ có giá ưu đãi (`sale_service_list`) về **0đ**. Đặt miễn phí, không thanh toán.
  - **Tiện ích:** người dùng nào cũng đặt được, kể cả không có gói. Dịch vụ **có giá thì thanh toán VNPay** như bình thường, **không** được hưởng voucher của gói.

### 7.2. App đang làm gì (đọc từ code nhánh `merge/improve-into-dev`)

| Luồng | Dịch vụ app gửi | API tạo lịch | `payment_type` | Thanh toán trong app |
|---|---|---|---|---|
| **Quyền lợi · tại phòng khám** | Người dùng không chọn. App tự gắn dịch vụ đầu tiên trong `sale_service_list` (nếu phòng khám có) vào `sale_services`, để Docosan ghi nhận lịch thuộc gói | `api/doctors/patient-appointments-partner-diab` (có `branch_id`) | `local_banking` | Không, luôn đặt thẳng |
| **Quyền lợi · từ xa** | Như trên | `api/payment/create-order-partner`, `doctor_id: 0`, `booking_for_clinic: 1` | `local_banking` nếu miễn phí; `vnpay_<loại thẻ>` nếu có phí | Chỉ qua VNPay khi `price_discount > 0` (với voucher) hoặc giá thường > 0 |
| **Tiện ích · phòng khám → nút "Khám tại phòng khám"** | **Không chọn dịch vụ**, `services: []` | `api/doctors/patient-appointments-partner` (không có `branch_id`) | không gửi | **Không.** Người dùng trả tiền tại phòng khám |
| **Tiện ích · phòng khám → nút "Khám từ xa"** | `services` (giá thường, `from_price`); không dùng `sale_service_list` | `api/payment/create-order-partner` **sau khi VNPay thành công** | `vnpay_<loại thẻ>` | **Luôn** mở VNPay, kể cả khi tổng tiền = 0 |
| **Tiện ích · Khám từ xa (danh sách bác sĩ)** | `services` của bác sĩ | `api/payment/create-order-partner`, `doctor_id` của bác sĩ, `booking_for_clinic: 0` | `vnpay_<loại thẻ>` | **Luôn** mở VNPay |

Chỗ cần đọc trong repo app (Flutter):

- Quyền lợi: `lib/src/widget/benefit/benefit_confirm_page.dart` (hàm tạo lịch, nhánh `hasPrice`) và `benefit_calendar_section.dart` (dựng `sale_services`).
- Tiện ích: `lib/src/widget/dsmes_appointment/pages/dsmes_booking_select_datetime.dart`:
  - `_handleBookingClinicAtClinic` đi thẳng tới màn xác nhận.
  - `_handleBookingClinicTelemedicine` mở màn chọn dịch vụ.
- Màn xác nhận: `dsmes_confirm_create_information_page.dart`:
  - `_handleTelemedicineClinicBooking` luôn qua VNPay.
  - `_handleCreateBooking` dùng `patient-appointments-partner`.
- VNPay: `lib/src/widget/booking_clinic/helper/vnpay_payment_service.dart`. Sau khi thanh toán xong, gọi `create-order-partner` với `payment_type: vnpay_…`.

Đối chiếu với yêu cầu PO:

- **Tại phòng khám (cả hai luồng):** khớp. Không chọn dịch vụ, không thanh toán.
- **Quyền lợi · từ xa:** khớp.
- **Tiện ích · từ xa:** khớp khi dịch vụ có phí. Lệch khi dịch vụ 0đ: app vẫn mở VNPay với số tiền 0, VNPay sẽ từ chối.

### 7.3. Đề xuất chia việc

**Docosan BE.** Agent nhận tài liệu này cần kiểm trong mã nguồn Docosan và báo lại:

1. **Voucher chỉ áp cho lịch khám từ xa của luồng Quyền lợi.** Kiểm voucher gắn ở portal áp theo điều kiện nào: theo phòng khám, theo organization (`x-api-key`), hay chỉ khi request có `sale_services`. Phải bảo đảm:
   - `create-order-partner` với `services` (Tiện ích · từ xa) tính **giá thường**, kể cả ở phòng khám có voucher như 1671.
   - Chỉ request có `sale_services` mới được giá voucher.
2. **Kiểm giá ở server, không tin app.** Hiện app tự quyết lịch là miễn phí (`local_banking`) hay có phí. Docosan cần chặn:
   - `create-order-partner` với `payment_type: local_banking` mà tổng giá dịch vụ (sau voucher hợp lệ) > 0. Phải trả lỗi thay vì tạo lịch miễn phí.
   - `sale_services` gửi từ luồng không phải Quyền lợi, hoặc từ user không có gói. Cần thống nhất cách nhận biết: endpoint `-diab`, hoặc DiaB truyền thêm cờ hay mã gói.
3. **`seo-static-link-multi` (Tiện ích) có trả `sale_service_list` không?** Nếu có, cho biết giá trong đó là giá voucher hay giá thường. App Tiện ích hiện bỏ qua trường này và dùng `service_list`.
4. **Lịch khám tại phòng khám không gửi dịch vụ:** xác nhận `patient-appointments-partner` nhận lịch với `services: []` mà không tự gắn dịch vụ hay thu phí. Với `patient-appointments-partner-diab`, xác nhận `sale_services` app tự gắn chỉ dùng để nhận diện lịch thuộc gói.
5. Trả lời câu hỏi đã có: khi nhận lịch có `sale_services`, Docosan có tự báo DiaB trừ lượt không? Nếu có, app gọi thêm `booking-use` sẽ thành trừ 2 lần.

**App DiaB.** Team mobile tự làm, không cần Docosan:

Nguồn dịch vụ: cả `service_list` và `sale_service_list` đến từ `GET api/clinics/profile?id=<clinic_id>`. App gọi API này sau khi người dùng chọn phòng khám. Các API danh sách phòng khám không trả hai trường này. Dữ liệu ngày 30/11/2026:

| Phòng khám | Môi trường | `service_list` | `sale_service_list` |
|---|---|---|---|
| 1671 (Quyền lợi) | prod | Từ xa: 233173 "Khám và tư vấn", **0đ** | Có: 233173, giá 350.000đ, giảm 100%, `price_discount: 0` |
| 1671 | staging | Như prod | `null` (chưa test được voucher trên staging) |
| 816 (Tiện ích) | prod | Từ xa: 233156 (350.000đ), 233174 (700.000đ). **Tại phòng khám**: 3 nhóm "Chương trình quản lý…" từ 6,1 tới 34 triệu đồng | `null` |
| 816 | staging | 4 nhóm từ xa, 20 dịch vụ, 45.000đ tới 16 triệu đồng | `null` |

Việc cho app. **Cả 4 việc đã sửa** trên nhánh `merge/improve-into-dev` (30/11/2026); phần mô tả dưới đây giữ lại để tham khảo:

- Hàm tính tiền dùng chung: `lib/src/widget/booking_clinic/helper/booking_price.dart`.
- Ẩn Cơ xương khớp ở Tiện ích: thêm khoá `utility_at_clinic` vào Remote Config `BOOKING_SPECIALTY_LIST` trên Firebase. App không cố định danh sách này trong code.

1. **(Cần làm trước release) Tiện ích · nút "Khám từ xa":** màn chọn dịch vụ ([booking_clinic_select_service.dart](../lib/src/widget/booking_clinic/pages/booking_clinic_select_service.dart), biến `telemedicineCategories`) đang hiện cả nhóm `telemedicine` lẫn `at_clinic`. Với 816 trên prod, người dùng có thể chọn "Chương trình quản lý…" (tại phòng khám, tới 34 triệu đồng) rồi trả qua VNPay như một lịch khám từ xa. Cần chỉ hiện nhóm `telemedicine`.
2. **(Cần làm trước release) Ẩn Cơ xương khớp ở Tiện ích, giữ ở Quyền lợi:** trước đây cả hai luồng dùng chung khoá `at_clinic` trong Remote Config `BOOKING_SPECIALTY_LIST`. Giờ luồng Tiện ích đọc khoá `utility_at_clinic` (và `utility_telemedicine`) nếu có, không có thì dùng khoá chung. Giá trị cần đặt trên Firebase:
   ```json
   {"at_clinic":["dinh-duong","van-dong","tcbp","tt","tdtd","dtd","dtdtk","rlch","tha","tm","tmt","cxk"],
    "telemedicine":["dinh-duong","van-dong","tcbp","tt","tdtd","dtd","dtdtk","rlch","tha","tm","tmt"],
    "utility_at_clinic":["dinh-duong","van-dong","tcbp","tt","tdtd","dtd","dtdtk","rlch","tha","tm","tmt"]}
   ```
3. Tiện ích · từ xa: nếu tổng tiền = 0 thì **bỏ qua VNPay**, tạo lịch bằng `create-order-partner` với `payment_type: local_banking`. 816 hiện đều có giá nên chưa gặp, nhưng phòng khám nào có dịch vụ 0đ sẽ lỗi.
4. Quyền lợi · từ xa với voucher **giảm dưới 100%** (`price_discount > 0`): `benefit_confirm_page.dart` xét `hasPrice` trên `paymentInfo.services`. Nhưng trong luồng voucher, danh sách này rỗng, vì dịch vụ nằm ở `sale_services`. Hậu quả: app luôn đặt miễn phí (`local_banking`) và không thu phần còn lại. Tổng tiền VNPay cũng tính theo `from_price` thay vì `price_discount`, và sau khi VNPay xong, `services` ghi đè làm mất `sale_services`. Hiện voucher đều giảm 100% nên chưa gặp. Cần sửa nếu sẽ có voucher giảm một phần.

### 7.4. Tiêu chí kiểm cho Docosan (staging, không tạo lịch trên production)

1. Trên staging, tạo lịch khám từ xa bằng `create-order-partner` với `services` (không có `sale_services`) ở phòng khám có voucher, thanh toán VNPay sandbox. Đơn phải tính **giá thường**, không phải 0đ.
2. Gọi `create-order-partner` với `payment_type: local_banking` cho một dịch vụ từ xa có giá > 0, không có `sale_services`. Docosan phải **từ chối**.
3. Gọi `create-order-partner` với `sale_services` hợp lệ của gói (giá voucher 0đ) và `payment_type: local_banking`. Lịch phải được tạo, ghi 0đ.
4. Báo lại điều kiện áp voucher (theo phòng khám, organization hay `sale_services`), kèm file và dòng code liên quan.
