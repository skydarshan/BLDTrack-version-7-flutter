import 'package:avidus_product/features/pms/utils/task_structure_payload.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('taskStructurePayload serializes links as objects', () {
    final payload = taskStructurePayload(
      links: [
        const TaskStructureLink(nodeId: '507f1f77bcf86cd799439011'),
        const TaskStructureLink(
          nodeId: '507f1f77bcf86cd799439012',
          floorLevel: 3,
        ),
      ],
      workTypeId: '507f1f77bcf86cd799439099',
      inherited: null,
    );
    expect(payload['structure_nodes'], [
      {'node': '507f1f77bcf86cd799439011'},
      {'node': '507f1f77bcf86cd799439012', 'floor_level': 3},
    ]);
  });

  test('normalizeTaskWriteBody upgrades string structure_nodes', () {
    final body = normalizeTaskWriteBody({
      'title': 'QA task',
      'structure_nodes': [
        '507f1f77bcf86cd799439011',
        '507f1f77bcf86cd799439012',
      ],
    });
    expect(body['structure_nodes'], [
      {'node': '507f1f77bcf86cd799439011'},
      {'node': '507f1f77bcf86cd799439012'},
    ]);
  });

  test('parseTaskStructureLinks accepts legacy string ids', () {
    final links = parseTaskStructureLinks([
      '507f1f77bcf86cd799439011',
      {'node': '507f1f77bcf86cd799439012', 'floor_level': 2},
    ]);
    expect(links.length, 2);
    expect(links[0].nodeId, '507f1f77bcf86cd799439011');
    expect(links[1].floorLevel, 2);
  });
}