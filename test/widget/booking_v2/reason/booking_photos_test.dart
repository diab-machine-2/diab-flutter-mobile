import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:medical/src/model/response/booking/booking_catalog.dart';
import 'package:medical/src/repo/booking/booking_disk_cache.dart';
import 'package:medical/src/repo/booking/booking_mock_source.dart';
import 'package:medical/src/repo/booking/booking_repository.dart';
import 'package:medical/src/widget/booking_v2/flow/booking_flow_cubit.dart';
import 'package:medical/src/widget/booking_v2/reason/booking_note_suggestion.dart';

/// Uploads wait for [release], and may fail.
class _UploadSource extends BookingMockSource {
  _UploadSource() : super(latency: Duration.zero);

  final List<String> sent = [];
  Completer<void>? gate;
  bool fail = false;
  dynamic answer;

  @override
  Future<dynamic> uploadImage(String path,
      {void Function(int sent, int total)? onProgress}) async {
    sent.add(path);
    onProgress?.call(62, 100);
    await gate?.future;
    if (fail) throw const SocketException('offline');
    return answer ?? await super.uploadImage(path);
  }
}

void main() {
  late Directory dir;
  late _UploadSource source;
  late BookingFlowCubit cubit;

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('booking_photos');
    source = _UploadSource();
    final repository =
        BookingRepository(source: source, disk: MemoryBookingDiskCache());
    await repository.bootstrap();
    cubit = BookingFlowCubit(
      repository,
      initial: const BookingFlowState(mode: BookingMode.offline),
      encodePhoto: (path) async => path,
    );
  });

  tearDown(() async {
    await cubit.close();
    dir.deleteSync(recursive: true);
  });

  String file(String name, {int bytes = 10}) {
    final f = File('${dir.path}/$name');
    f.openSync(mode: FileMode.write)
      ..truncateSync(bytes)
      ..closeSync();
    return f.path;
  }

  Future<void> until(bool Function() done) async {
    for (var i = 0; i < 200 && !done(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(done(), isTrue);
  }

  test('a picked photo uploads at once and its URL is sent', () async {
    source.gate = Completer();
    cubit.addPhotos([file('a.jpg')]);
    expect(cubit.state.isUploadingPhotos, isTrue);
    expect(cubit.state.hasInput, isTrue);
    await until(() => cubit.state.photos.single.progress == 0.62);
    expect(cubit.state.photoUrls, isEmpty);

    source.gate!.complete();
    await until(() => cubit.state.photos.single.isDone);
    expect(cubit.state.photoUrls.single, startsWith('https://'));
    expect(cubit.state.isUploadingPhotos, isFalse);
  });

  test('a failed upload can be tried again', () async {
    source.fail = true;
    cubit.addPhotos([file('a.jpg')]);
    await until(
        () => cubit.state.photos.single.status == BookingPhotoStatus.failed);
    expect(cubit.state.photoUrls, isEmpty);

    source.fail = false;
    cubit.retryPhoto(cubit.state.photos.single.id);
    expect(cubit.state.photos.single.isUploading, isTrue);
    await until(() => cubit.state.photos.single.isDone);
    expect(source.sent, hasLength(2));
  });

  test('over 10 MB is refused without uploading, and cannot be retried',
      () async {
    cubit.addPhotos([file('big.jpg', bytes: 10 * 1024 * 1024 + 1)]);
    await until(
        () => cubit.state.photos.single.status == BookingPhotoStatus.tooLarge);
    cubit.retryPhoto(cubit.state.photos.single.id);
    expect(cubit.state.photos.single.status, BookingPhotoStatus.tooLarge);
    expect(source.sent, isEmpty);
  });

  test('at most 5 photos; a failed one takes no place', () async {
    cubit.addPhotos([for (var i = 0; i < 7; i++) file('$i.jpg')]);
    expect(cubit.state.photos, hasLength(5));
    expect(cubit.photoRoom, 0);
    await until(() => !cubit.state.isUploadingPhotos);

    cubit.removePhoto(cubit.state.photos.first.id);
    source.fail = true;
    cubit.addPhotos([file('x.jpg')]);
    await until(() => cubit.state.photos.last.hasFailed);
    expect(cubit.state.photos, hasLength(5));
    expect(cubit.photoRoom, 1);
  });

  test('a photo removed while uploading does not come back', () async {
    source.gate = Completer();
    cubit.addPhotos([file('a.jpg')]);
    await until(() => source.sent.isNotEmpty);
    cubit.removePhoto(cubit.state.photos.single.id);
    source.gate!.complete();
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(cubit.state.photos, isEmpty);
  });

  test('reads the URL whatever the shape of the answer', () async {
    for (final data in [
      'https://x/a.jpg',
      ['https://x/a.jpg'],
      {'url': 'https://x/a.jpg'},
      {'imageUrl': 'https://x/a.jpg'},
      {
        'images': [
          {'url': 'https://x/a.jpg'}
        ]
      },
    ]) {
      source.answer = {
        'meta': {'success': true},
        'data': data
      };
      final result = await cubit.repository.uploadPhoto('a.jpg');
      expect(result.dataOrNull, 'https://x/a.jpg', reason: '$data');
    }
    source.answer = {
      'meta': {'success': true},
      'data': {'id': 1}
    };
    expect((await cubit.repository.uploadPhoto('a.jpg')).dataOrNull, isNull);
  });

  group('suggestions write into the note', () {
    test('added, then taken out again', () {
      expect(toggleNoteSuggestion('', 'Khó vận động', 250), 'Khó vận động');
      expect(toggleNoteSuggestion('Đau gối', 'Khó vận động', 250),
          'Đau gối, Khó vận động');
      expect(toggleNoteSuggestion('Đau gối.', 'Khó vận động', 250),
          'Đau gối. Khó vận động');
      expect(toggleNoteSuggestion('Đau gối, Khó vận động', 'Khó vận động', 250),
          'Đau gối');
      expect(toggleNoteSuggestion('Khó vận động, Đau gối', 'Khó vận động', 250),
          'Đau gối');
      expect(toggleNoteSuggestion('A, Khó vận động, B', 'Khó vận động', 250),
          'A, B');
    });

    test('nothing when it would pass the limit', () {
      expect(toggleNoteSuggestion('a' * 245, 'Khó vận động', 250), isNull);
    });
  });
}
