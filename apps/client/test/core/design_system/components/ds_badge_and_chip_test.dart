import 'package:client/core/design_system/components/ds_badge.dart';
import 'package:client/core/design_system/components/ds_chip.dart';
import 'package:client/core/design_system/theme/app_custom_colors.dart';
import 'package:client/core/design_system/theme/app_theme.dart';
import 'package:client/core/design_system/tokens/app_colors.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Widget wrap(Widget child, {ThemeData? theme}) {
    return MaterialApp(
      theme: theme ?? AppTheme.light(),
      home: Scaffold(body: Center(child: child)),
    );
  }

  group('DsBadge', () {
    testWidgets('renders all 6 semantic tones with theme container colors', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrap(
          const Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              DsBadge(label: 'Institucional', tone: DsBadgeTone.primary),
              DsBadge(
                label: 'Publicado',
                tone: DsBadgeTone.success,
                icon: Icons.check_circle,
              ),
              DsBadge(label: 'Pendente', tone: DsBadgeTone.warning),
              DsBadge(label: 'Informação', tone: DsBadgeTone.info),
              DsBadge(label: 'Erro', tone: DsBadgeTone.error),
              DsBadge(label: 'Rascunho', tone: DsBadgeTone.neutral),
            ],
          ),
        ),
      );

      expect(find.byIcon(Icons.check_circle), findsOneWidget);

      final expectedBackgrounds = <String, Color>{
        'Institucional': AppColors.lightPrimaryContainer,
        'Publicado': AppCustomColors.light.successContainer,
        'Pendente': AppCustomColors.light.warningContainer,
        'Informação': AppCustomColors.light.infoContainer,
        'Erro': AppColors.lightErrorContainer,
        'Rascunho': AppCustomColors.light.neutralContainer,
      };

      for (final entry in expectedBackgrounds.entries) {
        final container = tester.widget<Container>(
          find.ancestor(
            of: find.text(entry.key),
            matching: find.byType(Container),
          ).first,
        );
        final decoration = container.decoration! as BoxDecoration;
        expect(decoration.color, entry.value);
      }
    });

    testWidgets('exposes semantic label', (tester) async {
      final handle = tester.ensureSemantics();
      try {
        await tester.pumpWidget(
          wrap(
            const DsBadge(
              label: 'Ativo',
              tone: DsBadgeTone.success,
              semanticLabel: 'Status do consentimento: ativo',
            ),
          ),
        );

        expect(
          find.bySemanticsLabel('Status do consentimento: ativo'),
          findsOneWidget,
        );
      } finally {
        handle.dispose();
      }
    });
  });

  group('DsChip', () {
    testWidgets('renders informative, action and selectable filter chips', (
      tester,
    ) async {
      var actionPressed = false;
      var selected = false;

      await tester.pumpWidget(
        wrap(
          StatefulBuilder(
            builder: (context, setState) {
              return Wrap(
                spacing: 8,
                children: [
                  const DsChip(label: 'Flutter', icon: Icons.code),
                  DsChip(
                    label: 'Compartilhar',
                    onPressed: () => actionPressed = true,
                  ),
                  DsChip(
                    label: 'Mobile',
                    selected: selected,
                    onSelected: (value) => setState(() => selected = value),
                  ),
                ],
              );
            },
          ),
        ),
      );

      expect(find.byType(Chip), findsOneWidget);
      expect(find.byType(ActionChip), findsOneWidget);
      expect(find.byType(FilterChip), findsOneWidget);

      await tester.tap(find.text('Compartilhar'));
      await tester.pump();
      expect(actionPressed, isTrue);

      final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await gesture.addPointer(location: Offset.zero);
      addTearDown(gesture.removePointer);
      await gesture.moveTo(tester.getCenter(find.text('Mobile')));
      await tester.pump();

      await tester.tap(find.text('Mobile'));
      await tester.pumpAndSettle();
      expect(selected, isTrue);
    });

    testWidgets('renders badges and chips at TextScaler 2.0 in 320px width without overflow', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(320, 640),
              textScaler: TextScaler.linear(2.0),
            ),
            child: const Scaffold(
              body: SizedBox(
                width: 320,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DsBadge(
                      label: 'Desenvolvimento Multiplataforma',
                      tone: DsBadgeTone.primary,
                      icon: Icons.school,
                    ),
                    SizedBox(height: 8),
                    DsChip(label: 'TimescaleDB & MQTT'),
                  ],
                ),
              ),
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
    });

    testWidgets('interactive DsChip with semanticLabel preserves SemanticsAction.tap', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      try {
        await tester.pumpWidget(
          wrap(
            DsChip(
              label: 'Flutter',
              semanticLabel: 'Filtrar projetos por Flutter',
              selected: false,
              onSelected: (_) {},
            ),
          ),
        );

        final node = tester.getSemantics(
          find.bySemanticsLabel('Filtrar projetos por Flutter'),
        );
        expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
      } finally {
        handle.dispose();
      }
    });
  });
}
