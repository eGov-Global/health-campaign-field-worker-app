import 'package:digit_data_model/data_model.dart';
import 'package:digit_flow_builder/blocs/wrapper/wrapper_builder.dart';
import 'package:digit_flow_builder/flow_builder.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:health_campaign_field_worker_app/sampleJsonConfigs/manage_stock.dart';

StockModel stock(
  String id, {
  String? campaign,
  String type = 'DISPATCHED',
  String? dispatchId,
}) =>
    StockModel(
      clientReferenceId: id,
      campaignNumber: campaign,
      transactionType: type,
      additionalFields: StockAdditionalFields(version: 1, fields: [
        AdditionalField('mrnNumber', 'MRN-$id'),
        if (type == 'DISPATCHED') const AdditionalField('status', 'IN_TRANSIT'),
        if (dispatchId != null)
          AdditionalField('dispatchClientReferenceId', dispatchId),
      ]),
    );

void main() {
  final wrapperConfig = Map<String, dynamic>.from(
      (sampleInventoryFlows['flows'] as List).firstWhere(
          (f) => f['name'] == 'incomingTransactions')['wrapperConfig'] as Map);

  /// Ids listed on the incoming screen, the way FlowCrudBloc builds them.
  List<String> listed(List<StockModel> rows) {
    final wrappers =
        WrapperBuilder(rows, wrapperConfig, screenKey: 'incomingTransactions')
            .build();
    return [
      for (final wrapper in wrappers)
        for (final group in (wrapper as Map)['StockModel'] as List)
          for (final item in (group as Map)['items'] as List)
            (item as StockModel).clientReferenceId,
    ];
  }

  setUp(() {
    FlowBuilderSingleton().setInitialData(
      loggedInUserUuid: 'u1',
      maxRadius: 1,
      projectId: 'p1',
      selectedBeneficiaryType: BeneficiaryType.individual,
      projectType: null,
      selectedProject: ProjectModel(id: 'p1', name: 'p', referenceID: 'CMP-A'),
      loggedInUser: null,
    );
  });

  test('lists only stock dispatched in the current campaign', () {
    expect(
      listed([stock('a', campaign: 'CMP-A'), stock('b', campaign: 'CMP-B')]),
      ['a'],
    );
  });

  test('a row without a campaign is hidden and does not blank the list', () {
    expect(listed([stock('old'), stock('a', campaign: 'CMP-A')]), ['a']);
  });

  test('stock received under another campaign does not come back', () {
    expect(
      listed([
        stock('a', campaign: 'CMP-A'),
        stock('r', campaign: 'CMP-B', type: 'RECEIVED', dispatchId: 'a'),
      ]),
      isEmpty,
    );
  });
}
