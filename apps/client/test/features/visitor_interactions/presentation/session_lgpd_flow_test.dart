import 'package:client/core/design_system/design_system.dart';
import 'package:client/core/network/api/api_exceptions.dart';
import 'package:client/core/privacy/consent_state.dart';
import 'package:client/core/privacy/privacy_notifier.dart';
import 'package:client/core/privacy/privacy_storage.dart';
import 'package:client/core/session/session_notifier.dart';
import 'package:client/core/telemetry/buffer/telemetry_buffer_item.dart';
import 'package:client/core/telemetry/buffer/telemetry_buffer_service.dart';
import 'package:client/core/telemetry/buffer/telemetry_buffer_storage.dart';
import 'package:client/features/settings/settings_screen.dart';
import 'package:client/features/visitor_interactions/data/visitor_interaction_models.dart';
import 'package:client/features/visitor_interactions/data/visitor_interactions_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _InMemoryBufferStorage implements TelemetryBufferStorage {
  final Map<String, TelemetryBufferItem> _items = {};
  bool cleared = false;

  @override
  Future<void> clear() async {
    cleared = true;
    _items.clear();
  }

  @override
  Future<int> count() async => _items.length;

  @override
  Future<void> delete(String id) async {
    _items.remove(id);
  }

  @override
  Future<void> deleteBatch(List<String> keys) async {
    for (final k in keys) {
      _items.remove(k);
    }
  }

  @override
  Future<List<TelemetryBufferItem>> getAll() async => _items.values.toList();

  @override
  Future<void> init() async {}

  @override
  Future<void> put(String key, TelemetryBufferItem item) async {
    _items[key] = item;
  }
}

class _FakeSessionRepository extends Fake
    implements VisitorInteractionsRepository {
  Object? deleteError;
  String? deletedSessionId;

  @override
  Future<SessionHistory> getSessionHistory(
    String sessionId, {
    int limit = 50,
  }) async {
    return SessionHistory(
      sessionId: sessionId,
      telemetryEvents: [
        SessionTelemetryItem(
          eventId: 'tel-1',
          timestamp: DateTime.utc(2026, 12, 6, 17, 0),
          source: 'app_web',
          category: 'interacao_tela',
          payload: const {'screen_name': 'HomeScreen'},
        ),
      ],
      eventCheckins: [
        SessionCheckinItem(
          checkinId: 'chk-1',
          eventId: 'ev-1',
          eventTitle: 'Feira Tecnológica DSM',
          method: 'qr_code',
          checkedInAt: DateTime.utc(2026, 12, 6, 17, 15),
        ),
      ],
      quizSubmissions: [
        SessionQuizItem(
          submissionId: 'sub-1',
          dominantProfile: 'fullstack',
          percentages: const {'fullstack': 45.0},
          submittedAt: DateTime.utc(2026, 12, 6, 17, 10),
        ),
      ],
    );
  }

  @override
  Future<SessionDeletionSummary> deleteSession(String sessionId) async {
    deletedSessionId = sessionId;
    if (deleteError != null) throw deleteError!;
    return SessionDeletionSummary(
      sessionId: sessionId,
      telemetryEvents: 1,
      eventCheckins: 1,
      quizSubmissions: 1,
      unlinkedContactMessages: 0,
    );
  }
}

