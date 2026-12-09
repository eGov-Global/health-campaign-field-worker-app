import 'dart:convert';

import 'package:digit_forms_engine/forms_engine.dart';
import 'package:digit_forms_engine/pages/forms_render.dart';
import 'package:digit_ui_components/widgets/atoms/pop_up_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import 'widget_test.dart' show wrapWithMaterialApp;

/// One-page form whose submit popup has a comment input (`showAlertPopUp.body`).
String alertBodySchema({required bool mandatory}) => jsonEncode({
      'name': 'alertBody',
      'version': 1,
      'pages': {
        'details': {
          'type': 'object',
          'label': 'DETAILS',
          'order': 1,
          'actionLabel': 'Submit',
          'showAlertPopUp': {
            'title': 'CONFIRM',
            'description': 'CONFIRM_DESCRIPTION',
            'primaryActionLabel': 'Proceed',
            'secondaryActionLabel': 'Go back',
            'body': [
              {
                'type': 'string',
                'format': 'textArea',
                'fieldName': 'COMMENT',
                'label': 'Comment',
                'mandatory': mandatory,
              }
            ],
          },
          'properties': {
            'name': {'type': 'string', 'label': 'NAME', 'format': 'text'},
          },
        },
      },
    });

void main() {
  late FormsBloc formsBloc;

  setUp(() => formsBloc = FormsBloc());
  tearDown(() => formsBloc.close());

  /// Loads the form, taps Submit and waits for the confirmation popup.
  Future<void> openSubmitPopup(WidgetTester tester,
      {required bool mandatory}) async {
    tester.view.physicalSize = const Size(414, 896);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    formsBloc.add(
        FormsEvent.load(schemas: [alertBodySchema(mandatory: mandatory)]));
    await tester.pump();
    await tester.pumpWidget(wrapWithMaterialApp(
      BlocProvider<FormsBloc>.value(
        value: formsBloc,
        child: const FormsRenderPage(
          pageName: 'details',
          currentSchemaKey: 'alertBody',
        ),
      ),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Submit'));
    // Submit waits 200ms before validating, then opens the popup.
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pump(const Duration(milliseconds: 400));
  }

  Finder popupTextField() => find.descendant(
        of: find.byType(Popup),
        matching: find.byType(TextField),
      );

  testWidgets('submits the comment typed in the confirmation popup',
      (tester) async {
    await openSubmitPopup(tester, mandatory: false);

    expect(popupTextField(), findsOneWidget);
    await tester.enterText(popupTextField(), 'late start');
    await tester.pump();

    await tester.tap(find.text('Proceed'));
    await tester.pump();
    // After submitting, the page pops form routes with auto_route, which this
    // test app doesn't provide.
    tester.takeException();

    final state = formsBloc.state;
    expect(state, isA<FormsSubmittedState>());
    expect(
      (state as FormsSubmittedState).formData['details']?['COMMENT'],
      'late start',
    );
  });

  testWidgets('an empty optional comment is submitted as null',
      (tester) async {
    await openSubmitPopup(tester, mandatory: false);

    await tester.tap(find.text('Proceed'));
    await tester.pump();
    tester.takeException();

    final state = formsBloc.state as FormsSubmittedState;
    expect(state.formData['details']!.containsKey('COMMENT'), isTrue);
    expect(state.formData['details']!['COMMENT'], isNull);
  });

  testWidgets('a mandatory comment blocks submit until it is filled',
      (tester) async {
    await openSubmitPopup(tester, mandatory: true);

    await tester.tap(find.text('Proceed'));
    await tester.pump();

    expect(find.textContaining('Comment is required'), findsOneWidget);
    expect(formsBloc.state, isNot(isA<FormsSubmittedState>()));
    expect(find.byType(Popup), findsOneWidget);
  });
}
