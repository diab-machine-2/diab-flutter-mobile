import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// Answers every request made through `dart:io` (so also Dio) with 200 and
/// the JSON [respond] returns for its URL. Run the pump and the waits inside
/// `runAsync` within this zone. With [gate], answers wait until it completes.
Future<T> withFakeHttp<T>(
  Object? Function(Uri uri) respond,
  Future<T> Function() body, {
  Future<void>? gate,
}) =>
    HttpOverrides.runZoned(body,
        createHttpClient: (_) => _Client(respond, gate));

class _Client implements HttpClient {
  _Client(this.respond, this.gate);
  final Object? Function(Uri uri) respond;
  final Future<void>? gate;

  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) async {
    await gate;
    return _Request(respond(url));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _Request implements HttpClientRequest {
  _Request(this.json);
  final Object? json;

  @override
  HttpHeaders get headers => _Headers();

  @override
  Future<void> addStream(Stream<List<int>> stream) => stream.drain<void>();

  @override
  Future<HttpClientResponse> close() async => _Response(json);

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _Headers implements HttpHeaders {
  @override
  void forEach(void Function(String name, List<String> values) action) =>
      action('content-type', ['application/json; charset=utf-8']);

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _Response extends Stream<List<int>> implements HttpClientResponse {
  _Response(Object? json) : _bytes = utf8.encode(jsonEncode(json));
  final List<int> _bytes;

  @override
  int get statusCode => 200;
  @override
  String get reasonPhrase => 'OK';
  @override
  int get contentLength => _bytes.length;
  @override
  bool get isRedirect => false;
  @override
  bool get persistentConnection => false;
  @override
  List<RedirectInfo> get redirects => const [];
  @override
  X509Certificate? get certificate => null;
  @override
  HttpHeaders get headers => _Headers();

  @override
  StreamSubscription<List<int>> listen(void Function(List<int> event)? onData,
          {Function? onError, void Function()? onDone, bool? cancelOnError}) =>
      Stream<List<int>>.value(_bytes).listen(onData,
          onError: onError, onDone: onDone, cancelOnError: cancelOnError);

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}
