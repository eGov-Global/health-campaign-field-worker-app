import 'package:digit_flow_builder/utils/function_registry.dart';
import 'package:digit_flow_builder/utils/utils.dart' show resolveValue;
import 'package:flutter_test/flutter_test.dart';

/// A FORM screen's onAction / onSecondaryAction get a contextData of
/// formData + navigation + entities, plus the page's registry widgetData and
/// stateWrapper (see ScreenBuilder). These check that `fn:` arguments in a
/// FORM action reach that state, as the markAttendance FORM relies on.
void main() {
  late List<dynamic> capturedArgs;

  setUp(() {
    capturedArgs = const [];
    FunctionRegistry.register('captureFormArgs', (args, stateData) {
      capturedArgs = args;
      return args.length;
    });
  });

  final register = {'id': 'REG-1'};
  final logs = [
    {'individualId': 'IND-1'}
  ];
  final widgetData = {
    'selectedDate': 1733702400000,
    'attendanceCollection': {'IND-1': 'present'},
  };

  Map<String, dynamic> formContext({String? comment}) => {
        'formData': {
          'markAttendance': {'markAttendanceList': true, 'COMMENT': comment},
        },
        'navigation': {'registerId': 'REG-1'},
        'entities': const [],
        'widgetData': widgetData,
        'stateWrapper': [
          {'AttendanceRegisterModel': register, 'attendanceLog': logs},
        ],
      };

  test('resolves widgetData, stateWrapper paths and a form field', () {
    final result = resolveValue(
      '{{fn:captureFormArgs(widgetData, stateWrapper.0.AttendanceRegisterModel, '
      'stateWrapper.0.attendanceLog, 1, formData.markAttendance.COMMENT)}}',
      formContext(comment: 'late start'),
    );

    expect(result, 5);
    expect(capturedArgs[0], same(widgetData));
    expect(capturedArgs[1], same(register));
    expect(capturedArgs[2], same(logs));
    expect(capturedArgs[3], 1);
    expect(capturedArgs[4], 'late start');
  });

  test('an empty form field resolves to null, not the template text', () {
    resolveValue(
      '{{fn:captureFormArgs(widgetData, stateWrapper.0.AttendanceRegisterModel, '
      'stateWrapper.0.attendanceLog, 0, formData.markAttendance.COMMENT)}}',
      formContext(),
    );

    expect(capturedArgs[3], 0);
    expect(capturedArgs[4], isNull);
  });

  test('without widgetData or stateWrapper the arguments resolve to null', () {
    // The FORM contextData before ScreenBuilder exposed registry state.
    resolveValue(
      '{{fn:captureFormArgs(widgetData, stateWrapper.0.AttendanceRegisterModel)}}',
      {
        'formData': const <String, dynamic>{},
        'navigation': const <String, dynamic>{},
      },
    );

    expect(capturedArgs, [null, null]);
  });
}
