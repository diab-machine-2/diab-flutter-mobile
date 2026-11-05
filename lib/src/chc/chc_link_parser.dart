import 'package:medical/src/chc/chc_link_config.dart';

/// Link CHC đã được kiểm tra. [token] nằm trong bộ nhớ, không ghi log/lưu đĩa.
class ChcLink {
  const ChcLink({required this.token, required this.webUri});

  final String token;

  /// URL web-view sẽ mở trong app (cùng host đã nằm trong allowlist).
  final Uri webUri;

  @override
  String toString() => 'ChcLink(host: ${webUri.host}, token: <redacted>)';
}

/// Quyết định cho một điều hướng bên trong WebView CHC.
enum ChcNavDecision { internal, external, block }

class ChcLinkParser {
  ChcLinkParser({
    required Set<String> hosts,
    String path = ChcLinkConfig.path,
    String tokenParam = ChcLinkConfig.tokenParam,
    RegExp? tokenPattern,
  })  : _tokenPattern = tokenPattern ?? RegExp(ChcLinkConfig.tokenPattern),
        hosts = hosts.map((e) => e.toLowerCase()).toSet(),
        _path = _trimSlash(path),
        _tokenParam = tokenParam;

  factory ChcLinkParser.fromConfig() =>
      ChcLinkParser(hosts: ChcLinkConfig.hosts);

  static const int maxTokenLength = 2048;
  final Set<String> hosts;
  final String _path;
  final String _tokenParam;
  final RegExp _tokenPattern;

  static String _trimSlash(String p) =>
      p.length > 1 && p.endsWith('/') ? p.substring(0, p.length - 1) : p;

  /// Trả về null nếu không phải link CHC hợp lệ (sai scheme/host/path/token).
  ChcLink? parse(Uri? uri) {
    if (uri == null || hosts.isEmpty) return null;
    if (uri.scheme.toLowerCase() != 'https') return null;
    if (!hosts.contains(uri.host.toLowerCase())) return null;
    if (_trimSlash(uri.path) != _path) return null;
    final token = uri.queryParameters[_tokenParam];
    if (token == null || token.isEmpty || token.length > maxTokenLength) {
      return null;
    }
    if (RegExp(r'[\s\x00-\x1f\x7f]').hasMatch(token)) return null;
    if (!_tokenPattern.hasMatch(token)) return null;
    // Dựng lại URL, chỉ giữ token: bỏ các tham số khác từ link ngoài.
    final webUri = Uri(
      scheme: 'https',
      host: uri.host.toLowerCase(),
      port: uri.hasPort ? uri.port : null,
      path: _path,
      queryParameters: {_tokenParam: token},
    );
    return ChcLink(token: token, webUri: webUri);
  }

  /// Điều hướng trong WebView: cùng host allowlist + https => ở lại trong app;
  /// http/https khác host (Zalo OA, Google Maps...), tel/mailto/geo/zalo/sms
  /// => mở ngoài app; scheme khác (javascript, file, intent...) => chặn.
  ChcNavDecision decideNavigation(Uri? target) {
    if (target == null) return ChcNavDecision.block;
    final scheme = target.scheme.toLowerCase();
    if (scheme == 'https' && hosts.contains(target.host.toLowerCase())) {
      // Chỉ ở trong app với path của luồng CHC; trang khác cùng host (site
      // chính, đăng nhập...) mở ngoài app.
      final p = _trimSlash(target.path);
      return p == _path || p.startsWith('$_path/')
          ? ChcNavDecision.internal
          : ChcNavDecision.external;
    }
    if (target.toString() == 'about:blank') return ChcNavDecision.internal;
    const externalSchemes = {
      'http',
      'https',
      'tel',
      'mailto',
      'geo',
      'zalo',
      'sms'
    };
    if (externalSchemes.contains(scheme)) return ChcNavDecision.external;
    return ChcNavDecision.block;
  }
}
