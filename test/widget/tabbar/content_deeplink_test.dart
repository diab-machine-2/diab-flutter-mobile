@Tags(['regression'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:medical/src/widget/tabbar/content_deeplink.dart';

// Deep link lesson + activity: the "activity navigation in progress" guard in
// BranchioLinkConfig stayed set when a lesson link won or opening the
// activity threw, so later activity links were skipped for the session.

/// Mirrors BranchioLinkConfig's activity id + guard.
class _Links {
  String? activityId;
  bool navigating = false;

  String? consume() {
    final id = activityId;
    if (id != null) {
      activityId = null;
      navigating = true;
    }
    return id;
  }

  void release() {
    activityId = null;
    navigating = false;
  }
}

void main() {
  late _Links links;
  late List<String> shown;
  late List<String> opened;

  setUp(() {
    links = _Links();
    shown = [];
    opened = [];
  });

  Future<void> run({
    String? lessonId,
    Future<void> Function(String id)? openActivity,
  }) =>
      openContentDeeplink(
        lessonId: lessonId,
        hasActivity: links.activityId != null,
        consumeActivityId: links.consume,
        releaseActivity: links.release,
        showLibrary: () => shown.add('library'),
        showProgram: () => shown.add('program'),
        openActivity: openActivity ?? (id) async => opened.add(id),
      );

  test('lesson + activity: lesson opens and the guard is released', () async {
    links.activityId = 'a1';

    await run(lessonId: 'l1');

    expect(shown, ['library']);
    expect(opened, isEmpty);
    expect(links.navigating, isFalse);
    expect(links.activityId, isNull);
  });

  test('activity only: opens it, then releases the guard', () async {
    links.activityId = 'a1';

    await run();

    expect(shown, ['program']);
    expect(opened, ['a1']);
    expect(links.navigating, isFalse);
  });

  test('opening the activity throws: guard released anyway', () async {
    links.activityId = 'a1';

    await expectLater(
      run(openActivity: (_) async => throw StateError('no navigator')),
      throwsStateError,
    );

    expect(links.navigating, isFalse);
  });

  test('nothing pending: nothing happens', () async {
    await run();

    expect(shown, isEmpty);
    expect(links.navigating, isFalse);
  });
}
