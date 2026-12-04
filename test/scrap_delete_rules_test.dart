import 'package:flutter_test/flutter_test.dart';

import 'package:avidus_product/features/inventory/screens/inventory_screens.dart';

void main() {
  group('canDeleteScrapRecord', () {
    test('allows Pending and Approved', () {
      expect(canDeleteScrapRecord({'status': 'Pending'}), isTrue);
      expect(canDeleteScrapRecord({'status': 'Approved'}), isTrue);
      expect(canDeleteScrapRecord({'status': 'Rejected'}), isTrue);
    });

    test('blocks Closed (any case)', () {
      expect(canDeleteScrapRecord({'status': 'Closed'}), isFalse);
      expect(canDeleteScrapRecord({'status': 'closed'}), isFalse);
    });

    test('blocks missing status', () {
      expect(canDeleteScrapRecord({}), isFalse);
      expect(canDeleteScrapRecord(null), isFalse);
    });
  });
}