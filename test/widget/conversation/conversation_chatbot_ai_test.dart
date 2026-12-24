@Tags(['regression'])
library;

import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medical/res/R.dart';
import 'package:medical/src/model/repository/app_repository.dart';
import 'package:medical/src/model/response/chat_supabase_response.dart';
import 'package:medical/src/model/service/api_result.dart';
import 'package:medical/src/model/service/network_exceptions.dart';
import 'package:medical/src/widget/conversation/conversation_chatbot_ai.dart';

import '../../helpers/firebase_test_mocks.dart';
import '../../helpers/localized_app.dart';

// Crashlytics A2 (_ConversationChatbotAiState.conversationInit, "Null check
// operator used on a null value" in State.setState): the user left the
// chatbot while getMyConversation() was still running, and the callbacks then
// called setState on the disposed State and could open a Supabase
// subscription nobody cancels. Also: when getSupabaseConfig() or
// createConversation() failed, the spinner never stopped.
//
// The fake Supabase init does nothing, so Supabase is never initialised in
// these tests: if the widget ever reached _subscribeToMessages(), reading
// Supabase.instance would throw and fail the test.

class _FakeChatRepository implements AppRepository {
  ApiResult<SupabaseConfigResponse> configResult = ApiResult.success(
      data: SupabaseConfigResponse(
          supabaseUrl: 'https://example.invalid', supabaseKey: 'test'));

  /// Each getMyConversation() call takes the next completer.
  final List<Completer<ApiResult<ConversationListResponse>>> conversationCalls =
      [];

  ApiResult<CreateConversationResponse> createResult =
      ApiResult.success(data: CreateConversationResponse(meta: null, data: 'c1'));
  int createCalls = 0;

  @override
  Future<ApiResult<SupabaseConfigResponse>> getSupabaseConfig() async =>
      configResult;

  @override
  Future<ApiResult<ConversationListResponse>> getMyConversation() {
    final completer = Completer<ApiResult<ConversationListResponse>>();
    conversationCalls.add(completer);
    return completer.future;
  }

  @override
  Future<ApiResult<CreateConversationResponse>> createConversation(
      CreateConversationRequest request) async {
    createCalls++;
    return createResult;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => Future<ApiResult<Never>>.value(
        const ApiResult<Never>.failure(
            error: NetworkExceptions.notFound('not faked')),
      );
}

ApiResult<ConversationListResponse> _list(List<ConversationModel> items) =>
    ApiResult.success(data: ConversationListResponse(data: items));

final _oneConversation = [ConversationModel(id: 'conv-1', title: 'Chat')];

void main() {
  setUpAll(() async {
    await initTestLocalization();
    await setUpFirebaseMocks();
  });

  late _FakeChatRepository repo;

  setUp(() => repo = _FakeChatRepository());

  Future<void> openChat(WidgetTester tester) async {
    await pumpLocalized(tester,
        home: ConversationChatbotAi(
            repository: repo, initSupabase: (_) async {}));
    await tester.pump();
  }

  Future<void> leaveChat(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
  }

  group('leaving while getMyConversation() is still running', () {
    testWidgets('then it returns a conversation: no setState, no subscription',
        (tester) async {
      await openChat(tester);
      expect(repo.conversationCalls, hasLength(1));

      await leaveChat(tester);
      repo.conversationCalls.single.complete(_list(_oneConversation));
      await tester.pump();

      expect(tester.takeException(), isNull);
    });

    testWidgets('then it returns no conversation: none is created',
        (tester) async {
      await openChat(tester);
      await leaveChat(tester);
      repo.conversationCalls.single.complete(_list([]));
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(repo.createCalls, 0);
    });

    testWidgets('then it fails: no setState', (tester) async {
      await openChat(tester);
      await leaveChat(tester);
      repo.conversationCalls.single.complete(
          const ApiResult.failure(error: NetworkExceptions.sendTimeout()));
      await tester.pump();

      expect(tester.takeException(), isNull);
    });
  });

  group('load failures stop the spinner and offer a retry', () {
    testWidgets('getSupabaseConfig() fails', (tester) async {
      repo.configResult =
          const ApiResult.failure(error: NetworkExceptions.sendTimeout());
      await openChat(tester);

      expect(find.text(R.string.conversation_load_error.tr()), findsOneWidget);
      expect(repo.conversationCalls, isEmpty);

      // Retry goes through the whole load again.
      repo.configResult = ApiResult.success(
          data: SupabaseConfigResponse(
              supabaseUrl: 'https://example.invalid', supabaseKey: 'test'));
      await tester.tap(find.text(R.string.retry.tr()));
      await tester.pump();
      expect(repo.conversationCalls, hasLength(1));
    });

    testWidgets('getMyConversation() fails: error, no conversation created',
        (tester) async {
      await openChat(tester);
      repo.conversationCalls.single.complete(
          const ApiResult.failure(error: NetworkExceptions.sendTimeout()));
      await tester.pump();

      expect(find.text(R.string.conversation_load_error.tr()), findsOneWidget);
      expect(repo.createCalls, 0);
    });

    testWidgets('createConversation() fails', (tester) async {
      repo.createResult =
          const ApiResult.failure(error: NetworkExceptions.sendTimeout());
      await openChat(tester);
      repo.conversationCalls.single.complete(_list([]));
      await tester.pump();

      expect(repo.createCalls, 1);
      expect(find.text(R.string.conversation_load_error.tr()), findsOneWidget);
    });

    testWidgets(
        'list still empty after creating one: error, no second create',
        (tester) async {
      await openChat(tester);
      repo.conversationCalls.single.complete(_list([]));
      await tester.pump();
      expect(repo.createCalls, 1);
      expect(repo.conversationCalls, hasLength(2));

      repo.conversationCalls.last.complete(_list([]));
      await tester.pump();

      expect(repo.createCalls, 1);
      expect(find.text(R.string.conversation_load_error.tr()), findsOneWidget);
    });
  });
}
