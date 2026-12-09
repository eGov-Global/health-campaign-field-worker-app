import 'package:digit_flow_builder/blocs/app_localization.dart';
import 'package:digit_flow_builder/flow_builder.dart';
import 'package:digit_flow_builder/utils/conditional_evaluator.dart';
import 'package:digit_flow_builder/utils/function_registry.dart';
import 'package:digit_flow_builder/utils/interpolation.dart';
import 'package:digit_ui_components/theme/spacers.dart';
import 'package:flutter/material.dart';
import 'package:reactive_forms/reactive_forms.dart';

/// widgetData key that `onSecondaryAction` on the markAttendance FORM checks
/// before saving a draft. True once at least one attendee is marked.
const String attendanceAnyMarkedKey = 'attendanceAnyMarked';

/// Custom field for the markAttendance FORM screen.
///
/// The forms engine has no list, select-button, signature, face-auth or
/// attendance QR widgets, so the field's config carries a `templateBody`:
/// the same flow-builder widget JSON a TEMPLATE screen puts in `body`. This
/// renders it against the page's registry state, so `widgetData`, the date
/// and session pickers and the attendance `fn:` helpers work as they do on a
/// TEMPLATE screen.
///
/// With [gatesSubmit], it also keeps the FORM's two actions in step with the
/// marks, since the engine can't disable its buttons from config:
/// - the field's form control holds `true` once every attendee is marked
///   and null otherwise, so the field's `required` validation blocks Submit;
/// - `widgetData[attendanceAnyMarkedKey]`, which `onSecondaryAction` checks
///   before saving a draft.
class MarkAttendanceFormSection extends StatefulWidget {
  /// FORM schema (page) name, e.g. `markAttendance`.
  final String schemaKey;

  /// fieldName of the custom property whose `templateBody` is rendered.
  final String fieldName;

  /// Whether this field drives the Submit / save-later gates. Set it on one
  /// field per page (the attendee list).
  final bool gatesSubmit;

  const MarkAttendanceFormSection({
    super.key,
    required this.schemaKey,
    required this.fieldName,
    this.gatesSubmit = false,
  });

  @override
  State<MarkAttendanceFormSection> createState() =>
      _MarkAttendanceFormSectionState();
}

class _MarkAttendanceFormSectionState extends State<MarkAttendanceFormSection> {
  String? _compositeKey;
  ValueNotifier<FlowCrudState?>? _notifier;
  bool _syncScheduled = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_compositeKey != null) return;

    _compositeKey = getCompositeKey(context, screenKey: widget.schemaKey) ??
        widget.schemaKey;
    if (!widget.gatesSubmit) return;

    _notifier = FlowCrudStateRegistry().listen(_compositeKey!);
    _notifier!.addListener(_scheduleSync);
    _scheduleSync();
  }

  @override
  void dispose() {
    _notifier?.removeListener(_scheduleSync);
    super.dispose();
  }

  /// Registry updates can land mid-build, and both the form control and the
  /// registry notify listeners when written, so sync after the frame.
  void _scheduleSync() {
    if (_syncScheduled) return;
    _syncScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _syncScheduled = false;
      if (mounted) _syncGates();
    });
  }

  void _syncGates() {
    final key = _compositeKey;
    if (key == null) return;

    final state = FlowCrudStateRegistry().get(key);
    final widgetData = state?.widgetData ?? const <String, dynamic>{};
    final wrapper = state?.stateWrapper;
    final first =
        (wrapper != null && wrapper.isNotEmpty) ? wrapper.first : null;
    final register = first is Map ? first['AttendanceRegisterModel'] : null;
    final noState = CrudStateData({}, []);

    final allMarked = register != null &&
        FunctionRegistry.call(
              'allAttendanceSelected',
              [widgetData, register],
              noState,
            ) ==
            true;
    // anyAttendanceSelected returns true when nothing is marked: the
    // TEMPLATE screen used it as the save-later button's `disabled` flag.
    final anyMarked =
        FunctionRegistry.call('anyAttendanceSelected', [widgetData], noState) !=
            true;

    final form = ReactiveForm.of(context, listen: false);
    if (form is FormGroup && form.contains(widget.fieldName)) {
      final control = form.control(widget.fieldName);
      final value = allMarked ? true : null;
      if (control.value != value) control.value = value;
    }

    if (state != null && widgetData[attendanceAnyMarkedKey] != anyMarked) {
      FlowCrudStateRegistry().update(
        key,
        state.copyWith(
          widgetData: {...widgetData, attendanceAnyMarkedKey: anyMarked},
        ),
      );
    }
  }

  /// The custom property's `templateBody`, read from the raw flow config
  /// (the forms engine drops keys it doesn't know).
  List<dynamic> _templateBody() {
    final pages = FlowRegistry.getByName(widget.schemaKey)?['pages'];
    if (pages is! List) return const [];

    for (final page in pages) {
      final properties = page is Map ? page['properties'] : null;
      if (properties is! List) continue;
      for (final property in properties) {
        if (property is Map && property['fieldName'] == widget.fieldName) {
          final body = property['templateBody'];
          return body is List ? body : const [];
        }
      }
    }
    return const [];
  }

  /// Mirrors the TEMPLATE renderer's check so hidden widgets don't leave a
  /// gap between their neighbours.
  bool _isVisible(Map<String, dynamic> json, CrudStateData stateData) {
    final evalContext = {
      'item': null,
      'contextData': stateData.rawState,
      ...stateData.modelMap,
    };

    if (json['hidden'] != null &&
        ConditionalEvaluator.evaluate(
              json['hidden'],
              evalContext,
              screenKey: widget.schemaKey,
              stateData: stateData,
            ) ==
            true) {
      return false;
    }

    if (json['visible'] != null &&
        ConditionalEvaluator.evaluate(
              json['visible'],
              evalContext,
              screenKey: widget.schemaKey,
              stateData: stateData,
            ) ==
            false) {
      return false;
    }

    return true;
  }

  @override
  Widget build(BuildContext context) {
    final body = _templateBody();
    if (body.isEmpty) return const SizedBox.shrink();

    final key = _compositeKey ?? widget.schemaKey;

    // A TEMPLATE page provides LocalizationContext; the forms engine
    // doesn't. Flow widgets translate through it, and the select-button,
    // signature and filter popups force-unwrap it when they open.
    return LocalizationContext(
      localization: FlowBuilderLocalization.of(context),
      child: ValueListenableBuilder<FlowCrudState?>(
        valueListenable: FlowCrudStateRegistry().listen(key),
        builder: (context, _, __) {
          final stateData = extractCrudStateData(key);
          final children = <Widget>[];

          for (final entry in body) {
            if (entry is! Map) continue;
            final processed = preprocessConfigWithState(
              Map<String, dynamic>.from(entry),
              stateData,
            );
            if (!_isVisible(processed, stateData)) continue;

            if (children.isNotEmpty) {
              children.add(const SizedBox(height: spacer4));
            }
            children.add(
              LayoutMapper.map(
                processed,
                stateData,
                context,
                (action) {
                  ActionHandler.execute(action, context, {
                    'wrappers': const [],
                    '_compositeKey': key,
                  });
                },
                screenKey: widget.schemaKey,
                compositeKey: key,
              ),
            );
          }

          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          );
        },
      ),
    );
  }
}
