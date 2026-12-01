import 'package:digit_data_converter/src/transformer_service.dart';
import 'package:digit_data_converter/utils/utils.dart';
import 'package:digit_data_model/data_model.dart';
import 'package:digit_data_model/data_model.init.dart';
import 'package:digit_flow_builder/data/digit_data_converter.dart';
import 'package:digit_flow_builder/data/transformer_config.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUpAll(() {
    initializeMappers();
    DataConverterSingleton()
        .setData(dynamicEntityModelListener: EntityModelJsonMapper());
  });

  List<EntityModel> submit(Map<String, dynamic> details) {
    final config = Map<String, dynamic>.from(
        jsonConfig['closeHouseholdRegistration'] as Map);
    return FormEntityMapper(config: jsonConfig).mapFormToEntities(
      formValues: {'closeHouseholdDetails': details},
      modelsConfig: Map<String, dynamic>.from(config['models'] as Map),
      context: {
        'tenantId': 't',
        'projectId': 'p1',
        'selectedBoundaryCode': 'B1',
        'householdType': 'FAMILY',
        'beneficiaryType': 'HOUSEHOLD',
        'userUUID': 'u1',
        'loggedInUserUuid': 'u1',
      },
      fallbackFormDataString: config['fallbackModel'] as String,
    );
  }

  Iterable<AdditionalField> headFields(List<EntityModel> entities) => entities
      .whereType<HouseholdModel>()
      .single
      .additionalFields!
      .fields
      .where((f) => ['headName', 'headLastName', 'familyname'].contains(f.key));

  test('stores the head first and last name on the household', () {
    final entities = submit({'headName': 'Awa', 'familyname': 'Ndong'});

    expect({for (final f in headFields(entities)) f.key: f.value},
        {'headName': 'Awa', 'headLastName': 'Ndong'});
    expect(headFields(entities), hasLength(2));

    final name = entities.whereType<IndividualModel>().single.name;
    expect(name?.givenName, 'Awa');
    expect(name?.familyName, 'Ndong');
  });

  test('leaves out names that were not entered', () {
    expect(headFields(submit({'headName': '', 'familyname': null})), isEmpty);
    expect(
        headFields(submit({'headName': 'Awa', 'familyname': ''}))
            .map((f) => f.key),
        ['headName']);
  });
}
