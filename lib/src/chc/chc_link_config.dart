/// Cấu hình nhận link CHC (T-332). Host/path do backend phát hành và CHƯA chốt
/// (IN-1). Mặc định dùng host web-app `webapp.diab.vn` (lead diaB chỉ định);
/// ghi đè lúc build: `--dart-define=CHC_LINK_HOSTS=host-a,host-b`
/// (truyền rỗng = tắt tính năng). Mặc định an toàn vì chỉ nhận https + host
/// này + path CHC + token đúng hình dạng; App Links chỉ đưa link vào app sau
/// khi cấu hình native (xem doc/chc-deeplink.md).
class ChcLinkConfig {
  const ChcLinkConfig._();

  static const String _hostsRaw =
      String.fromEnvironment('CHC_LINK_HOSTS', defaultValue: 'webapp.diab.vn');
  static const String path =
      String.fromEnvironment('CHC_LINK_PATH', defaultValue: '/chc/booking');
  static const String tokenParam =
      String.fromEnvironment('CHC_LINK_TOKEN_PARAM', defaultValue: 'token');

  /// Hình dạng token theo hợp đồng BE: 43 ký tự base64url.
  static const String tokenPattern = String.fromEnvironment(
      'CHC_LINK_TOKEN_PATTERN',
      defaultValue: r'^[A-Za-z0-9_-]{43}$');

  static Set<String> get hosts => parseHosts(_hostsRaw);

  static Set<String> parseHosts(String raw) => raw
      .split(',')
      .map((e) => e.trim().toLowerCase())
      .where((e) => e.isNotEmpty)
      .toSet();
}
