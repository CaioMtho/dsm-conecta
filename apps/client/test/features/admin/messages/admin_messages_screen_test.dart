import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dio/dio.dart';

import 'package:client/core/network/api/api_client.dart';
import 'package:client/core/network/api/api_config.dart';
import 'package:client/features/admin/content/admin_content_models.dart';
import 'package:client/features/admin/content/admin_content_repository.dart';
import 'package:client/features/admin/messages/admin_messages_screen.dart';

class FakeApiClient extends ApiClient {
  FakeApiClient()
      : super(
          config: const ApiConfig(apiBaseUrl: 'http://localhost:8000'),
          dio: Dio(),
        );
}

class FakeAdminContentRepository extends AdminContentRepository {
  final List<AdminContactMessage> messages;
  final List<String> resolvedCalls = [];

  FakeAdminContentRepository({required this.messages})
      : super(apiClient: FakeApiClient());

  @override
  Future<AdminPage<AdminContactMessage>> listContactMessages({
    bool? isResolved,
    int limit = 20,
    int offset = 0,
  }) async {
    final filtered = messages.where((m) {
      if (isResolved == null) return true;
      return m.isResolved == isResolved;
    }).toList();

    return AdminPage(
      items: filtered.skip(offset).take(limit).toList(),
      total: filtered.length,
      limit: limit,
      offset: offset,
    );
  }

  @override
  Future<AdminContactMessage> resolveContactMessage(
    String id, {
    required bool isResolved,
  }) async {
    resolvedCalls.add('$id:$isResolved');
    final index = messages.indexWhere((m) => m.id == id);
    if (index >= 0) {
      final old = messages[index];
      final updated = AdminContactMessage(
        id: old.id,
        sessionId: old.sessionId,
        senderName: old.senderName,
        senderEmail: old.senderEmail,
        subject: old.subject,
        message: old.message,
        isResolved: isResolved,
        resolvedBy: isResolved ? 'Admin' : null,
        resolvedAt: isResolved ? DateTime.now() : null,
        createdAt: old.createdAt,
      );
      messages[index] = updated;
      return updated;
    }
    throw Exception('Message not found');
  }
}

void main() {
  final sampleMessage = AdminContactMessage(
    id: 'msg-1',
    sessionId: 'session-1',
    senderName: 'João Silva',
    senderEmail: 'joao@example.com',
    subject: 'Dúvida sobre o curso',
    message: 'Gostaria de saber mais sobre o TCC.',
    isResolved: false,
    createdAt: DateTime(2026, 5, 1, 10, 0),
  );

  final resolvedMessage = AdminContactMessage(
    id: 'msg-2',
    sessionId: 'session-2',
    senderName: null,
    senderEmail: null,
    subject: 'Inscrição',
    message: 'Como faço para me inscrever?',
    isResolved: true,
    resolvedBy: 'Admin',
    resolvedAt: DateTime(2026, 5, 2, 11, 0),
    createdAt: DateTime(2026, 5, 1, 9, 0),
  );

  testWidgets('AdminMessagesScreen renders pending messages and filters correctly', (tester) async {
    final fakeRepo = FakeAdminContentRepository(messages: [sampleMessage, resolvedMessage]);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          adminContentRepositoryProvider.overrideWithValue(fakeRepo),
        ],
        child: const MaterialApp(
          home: AdminMessagesScreen(),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Dúvida sobre o curso'), findsOneWidget);
    expect(find.text('João Silva • joao@example.com'), findsOneWidget);
    expect(find.text('Gostaria de saber mais sobre o TCC.'), findsOneWidget);
    expect(find.text('Pendente'), findsOneWidget);

    await tester.tap(find.text('Resolvidas'));
    await tester.pumpAndSettle();

    expect(find.text('Inscrição'), findsOneWidget);
    expect(find.text('Visitante anônimo'), findsOneWidget);
    expect(find.text('Resolvida'), findsOneWidget);
  });

  testWidgets('Resolves pending message and reopens resolved message', (tester) async {
    final fakeRepo = FakeAdminContentRepository(messages: [sampleMessage]);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          adminContentRepositoryProvider.overrideWithValue(fakeRepo),
        ],
        child: const MaterialApp(
          home: AdminMessagesScreen(),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.byKey(const Key('resolve_message_msg-1')), findsOneWidget);
    await tester.tap(find.byKey(const Key('resolve_message_msg-1')));
    await tester.pumpAndSettle();

    expect(fakeRepo.resolvedCalls, contains('msg-1:true'));
    expect(find.text('Dúvida marcada como resolvida.'), findsOneWidget);
  });

  testWidgets('No overflow at 360x800 with TextScaler.linear(2.0)', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final fakeRepo = FakeAdminContentRepository(messages: [sampleMessage]);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          adminContentRepositoryProvider.overrideWithValue(fakeRepo),
        ],
        child: MaterialApp(
          builder: (context, child) {
            return MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: const TextScaler.linear(2.0),
              ),
              child: child!,
            );
          },
          home: const AdminMessagesScreen(),
        ),
      ),
    );

    await tester.pumpAndSettle();
    expect(find.text('Dúvida sobre o curso'), findsOneWidget);
  });
}
