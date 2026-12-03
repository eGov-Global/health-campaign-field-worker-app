import 'package:digit_crud_bloc/models/global_search_params.dart';

import 'conditional_evaluator.dart';
import 'utils.dart';

/// Returns the screen's `wrapperConfig.searchConfig.baseFilters` that apply
/// to a search about to run with [accumulatedFilters].
///
/// Base filters narrow every search a screen runs, for example hiding closed
/// households from users without the REGISTRAR role:
///
/// ```json
/// "searchConfig": {
///   "baseFilters": [
///     {
///       "key": "status",
///       "root": "task",
///       "value": {"values": ["CLOSED_HOUSEHOLD"]},
///       "operation": "notExists",
///       "applyIf": "{{fn:hasRole('REGISTRAR')}} == false"
///     }
///   ]
/// }
/// ```
///
/// They are not stored in SearchStateManager, so CLEAR_STATE cannot remove
/// them, and callers add them only to a search that is already running, so
/// they never start one on their own. `value` is used as written.
///
/// A base filter is left out when its `applyIf` is not true, or when
/// [accumulatedFilters] already has a filter with the same key, root and
/// operation: the query builder would merge the two into one condition, so
/// the screen's own filter is kept instead.
List<SearchFilter> baseSearchFilters(
  Map<String, dynamic>? config,
  List<dynamic> accumulatedFilters,
) {
  final baseFilters =
      config?['wrapperConfig']?['searchConfig']?['baseFilters'] as List?;
  if (baseFilters == null || baseFilters.isEmpty) return const [];

  String signature(Map filter) =>
      '${filter['key']}::${filter['root'] ?? ''}::${filter['operation'] ?? 'equals'}';

  final taken = accumulatedFilters.whereType<Map>().map(signature).toSet();

  final result = <SearchFilter>[];
  for (final filter in baseFilters.whereType<Map>()) {
    final applyIf = filter['applyIf'];
    if (applyIf != null &&
        ConditionalEvaluator.evaluate(
                applyIf, {'singleton': singletonToMap()}) !=
            true) {
      continue;
    }
    if (taken.contains(signature(filter))) continue;

    result.add(SearchFilter(
      root: filter['root']?.toString() ?? '',
      field: filter['key']?.toString() ?? '',
      operator: filter['operation']?.toString() ?? 'equals',
      value: filter['value'],
    ));
  }
  return result;
}
