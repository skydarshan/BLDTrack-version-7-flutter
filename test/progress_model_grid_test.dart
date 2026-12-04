import 'package:avidus_product/features/pms/utils/progress_model_grid.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final model = {
    'buildings': [
      {
        'node_id': 'tower-a',
        'name': 'Tower A',
        'floors': [
          {
            'node_id': 'f1',
            'level_number': 1,
            'name': 'Floor 1',
            'units': [
              {'node_id': 'u1', 'name': '101', 'code': '101', 'type': 'unit'},
            ],
          },
          {
            'node_id': 'f5',
            'level_number': 5,
            'name': 'Floor 5',
            'units': [
              {'node_id': 'u5', 'name': '501', 'code': '501', 'type': 'unit'},
            ],
            'common_areas': [
              {'node_id': 'lobby', 'name': 'Lobby', 'type': 'common_area'},
            ],
          },
          {
            'node_id': 'empty',
            'level_number': 2,
            'name': 'Floor 2',
            'units': [],
            'common_areas': [],
          },
        ],
        'cores': [
          {'node_id': 'lift', 'name': 'Lift 1', 'type': 'core', 'from_level': 0},
          {'node_id': 'lift-high', 'name': 'Lift 2', 'type': 'core', 'from_level': 6},
        ],
      },
    ],
    'external_areas': [
      {'node_id': 'club', 'name': 'Clubhouse', 'type': 'external_area'},
    ],
  };

  test('gridSections puts top floor first and keeps empty floors', () {
    final sections = gridSections(model);
    expect(sections.buildings[0].floors.map((f) => f.level).toList(), [5, 2, 1]);
    expect(sections.buildings[0].floors[0].cells.map((c) => c.id), ['u5', 'lobby']);
    expect(sections.buildings[0].floors[1].cells.map((c) => c.id), ['empty']);
    expect(sections.external.map((e) => e.id), ['club']);
  });

  test('gridSections respects building filter and max level', () {
    final sections = gridSections(model, buildingId: 'tower-a', maxLevel: 2);
    expect(sections.buildings[0].floors.map((f) => f.level).toList(), [2, 1]);
    expect(sections.buildings[0].cores.map((c) => c.id), ['lift']);
    expect(sections.external, isEmpty);
  });

  test('textOnColor picks readable foreground', () {
    expect(textOnColor('#E5E7EB'), '#1e293b');
    expect(textOnColor('#7c3aed'), '#ffffff');
  });
}