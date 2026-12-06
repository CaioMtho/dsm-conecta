import 'package:client/core/design_system/components/ds_button.dart';
import 'package:client/core/design_system/theme/app_custom_colors.dart';
import 'package:client/core/design_system/theme/app_theme.dart';
import 'package:client/core/design_system/tokens/app_colors.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Widget wrap(Widget child, {ThemeData? theme}) {
    return MaterialApp(
      theme: theme ?? AppTheme.light(),
      home: Scaffold(body: Center(child: child)),
    );
  }

  group('DsButton', () {
    testWidgets('renders all 4 variants, icons and fires onPressed', (
      tester,
    ) async {
      var taps = 0;

      await tester.pumpWidget(
        wrap(
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DsButton(
                label: 'Primário',
                icon: Icons.send,
                variant: DsButtonVariant.primary,
                onPressed: () => taps++,
              ),
              DsButton(
                label: 'Secundário',
                variant: DsButtonVariant.secondary,
                onPressed: () => taps++,
              ),
              DsButton(
                label: 'Contorno',
                variant: DsButtonVariant.outlined,
                onPressed: () => taps++,
              ),
              DsButton(
                label: 'Texto',
                variant: DsButtonVariant.text,
                onPressed: () => taps++,
              ),
            ],
          ),
        ),
      );

      expect(find.byIcon(Icons.send), findsOneWidget);
      for (final text in ['Primário', 'Secundário', 'Contorno', 'Texto']) {
        await tester.tap(find.text(text));
      }
      await tester.pump();

      expect(taps, 4);
    });

    testWidgets('disabled state blocks taps and resolves forbidden cursor', (
      tester,
    ) async {
      final controller = WidgetStatesController();
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        wrap(
          DsButton(
            label: 'Desabilitado',
            onPressed: null,
            statesController: controller,
          ),
        ),
      );

      expect(controller.value.contains(WidgetState.disabled), isTrue);

      final button = tester.widget<FilledButton>(find.byType(FilledButton));
      final cursor = button.style?.mouseCursor?.resolve({WidgetState.disabled});
      expect(cursor, SystemMouseCursors.forbidden);
    });

    testWidgets('isLoading blocks onPressed, preserves high-contrast spinner and exposes loading semantics', (
      tester,
    ) async {
      var tapped = false;

      await tester.pumpWidget(
        wrap(
          DsButton(
            label: 'Enviando',
            isLoading: true,
            onPressed: () => tapped = true,
          ),
        ),
      );

      final indicator = tester.widget<CircularProgressIndicator>(
        find.byType(CircularProgressIndicator),
      );
      expect(indicator.semanticsLabel, 'Carregando');

      final button = tester.widget<FilledButton>(find.byType(FilledButton));
      final bg = button.style?.backgroundColor?.resolve({WidgetState.disabled});
      expect(bg, AppColors.lightPrimary);

      await tester.tap(find.byType(DsButton));
      await tester.pump();
      expect(tapped, isFalse);
    });

    testWidgets('tracks mouse hover state and uses click cursor', (
      tester,
    ) async {
      final controller = WidgetStatesController();
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        wrap(
          DsButton(
            label: 'Hover',
            onPressed: () {},
            statesController: controller,
          ),
        ),
      );

      final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await gesture.addPointer(location: Offset.zero);
      addTearDown(gesture.removePointer);

      await gesture.moveTo(tester.getCenter(find.byType(DsButton)));
      await tester.pumpAndSettle();

      expect(controller.value.contains(WidgetState.hovered), isTrue);

      final button = tester.widget<FilledButton>(find.byType(FilledButton));
      final cursor = button.style?.mouseCursor?.resolve({WidgetState.hovered});
      expect(cursor, SystemMouseCursors.click);
    });

    testWidgets('keyboard focus renders outer focusRing border', (tester) async {
      final controller = WidgetStatesController();
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        wrap(
          DsButton(
            label: 'Focar',
            onPressed: () {},
            statesController: controller,
          ),
        ),
      );

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();

      expect(controller.value.contains(WidgetState.focused), isTrue);

      final decorated = tester.widget<DecoratedBox>(
        find.byKey(DsButton.focusRingKey),
      );
      final decoration = decorated.decoration as BoxDecoration;
      expect(decoration.border?.top.color, AppCustomColors.light.focusRing);
      expect(decoration.border?.top.width, 2.0);
    });

    testWidgets('exposes semantic button label and tap action for screen readers', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      try {
        await tester.pumpWidget(
          wrap(
            DsButton(
              label: 'Enviar',
              semanticLabel: 'Enviar dúvida para coordenação',
              onPressed: () {},
            ),
          ),
        );

        final node = tester.getSemantics(
          find.bySemanticsLabel('Enviar dúvida para coordenação'),
        );
        expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
      } finally {
        handle.dispose();
      }
    });

    testWidgets('isDestructive applies error foreground color', (tester) async {
      await tester.pumpWidget(
        wrap(
          DsButton(
            label: 'Recusar',
            variant: DsButtonVariant.text,
            isDestructive: true,
            onPressed: () {},
          ),
        ),
      );

      final button = tester.widget<TextButton>(find.byType(TextButton));
      final fg = button.style?.foregroundColor?.resolve(<WidgetState>{});
      expect(fg, AppColors.lightError);
    });
  });
}
