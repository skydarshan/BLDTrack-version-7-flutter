import 'package:avidus_product/features/pms/utils/progress_model_plan.dart';
import 'package:avidus_product/features/pms/utils/progress_model_view.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final model = {
    'buildings': [
      {
        'node_id': 'b1',
        'name': 'Tower A',
        'footprint': {'width': 20, 'depth': 12},
        'floors': [
          {
            'node_id': 'f1',
            'level_number': 1,
            'name': 'Floor 1',
            'box': {'x': 0, 'z': 0, 'width': 20, 'height': 3, 'depth': 12},
            'units': [
              {
                'node_id': 'u1',
                'name': '101',
                'code': '101',
                'type': 'unit',
                'box': {'x': 0, 'z': 0, 'width': 10, 'height': 3, 'depth': 12},
              },
            ],
          },
        ],
        'cores': [
          {
            'node_id': 'c1',
            'name': 'Lift',
            'type': 'core',
            'from_level': 0,
            'to_level': 2,
            'box': {'x': 15, 'z': 8, 'width': 3, 'height': 9, 'depth': 3},
          },
        ],
      },
    ],
  };

  test('plan sections match web drawing layout', () {
    expect(modelHasLayout(model), isTrue);
    final plan = planLayoutFromModel(model);
    expect(plan.buildings.single.floors.single.parts.map((p) => p.id), ['u1']);
    expect(plan.buildings.single.floors.single.cores.map((c) => c.id), ['c1']);
    expect(plan.buildings.single.floors.single.spanW, greaterThan(15));
  });

  test('empty floor uses the floor slab', () {
    final empty = {
      'buildings': [
        {
          'node_id': 'b1',
          'floors': [
            {
              'node_id': 'f2',
              'level_number': 2,
              'box': {'x': 0, 'z': 0, 'width': 8, 'height': 3, 'depth': 6},
              'units': <Map<String, dynamic>>[],
            },
          ],
          'cores': <Map<String, dynamic>>[],
        },
      ],
    };
    final plan = planLayoutFromModel(empty);
    expect(plan.buildings.single.floors.single.parts.single.id, 'f2');
  });
}