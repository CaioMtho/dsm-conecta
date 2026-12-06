import 'package:client/core/design_system/components/ds_card.dart';
import 'package:client/core/design_system/theme/app_custom_colors.dart';
import 'package:client/core/design_system/theme/app_theme.dart';
import 'package:client/core/design_system/tokens/app_elevation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Widget wrap(Widget child, {ThemeData? theme}) {
    return MaterialApp(
      theme: theme ?? AppTheme.light(),
      home: Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: child,
        ),
      ),
    );
  }

  group('DsCard', () {
    testWidgets('renders base constructor and all 3 semantic factories', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrap(
          Column(
            children: [
              const DsCard(child: Text('Conteúdo genérico')),
              DsCard.institutional(
                title: 'Sobre o Curso DSM',
                subtitle: 'FATEC Zona Sul',
                body: const Text('Formação em desenvolvimento multiplataforma.'),
                leading: const Icon(Icons.school),
              ),
              DsCard.subject(
                code: 'DSM-101',
                title: 'Desenvolvimento Web I',
                semesterLabel: '1º Semestre',
                workloadLabel: '80h',
                description: 'Fundamentos de HTML, CSS e acessibilidade.',
              ),
              DsCard.project(
                title: 'DSM Conecta',
                summary: 'App institucional com telemetria MQTT e TimescaleDB.',
                technologies: const ['Flutter', 'FastAPI', 'TimescaleDB'],
                semesterLabel: '2026/2',
              ),
            ],
          ),
        ),
      );

      expect(find.text('Conteúdo genérico'), findsOneWidget);
      expect(find.text('Sobre o Curso DSM'), findsOneWidget);
      expect(find.text('DSM-101'), findsOneWidget);
      expect(find.text('Desenvolvimento Web I'), findsOneWidget);
      expect(find.text('80h'), findsOneWidget);
      expect(find.text('DSM Conecta'), findsOneWidget);
      expect(find.text('Flutter'), findsOneWidget);
      expect(find.text('FastAPI'), findsOneWidget);
    });

    testWidgets('interactive card elevates on hover, shows focusRing on focus and fires onTap', (
      tester,
    ) async {
      var tapped = false;
      final handle = tester.ensureSemantics();
      try {
        await tester.pumpWidget(
          wrap(
            DsCard.institutional(
              title: 'Card Interativo',
              body: const Text('Toque para detalhes'),
              semanticLabel: 'Abrir detalhes do curso',
              onTap: () => tapped = true,
            ),
          ),
        );

        final cardSemantics = tester.getSemantics(
          find.bySemanticsLabel('Abrir detalhes do curso'),
        );
        expect(
          cardSemantics.getSemanticsData().hasAction(SemanticsAction.tap),
          isTrue,
        );

        Material cardMaterial() => tester.widget<Material>(
              find.descendant(
                of: find.byType(DsCard),
                matching: find.byKey(DsCard.surfaceKey),
              ),
            );

        expect(cardMaterial().elevation, AppElevation.level1);

        final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
        await gesture.addPointer(location: Offset.zero);
        addTearDown(gesture.removePointer);

        await gesture.moveTo(tester.getCenter(find.byType(DsCard)));
        await tester.pumpAndSettle();
        expect(cardMaterial().elevation, AppElevation.level2);

        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pumpAndSettle();
        final shape = cardMaterial().shape! as RoundedRectangleBorder;
        expect(shape.side.color, AppCustomColors.light.focusRing);
        expect(shape.side.width, 2.0);

        await tester.tap(find.byType(DsCard));
        await tester.pump();
        expect(tapped, isTrue);
      } finally {
        handle.dispose();
      }
    });

    testWidgets('subject and project cards render without overflow at TextScaler 2.0 on 320px width', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(320, 800),
              textScaler: TextScaler.linear(2.0),
            ),
            child: Scaffold(
              body: SingleChildScrollView(
                child: SizedBox(
                  width: 320,
                  child: Column(
                    children: [
                      DsCard.subject(
                        code: 'DSM-504',
                        title: 'Programação para Dispositivos Móveis II',
                        semesterLabel: '5º Semestre',
                        workloadLabel: '80h',
                        description: 'Arquitetura reativa e offline-first.',
                      ),
                      const SizedBox(height: 16),
                      DsCard.project(
                        title: 'Sistema Integrado de Telemetria Acadêmica',
                        summary: 'Plataforma multiplataforma de monitoramento.',
                        technologies: const ['Flutter', 'TimescaleDB', 'Mosquitto'],
                        semesterLabel: '2026/2',
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
    });
  });
}
