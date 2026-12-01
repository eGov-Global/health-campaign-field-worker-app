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

  const context = {
    'tenantId': 't',
    'projectId': 'p1',
    'selectedBoundaryCode': 'B1',
    'householdType': 'FAMILY',
    'beneficiaryType': 'HOUSEHOLD',
    'userUUID': 'u1',
    'loggedInUserUuid': 'u1',
  };

  /// The given models of a transformer; the others need unrelated form fields.
  Map<String, dynamic> modelsOf(String configName, List<String> names) {
    final models = (jsonConfig[configName] as Map)['models'] as Map;
    return {for (final name in names) name: models[name]};
  }

  List<EntityModel> create(String configName, Map<String, dynamic> form) =>
      FormEntityMapper(config: jsonConfig).mapFormToEntities(
        formValues: {
          ...form,
          // Required by registration
          'householdDetails': {
            'dateOfRegistration': DateTime(2026, 12),
            ...?form['householdDetails'] as Map<String, dynamic>?,
          },
        },
        modelsConfig:
            modelsOf(configName, ['HouseholdModel', 'ProjectBeneficiaryModel']),
        context: context,
        fallbackFormDataString: 'HouseholdModel',
      );

  HouseholdModel edit(HouseholdModel household, Map<String, dynamic> form) {
    return FormEntityMapper(config: jsonConfig)
        .updateEntitiesFromForm(
          existingModels: [household],
          formValues: form,
          modelsConfig: modelsOf('beneficiaryRegistration', ['HouseholdModel']),
          context: context,
          fallbackFormDataString: 'HouseholdModel',
        )
        .whereType<HouseholdModel>()
        .single;
  }

  List<dynamic> tags(HouseholdModel household) => [
        for (final f
            in household.additionalFields?.fields ?? <AdditionalField>[])
          if (f.key == 'tag') f.value,
      ];

  HouseholdModel householdOf(List<EntityModel> entities) =>
      entities.whereType<HouseholdModel>().single;

  for (final flow in {
    'beneficiaryRegistration': 'beneficiaryDetails',
    'closeHouseholdRegistration': 'closeHouseholdDetails',
  }.entries) {
    test('${flow.key} stores the project beneficiary tag on the household', () {
      final entities = create(flow.key, {
        flow.value: {'scanner': 'TAG-1'},
      });

      expect(tags(householdOf(entities)), ['TAG-1']);
      expect(entities.whereType<ProjectBeneficiaryModel>().single.tag, 'TAG-1');
    });

    test('${flow.key} stores no tag when nothing was scanned', () {
      expect(
        tags(householdOf(create(flow.key, {
          flow.value: {'scanner': null},
        }))),
        isEmpty,
      );
    });
  }

  test('editing a household keeps its tag unless a new one is scanned', () {
    final household = householdOf(create('beneficiaryRegistration', {
      'householdDetails': {'memberCount': 2},
      'beneficiaryDetails': {'scanner': 'TAG-1'},
    }));

    expect(
      tags(edit(household, {
        'householdDetails': {'memberCount': 3},
      })),
      ['TAG-1'],
    );
    expect(
      tags(edit(household, {
        'householdDetails': {'memberCount': 3},
        'beneficiaryDetails': {'scanner': null},
      })),
      ['TAG-1'],
    );
    expect(
      tags(edit(household, {
        'beneficiaryDetails': {'scanner': 'TAG-2'},
      })),
      ['TAG-2'],
    );
  });
}
