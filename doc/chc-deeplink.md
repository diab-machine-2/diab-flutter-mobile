# CHC deeplink (T-332 / T-014) — mở app từ link email

Trạng thái: **nháp**, PLAN T-332 chưa được PO ký. Dạng link do backend (T-011) phát hành **chưa chốt** (IN-1).

## Luồng
1. Khách bấm link cá nhân hóa trong email (`https://<host>/chc/booking?token=...`).
2. Điện thoại đã cài app DiaB và host đã được xác minh -> hệ điều hành mở app (Android App Links / iOS Universal Links). Chưa cài app -> mở trình duyệt/Web-app Mobile view (việc của web-view).
3. `app_links` đưa link vào app. `ChcLinkParser` (lib/src/chc/chc_link_parser.dart) kiểm tra: scheme `https`, host nằm trong allowlist, path khớp, token đúng hình dạng hợp đồng BE `[A-Za-z0-9_-]{43}` (cấu hình `CHC_LINK_TOKEN_PATTERN`). Link không hợp lệ thì để các handler cũ xử lý như trước.
4. `ChcLinkHandler` mở route `/chc/booking` (`NavigatorName.chc_booking`) với `ChcLink` làm arguments (token không nằm trong tên route).
   - **Cold start**: `DeepLinkConfig.getInitLink()` gọi handler với `coldStart: true` (trả `null`, nên token KHÔNG bị hiểu nhầm là mã chia sẻ 6 ký tự cuối). Link được giữ trong bộ nhớ và mở sau khi splash điều hướng xong (`flash_screen.dart`), nên nút back quay về tabbar/step_list.
   - **App chạy nền/foreground**: `uriLinkStream` -> mở ngay; nếu chưa sẵn sàng thì chờ.
   - Cùng token tới 2 lần trong 5 giây chỉ mở 1 lần.
5. `ChcBookingPage` (lib/src/chc/chc_booking_page.dart) hiển thị web-view đặt lịch bằng `InAppWebView`.

## Lựa chọn: WebView, không làm màn Flutter native
Khách chốt (B1-Q12) "app hiển thị luồng đặt lịch như Figma Mobile view". Web-view đã code responsive theo Figma Mobile view; tái dùng `InAppWebView` có sẵn (như `WebviewStore`) thì chỉ có một nguồn logic đặt lịch (slot, hạn link, đổi lịch, lỗi A15...) cho web và app. Làm native sẽ phải lặp lại toàn bộ và theo kịp mọi thay đổi backend. Nếu PO muốn native sau này, `ChcLinkParser`/`ChcLinkHandler` giữ nguyên, chỉ thay trang đích.

## Auth
Token trên URL đã định danh người dùng, không cần đăng nhập. Màn CHC được đẩy lên `navigatorKey` bất kể trạng thái đăng nhập (đăng nhập rồi: nằm trên tabbar; chưa đăng nhập: nằm trên step_list). App **không** gửi Bearer/token đăng nhập của app sang web-view và web-view không đọc phiên của app: không thay đổi kiến trúc auth chung. Việc web-view gọi API token không cần Bearer do backend quyết định (T-011).

## Token
- Không log: `ChcLink.toString()` che token; code mới không có `print`.
- Không lưu lâu dài: chỉ ở bộ nhớ và arguments của route; WebView `incognito: true` (không giữ cookie/cache).
- Chỉ mở trong web-view URL dựng lại từ host allowlist + path + token (bỏ tham số lạ).
- Lưu ý: Crashlytics/analytics không ghi arguments của route; Branch/app_links không được log link CHC. Cần kiểm tra thêm nếu bật log link ở tầng hạ tầng.

