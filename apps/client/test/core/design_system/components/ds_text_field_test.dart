import 'package:client/core/design_system/components/ds_text_field.dart';
import 'package:client/core/design_system/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Widget wrap(Widget child) {
    return MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(
        body: Padding(padding: const EdgeInsets.all(16), child: child),
      ),
    );
  }

  group('DsTextField', () {
    testWidgets('renders label, hint, helper and notifies onChanged', (
      tester,
    ) async {
      String? lastValue;

      await tester.pumpWidget(
        wrap(
          DsTextField(
            label: 'E-mail institucional',
            hintText: 'nome@fatec.sp.gov.br',
            helperText: 'Opcional para retorno da coordenação',
            onChanged: (val) => lastValue = val,
          ),
        ),
      );

      expect(find.text('E-mail institucional'), findsOneWidget);
      expect(find.text('Opcional para retorno da coordenação'), findsOneWidget);

      await tester.enterText(find.byType(TextFormField), 'aluno@fatec.sp.gov.br');
      await tester.pump();

      expect(lastValue, 'aluno@fatec.sp.gov.br');
    });

    testWidgets('displays errorText with error styling and supports FocusNode', (
      tester,
    ) async {
      final focusNode = FocusNode();
      addTearDown(focusNode.dispose);

      await tester.pumpWidget(
        wrap(
          DsTextField(
            label: 'Assunto',
            errorText: 'Informe o assunto da dúvida',
            focusNode: focusNode,
          ),
        ),
      );

      expect(find.text('Informe o assunto da dúvida'), findsOneWidget);

      focusNode.requestFocus();
      await tester.pump();
      expect(focusNode.hasFocus, isTrue);
    });

    testWidgets('prevents input when enabled is false', (tester) async {
      final controller = TextEditingController(text: 'Inicial');
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        wrap(
          DsTextField(
            controller: controller,
            label: 'Somente leitura',
            enabled: false,
          ),
        ),
      );

      final field = tester.widget<TextFormField>(find.byType(TextFormField));
      expect(field.enabled, isFalse);
    });
  });
}
