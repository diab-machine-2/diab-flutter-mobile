/// Cấu hình nhận link CHC (T-332). Host/path do backend phát hành và CHƯA chốt
/// (IN-1), nên KHÔNG hardcode host thật: truyền lúc build, ví dụ
/// `--dart-define=CHC_LINK_HOSTS=host-a.example,host-b.example`.
/// Để trống (mặc định) = tắt tính năng, app xử lý link như trước.
class ChcLinkConfig {
  const ChcLinkConfig._();

  static const String _hostsRaw =
      String.fromEnvironment('CHC_LINK_HOSTS', defaultValue: '');
  static const String path =
      String.fromEnvironment('CHC_LINK_PATH', defaultValue: '/chc/booking');
  static const String tokenParam =
      String.fromEnvironment('CHC_LINK_TOKEN_PARAM', defaultValue: 'token');

  static Set<String> get hosts => parseHosts(_hostsRaw);

  static Set<String> parseHosts(String raw) => raw
      .split(',')
      .map((e) => e.trim().toLowerCase())
      .where((e) => e.isNotEmpty)
      .toSet();
}