void main() {
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  group('SettingsScreen Session History & Coordinated LGPD Deletion (RF12)', () {
    testWidgets('displays session history and runs coordinated remote + local deletion after confirmation', (tester) async {
      final repo = _FakeSessionRepository();
      final bufferStorage = _InMemoryBufferStorage();
      final bufferService = TelemetryBufferService(storage: bufferStorage);
      await bufferService.enqueue(
        topic: 'dsm/prod/app/interacao/tela',
        payload: {'screen_name': 'HomeScreen'},
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            visitorInteractionsRepositoryProvider.overrideWithValue(repo),
            telemetryBufferServiceProvider.overrideWithValue(bufferService),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const SettingsScreen(),
          ),
        ),
      );

      final container = ProviderScope.containerOf(
        tester.element(find.byType(MaterialApp)),
      );
      await container.read(privacyNotifierProvider.notifier).acceptAll();
      await tester.pumpAndSettle();

      final activeSession = container.read(sessionNotifierProvider)!;
      expect(find.text('Histórico da Minha Sessão'), findsOneWidget);
      expect(find.textContaining('Feira Tecnológica DSM'), findsOneWidget);
      expect(find.textContaining('Full-Stack Multiplataforma'), findsOneWidget);

      final deleteBtn = find.byKey(const Key('btn_delete_all_data'));
      await tester.ensureVisible(deleteBtn);
      await tester.tap(deleteBtn);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('btn_confirm_delete_all_data')), findsOneWidget);
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(container.read(sessionNotifierProvider), activeSession);

      await tester.tap(deleteBtn);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('btn_confirm_delete_all_data')));
      await tester.pumpAndSettle();

      expect(repo.deletedSessionId, activeSession);
      expect(bufferStorage.cleared, isTrue);
      expect(container.read(sessionNotifierProvider), isNull);
      expect(
        container.read(privacyNotifierProvider).status,
        ConsentStatus.undetermined,
      );
    });

    testWidgets('informs user when offline during remote deletion and offers local-only cleanup', (tester) async {
      final repo = _FakeSessionRepository()
        ..deleteError = const NetworkOfflineException();
      final bufferStorage = _InMemoryBufferStorage();
      final bufferService = TelemetryBufferService(storage: bufferStorage);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            visitorInteractionsRepositoryProvider.overrideWithValue(repo),
            telemetryBufferServiceProvider.overrideWithValue(bufferService),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const SettingsScreen(),
          ),
        ),
      );

      final container = ProviderScope.containerOf(
        tester.element(find.byType(MaterialApp)),
      );
      await container.read(privacyNotifierProvider.notifier).acceptAll();
      await tester.pumpAndSettle();

      final deleteBtn = find.byKey(const Key('btn_delete_all_data'));
      await tester.ensureVisible(deleteBtn);
      await tester.tap(deleteBtn);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('btn_confirm_delete_all_data')));
      await tester.pumpAndSettle();

      expect(find.text('Dispositivo sem conexão'), findsOneWidget);
      expect(container.read(sessionNotifierProvider), isNotNull);

      await tester.tap(find.byKey(const Key('btn_delete_local_only')));
      await tester.pumpAndSettle();

      expect(bufferStorage.cleared, isTrue);
      expect(container.read(sessionNotifierProvider), isNull);
    });

    testWidgets('supports retry recovery after offline deletion error and renders dialog cleanly at 320px TextScaler 2.0', (tester) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      var attempts = 0;
      final repo = _RetrySessionRepository(() async {
        attempts++;
        if (attempts == 1) {
          throw const NetworkOfflineException();
        }
      });
      final bufferStorage = _InMemoryBufferStorage();
      final bufferService = TelemetryBufferService(storage: bufferStorage);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            visitorInteractionsRepositoryProvider.overrideWithValue(repo),
            telemetryBufferServiceProvider.overrideWithValue(bufferService),
          ],
          child: MaterialApp(
            theme: AppTheme.dark(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: const TextScaler.linear(2.0),
              ),
              child: child!,
            ),
            home: const SettingsScreen(),
          ),
        ),
      );

      final container = ProviderScope.containerOf(
        tester.element(find.byType(MaterialApp)),
      );
      await container.read(privacyNotifierProvider.notifier).acceptAll();
      await tester.pumpAndSettle();

      final deleteBtn = find.byKey(const Key('btn_delete_all_data'));
      await tester.ensureVisible(deleteBtn);
      await tester.tap(deleteBtn);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('btn_confirm_delete_all_data')));
      await tester.pumpAndSettle();

      expect(find.text('Dispositivo sem conexão'), findsOneWidget);
      await tester.tap(find.text('Tentar novamente'));
      await tester.pumpAndSettle();

      expect(attempts, 2);
      expect(bufferStorage.cleared, isTrue);
      expect(container.read(sessionNotifierProvider), isNull);
      expect(tester.takeException(), isNull);
    });
  });
}

class _RetrySessionRepository extends _FakeSessionRepository {
  final Future<void> Function() onDelete;

  _RetrySessionRepository(this.onDelete);

  @override
  Future<SessionDeletionSummary> deleteSession(String sessionId) async {
    await onDelete();
    return SessionDeletionSummary(
      sessionId: sessionId,
      telemetryEvents: 0,
      eventCheckins: 0,
      quizSubmissions: 0,
      unlinkedContactMessages: 0,
    );
  }
}
