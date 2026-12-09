import 'dart:convert';

import 'package:digit_forms_engine/forms_engine.dart';
import 'package:digit_forms_engine/pages/forms_render.dart';
import 'package:digit_ui_components/widgets/molecules/digit_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import 'widget_test.dart' show wrapWithMaterialApp;

/// One-page form with a custom `scanner` field, optionally flagged
/// `conditions.footer`.
String footerSchema({required bool inFooter}) => jsonEncode({
      'name': 'footerFields',
      'version': 1,
      'pages': {
        'details': {
          'type': 'object',
          'label': 'DETAILS',
          'order': 1,
          'actionLabel': 'Submit',
          'properties': {
            'name': {'type': 'string', 'label': 'NAME', 'format': 'text'},
            'scanner': {
              'type': 'dynamic',
              'format': 'custom',
              'label': 'SCANNER',
              if (inFooter) 'conditions': {'footer': true},
            },
          },
        },
      },
    });

void main() {
  late FormsBloc formsBloc;

  setUp(() => formsBloc = FormsBloc());
  tearDown(() => formsBloc.close());

  Future<void> pumpForm(WidgetTester tester, {required bool inFooter}) async {
    tester.view.physicalSize = const Size(414, 896);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    formsBloc.add(FormsEvent.load(schemas: [footerSchema(inFooter: inFooter)]));
    await tester.pump();
    await tester.pumpWidget(wrapWithMaterialApp(
      BlocProvider<FormsBloc>.value(
        value: formsBloc,
        child: const FormsRenderPage(
          pageName: 'details',
          currentSchemaKey: 'footerFields',
          customComponents: [
            {'scanner': Text('SCANNER_COMPONENT')},
          ],
        ),
      ),
    ));
    await tester.pumpAndSettle();
  }

  /// The DigitCard that directly holds [text] (the innermost card).
  Finder cardOf(String text) => find
      .ancestor(of: find.text(text), matching: find.byType(DigitCard))
      .first;

  testWidgets('a footer field renders in the footer card with Submit',
      (tester) async {
    await pumpForm(tester, inFooter: true);

    expect(find.text('SCANNER_COMPONENT'), findsOneWidget);
    expect(
      find.descendant(
          of: cardOf('SCANNER_COMPONENT'), matching: find.text('Submit')),
      findsOneWidget,
    );
    expect(
      find.descendant(
          of: cardOf('SCANNER_COMPONENT'), matching: find.text('DETAILS')),
      findsNothing,
    );
  });

  testWidgets('without the flag the field stays in the page card',
      (tester) async {
    await pumpForm(tester, inFooter: false);

    expect(find.text('SCANNER_COMPONENT'), findsOneWidget);
    expect(
      find.descendant(
          of: cardOf('SCANNER_COMPONENT'), matching: find.text('DETAILS')),
      findsOneWidget,
    );
    expect(
      find.descendant(
          of: cardOf('SCANNER_COMPONENT'), matching: find.text('Submit')),
      findsNothing,
    );
  });
}