## Back và link ngoài
- Nút back trên header và nút back hệ thống: lùi trong web-view nếu còn lịch sử, hết thì đóng màn.
- `shouldOverrideUrlLoading`/`onCreateWindow`: cùng host https ở lại; Zalo OA (https://zalo.me/4592543430802584018), Google Maps, `tel:`, `mailto:`, `geo:`, `http` mở ngoài app (`url_launcher`, externalApplication); scheme khác (`javascript:`, `file:`, `intent:`...) bị chặn.

## Cấu hình lúc build (không hardcode host)
```
flutter build apk --dart-define=CHC_LINK_HOSTS=<host1>,<host2> \
  [--dart-define=CHC_LINK_PATH=/chc/booking] [--dart-define=CHC_LINK_TOKEN_PARAM=token]
```
Mặc định `CHC_LINK_HOSTS=webapp.diab.vn` (lead diaB chỉ định; `webapp.diab.com.vn` chưa thấy dùng nên chưa thêm). Truyền rỗng = tắt tính năng. Mặc định an toàn: chỉ nhận https + host này + path `/chc/booking` + token đúng hình dạng; link chỉ vào app sau khi cấu hình native bên dưới, và web-view chỉ ở trong app với path CHC. Web-view mở cùng host với link. Nếu web-app ở host khác link thì cần thêm cấu hình (câu hỏi mở).

## Việc native khi đã chốt host (CHƯA làm trong PR này vì chưa có host)
Nếu host trùng host đã khai báo (`diab.com.vn`, `app.diab.com.vn`) thì Android manifest và iOS entitlements đã có sẵn, chỉ cần host đã hosting file xác minh bên dưới. Lưu ý `app.diab.com.vn` nằm trong danh sách bỏ qua của `DeepLinkConfig._branchioIgnorePatterns` và là domain Branch: cần kiểm tra Branch không chặn link trước khi chọn host này.

Nếu là host mới:
1. `android/app/src/main/AndroidManifest.xml`, trong `MainActivity` thêm:
   ```xml
   <intent-filter android:autoVerify="true">
       <action android:name="android.intent.action.VIEW" />
       <category android:name="android.intent.category.DEFAULT" />
       <category android:name="android.intent.category.BROWSABLE" />
       <data android:scheme="https" android:host="<CHC_HOST>" android:pathPrefix="/chc/booking" />
   </intent-filter>
   ```
2. `ios/Runner/Runner.entitlements`, `RunnerDebug.entitlements`, `RunnerRelease.entitlements`, thêm vào `com.apple.developer.associated-domains`: `applinks:<CHC_HOST>`. Cần provisioning profile có Associated Domains (đã dùng cho các domain khác) — không sửa signing.
3. Thêm host vào `--dart-define=CHC_LINK_HOSTS`.

## Việc cho hạ tầng (chỉ mô tả, không tạo/chép khóa)
Host phát link phải phục vụ qua HTTPS, không redirect, `Content-Type: application/json`:
- `https://<CHC_HOST>/.well-known/assetlinks.json` — mảng có `relation: ["delegate_permission/common.handle_all_urls"]` và `target` `{ "namespace": "android_app", "package_name": "com.vbhc.diab", "sha256_cert_fingerprints": [<SHA-256 chứng chỉ ký của bản release và bản Play App Signing>] }`. Dấu vân tay do owner lấy từ Play Console; không đưa vào repo này.
- `https://<CHC_HOST>/.well-known/apple-app-site-association` (không đuôi) — `{"applinks":{"details":[{"appIDs":["<TeamID>.com.vbhc.diab"],"components":[{"/":"/chc/booking*"}]}]}}`. `bundle id` và `TeamID` lấy từ Xcode project/Apple Developer của owner (xác nhận bundle id thực tế trong `ios/Runner.xcodeproj` trước khi host).
- Email: link phải là URL gốc (không qua wrapper theo dõi click làm đổi host/redirect); wrapper sẽ làm App Links không mở app.

## Phụ thuộc backend / câu hỏi mở
1. Host + path + tên tham số token chính thức (IN-1, T-011). Host có phải domain đã có (`diab.com.vn`/`app.diab.com.vn`) không.
2. Web-app Mobile view cùng host với link, hay host khác?
3. Hạn link/lỗi A15: do web-view hiển thị, app không xử lý riêng.
4. Tên màn trên header tiếng Việt/Anh theo Figma (hiện: "Đặt lịch khám sức khỏe" / "Health check-up booking", key `chc_booking_title`); Figma M1–M15 chưa đối chiếu được (không dùng Figma MCP trong phiên này).
5. Chưa thử trên thiết bị thật (App Links cần host đã xác minh).

## Kiểm thử
`flutter test test/chc` (parser, quyết định điều hướng ngoài app, handler cold start/nền/trùng). Lưu ý dự án pin Flutter 3.27.4 (FVM); phiên này chạy bằng Flutter 3.29.3 có sẵn trên máy.

## Trạng thái các finding review (T-332_code_review_mobile.md)
- F-01, F-03, F-04, F-06, F-08: đã sửa (e91dca6e). F-05: token 43 ký tự base64url. F-07: sẵn sàng khi route đầu đã thay splash + trễ 300 ms (cần thử máy thật, đặc biệt các màn chặn: khóa app, cập nhật bắt buộc). F-02: mặc định host `webapp.diab.vn`; native đã thêm (mục Cấu hình native).
- F-09: còn thiếu widget test `ChcBookingPage` (cần dựng WebView) và test tích hợp `getInitLink`.

## Cấu hình native (ĐÃ thêm cho `webapp.diab.vn`)
- `android/app/src/main/AndroidManifest.xml`: intent-filter `autoVerify`, `https`, host `webapp.diab.vn`, `pathPrefix=/chc/booking` trên `MainActivity` (không có flavor, `applicationId` = `com.vbhc.diab`).
- `ios/Runner/Runner.entitlements`, `RunnerDebug.entitlements`, `RunnerRelease.entitlements`: thêm `applinks:webapp.diab.vn` (Debug/Release là hai file đang dùng theo `project.pbxproj`; không đổi signing/provisioning).
- Provisioning profile iOS phải có capability Associated Domains (đã dùng cho các domain khác).

## Việc ngoài code (web/hạ tầng, KHÔNG tự làm được; không điền giá trị bịa)
Host `webapp.diab.vn` phải phục vụ qua HTTPS, `Content-Type: application/json`, status 200, **không redirect** và không bị SPA fallback (nginx `location = /.well-known/...`):

| Tệp | Nội dung | Giá trị thật cần điền | Ai cung cấp |
|---|---|---|---|
| `/.well-known/assetlinks.json` | `[{"relation":["delegate_permission/common.handle_all_urls"],"target":{"namespace":"android_app","package_name":"com.vbhc.diab","sha256_cert_fingerprints":["<SHA256_FINGERPRINT>"]}}]` | `<SHA256_FINGERPRINT>`: SHA-256 chứng chỉ ký bản release (và chứng chỉ Play App Signing nếu bật); thêm fingerprint debug nếu test bản debug | Owner Play Console / người giữ keystore (Mobile lead) |
| `/.well-known/apple-app-site-association` (không đuôi) | `{"applinks":{"details":[{"appIDs":["<TEAM_ID>.<BUNDLE_ID>"],"components":[{"/":"/chc/booking*"}]}]}}` | `<TEAM_ID>`: Apple Team ID; `<BUNDLE_ID>`: bundle id iOS thực tế (project hiện ghi `com.cactusoftware.diab` ở một cấu hình, cần xác nhận với bản phát hành, khác với package Android) | Owner Apple Developer (Mobile lead) |

Ngoài ra: link email không qua wrapper theo dõi click; kiểm Branch không chặn host này; thử trên máy thật Android 12+ và iOS (`adb shell pm get-app-links com.vbhc.diab` để xem trạng thái xác minh).

## Kiểm thử widget (F-09)
`InAppWebView` là platform view, không mock được trong `flutter_test`, nên nút back trong web-view, mở link ngoài và lớp "Thử lại" chưa test ở mức widget (logic phân loại link đã test ở `decideNavigation`). Có test cho nhánh route không kèm link (`test/chc/chc_booking_page_test.dart`). Cần UTE thủ công hoặc integration test trên thiết bị cho ba hành vi trên.
