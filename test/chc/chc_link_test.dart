import 'package:flutter_test/flutter_test.dart';
import 'package:medical/src/chc/chc_link_config.dart';
import 'package:medical/src/chc/chc_link_handler.dart';
import 'package:medical/src/chc/chc_link_parser.dart';

// Host giả lập (.example), KHÔNG phải host thật của backend (IN-1 chưa chốt).
const _host = 'chc.test.example';

void main() {
  // Test parser dùng pattern lỏng; hình dạng token thật được test riêng bên dưới.
  final parser = ChcLinkParser(hosts: {_host}, tokenPattern: RegExp(r'^\S+$'));

  group('ChcLinkParser.parse', () {
    test('link hợp lệ -> lấy token, dựng lại URL chỉ gồm token', () {
      final link = parser.parse(Uri.parse(
          'https://$_host/chc/booking?token=abc123&utm_source=mail&x=https://evil'));
      expect(link, isNotNull);
      expect(link!.token, 'abc123');
      expect(link.webUri.toString(), 'https://$_host/chc/booking?token=abc123');
    });

    test('host so khớp không phân biệt hoa thường, path có dấu / cuối', () {
      expect(parser.parse(Uri.parse('https://CHC.Test.Example/chc/booking/?token=t')),
          isNotNull);
    });

    test('token được decode', () {
      expect(parser.parse(Uri.parse('https://$_host/chc/booking?token=a%2Bb')),
          isNotNull);
    });

    test('từ chối: sai scheme/host/path, thiếu hoặc rỗng token', () {
      for (final u in [
        'http://$_host/chc/booking?token=t',
        'https://other.example/chc/booking?token=t',
        'https://$_host.evil.example/chc/booking?token=t',
        'https://$_host/other?token=t',
        'https://$_host/chc/booking',
        'https://$_host/chc/booking?token=',
        'https://$_host/chc/booking?t=abc',
        'branchdiab://chc/booking?token=t',
      ]) {
        expect(parser.parse(Uri.parse(u)), isNull, reason: u);
      }
      expect(parser.parse(null), isNull);
    });

    test('từ chối token quá dài hoặc có khoảng trắng/ký tự điều khiển', () {
      final long = 'a' * (ChcLinkParser.maxTokenLength + 1);
      expect(parser.parse(Uri.parse('https://$_host/chc/booking?token=$long')),
          isNull);
      expect(parser.parse(Uri.parse('https://$_host/chc/booking?token=a%20b')),
          isNull);
      expect(parser.parse(Uri.parse('https://$_host/chc/booking?token=a%0Ab')),
          isNull);
    });

    test('chưa cấu hình host (mặc định) -> tắt tính năng', () {
      expect(ChcLinkParser(hosts: {}).parse(Uri.parse('https://$_host/chc/booking?token=t')),
          isNull);
      expect(ChcLinkConfig.parseHosts(' A.example , ,b.example'),
          {'a.example', 'b.example'});
    });

    test('toString không lộ token', () {
      final link = parser.parse(Uri.parse('https://$_host/chc/booking?token=SECRETVALUE'))!;
      expect(link.toString().contains('SECRETVALUE'), isFalse);
    });
  });

  group('token theo hợp đồng BE (F-05)', () {
    final strict = ChcLinkParser(hosts: {_host});
    final ok = 'A' * 43;
    test('43 ký tự base64url hợp lệ', () {
      expect(strict.parse(Uri.parse('https://$_host/chc/booking?token=$ok')), isNotNull);
      expect(strict.parse(Uri.parse('https://$_host/chc/booking?token=${'aB3_-' * 8}xyz')), isNotNull);
    });
    test('sai độ dài hoặc ký tự bị từ chối', () {
      for (final t in ['A' * 42, 'A' * 44, '${'A' * 42}+', '${'A' * 42}.', 'abc']) {
        expect(strict.parse(Uri.parse('https://$_host/chc/booking?token=${Uri.encodeQueryComponent(t)}')), isNull, reason: t);
      }
    });
  });

  test('mặc định cấu hình host là webapp.diab.vn', () {
    expect(ChcLinkParser.fromConfig().hosts, {'webapp.diab.vn'});
  });

  group('ChcLinkParser.decideNavigation', () {
    Uri u(String s) => Uri.parse(s);
    test('cùng host https ở lại trong app', () {
      expect(parser.decideNavigation(u('https://$_host/chc/booking?token=t')),
          ChcNavDecision.internal);
    });
    test('Zalo OA và Google Maps mở ngoài app', () {
      for (final s in [
        'https://zalo.me/4592543430802584018',
        'https://www.google.com/maps/search/?api=1&query=x',
        'https://maps.app.goo.gl/abc',
        'geo:10.7,106.6',
        'tel:+84900000000',
        'mailto:a@b.example',
        'http://$_host/chc/booking',
      ]) {
        expect(parser.decideNavigation(u(s)), ChcNavDecision.external, reason: s);
      }
    });
    test('cùng host nhưng path ngoài luồng CHC mở ngoài app', () {
      for (final x in ['https://$_host/', 'https://$_host/login', 'https://$_host/chc/bookingx']) {
        expect(parser.decideNavigation(u(x)), ChcNavDecision.external, reason: x);
      }
      expect(parser.decideNavigation(u('https://$_host/chc/booking/step2')),
          ChcNavDecision.internal);
    });
    test('scheme nguy hiểm bị chặn', () {
      for (final s in ['javascript:alert(1)', 'file:///etc/passwd', 'intent://x#Intent;end']) {
        expect(parser.decideNavigation(u(s)), ChcNavDecision.block, reason: s);
      }
      expect(parser.decideNavigation(null), ChcNavDecision.block);
    });
  });

  group('ChcLinkHandler', () {
    final handler = ChcLinkHandler.instance;
    final opened = <ChcLink>[];
    var ready = false;
    final uri = Uri.parse('https://$_host/chc/booking?token=t1');

    setUp(() {
      handler.resetForTest();
      opened.clear();
      ready = false;
      handler.parserOverride = parser;
      handler.settleDelay = Duration.zero;
      handler.isReady = () => ready;
      handler.open = opened.add;
    });

    test('link không phải CHC -> false, không mở', () {
      expect(handler.handleUri(Uri.parse('https://diab.com.vn/abc')), isFalse);
      expect(opened, isEmpty);
    });

    test('app đang chạy (sẵn sàng) -> mở ngay', () {
      ready = true;
      expect(handler.handleUri(uri), isTrue);
      expect(opened.single.token, 't1');
    });

    test('cold start -> xếp hàng, mở sau khi sẵn sàng', () async {
      expect(handler.handleUri(uri, coldStart: true), isTrue);
      expect(opened, isEmpty);
      expect(handler.hasPending, isTrue);
      ready = true;
      await handler.openPendingWhenReady();
      expect(opened.single.token, 't1');
      expect(handler.hasPending, isFalse);
    });

    test('link vào lúc chưa sẵn sàng (nền/splash) -> chờ', () async {
      handler.pollInterval = const Duration(milliseconds: 1);
      expect(handler.handleUri(uri), isTrue);
      expect(opened, isEmpty);
      ready = true;
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(opened, hasLength(1));
    });

    test('cùng token tới 2 lần liên tiếp chỉ mở 1 lần', () {
      ready = true;
      handler.handleUri(uri);
      handler.handleUri(uri);
      expect(opened, hasLength(1));
      handler.handleUri(Uri.parse('https://$_host/chc/booking?token=t2'));
      expect(opened, hasLength(2));
    });

    test('splash chậm hơn thời gian chờ cũ vẫn mở link (F-01)', () async {
      handler.pollInterval = const Duration(milliseconds: 1);
      expect(handler.handleUri(uri, coldStart: true), isTrue);
      final f = handler.openPendingWhenReady();
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(opened, isEmpty);
      ready = true;
      await f;
      expect(opened.single.token, 't1');
    });

    test('link tới từ stream lúc chưa sẵn sàng tự mở khi sẵn sàng', () async {
      handler.pollInterval = const Duration(milliseconds: 1);
      handler.handleUri(uri);
      ready = true;
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(opened, hasLength(1));
    });

    test('quá maxWait thì bỏ link, không mở', () async {
      handler.pollInterval = const Duration(milliseconds: 1);
      handler.maxWait = const Duration(milliseconds: 20);
      handler.handleUri(uri, coldStart: true);
      await handler.openPendingWhenReady();
      expect(handler.hasPending, isFalse);
      expect(opened, isEmpty);
    });

    test('isChcLink chỉ nhận diện, không mở và không xếp hàng', () {
      ready = true;
      expect(handler.isChcLink(uri), isTrue);
      expect(handler.isChcLink(Uri.parse('https://diab.com.vn/abc123')), isFalse);
      expect(handler.isChcLink(null), isFalse);
      expect(opened, isEmpty);
      expect(handler.hasPending, isFalse);
    });

    test('đếm màn CHC đang mở', () {
      expect(handler.isPageOpen, isFalse);
      handler.openPages++;
      expect(handler.isPageOpen, isTrue);
    });
  });
}
