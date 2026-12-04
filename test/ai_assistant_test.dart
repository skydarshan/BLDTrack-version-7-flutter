import 'package:avidus_product/features/ai/models/ai_chat_message.dart';
import 'package:avidus_product/features/ai/models/ai_model_choice.dart';
import 'package:avidus_product/features/ai/tools/ai_compact.dart';
import 'package:avidus_product/features/ai/tools/ai_direct_reply.dart';
import 'package:avidus_product/features/ai/tools/ai_intent.dart';
import 'package:avidus_product/features/ai/widgets/ai_markdown.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AiCompact.record', () {
    test('drops ids, heavy lists and noise; keeps readable fields', () {
      final out = AiCompact.record({
        '_id': '65f0c0ffee0000000000abcd',
        'name': 'Tower A',
        'status': 'in_progress',
        'progress': 42,
        'site_id': {'_id': '65f0c0ffee0000000000abce', 'site_name': 'Pune'},
        'project_id': '65f0c0ffee0000000000abcf',
        'due_date': '2026-11-20T00:00:00.000Z',
        'media': [1, 2, 3],
        'tasks': [
          {'name': 'a'},
          {'name': 'b'},
        ],
        '__v': 3,
      });

      expect(out, {
        'name': 'Tower A',
        'status': 'in_progress',
        'progress': 42,
        'site': 'Pune',
        'due_date': '2026-11-20',
        'tasks_count': 2,
      });
    });

    test('cuts long text', () {
      final out = AiCompact.record({'remarks': 'x' * 200});
      expect((out['remarks'] as String).length, lessThanOrEqualTo(81));
    });

    test('records() limits rows', () {
      final rows = List.generate(20, (i) => {'name': 'P$i'});
      expect(AiCompact.records(rows, limit: 5), hasLength(5));
    });
  });

  group('AiCompact.counts', () {
    test('reads nested counts map and nested groups', () {
      expect(
        AiCompact.counts({
          'counts': {'pending': 3, 'approved': 5, 'label': 'x'},
        }),
        {'pending': 3, 'approved': 5},
      );
      expect(
        AiCompact.counts({
          'rate_comparative': {'pending': 2},
          'rate_approval': {'pending': 1},
        }),
        {
          'rate_comparative': {'pending': 2},
          'rate_approval': {'pending': 1},
        },
      );
    });
  });

  group('AiModels.bestFor', () {
    test('picks Gemma 4 on 6 GB+ phones', () {
      expect(AiModels.bestFor(5800), AiModels.gemma4E2b);
    });

    test('picks Qwen3 on 3–4 GB phones', () {
      expect(AiModels.bestFor(3800), AiModels.qwen3Small);
    });

    test('returns null when the phone is too small', () {
      expect(AiModels.bestFor(1900), isNull);
    });

    test('falls back to the small model when RAM is unknown', () {
      expect(AiModels.bestFor(null), AiModels.qwen3Small);
    });
  });

  group('AiCompact.detail', () {
    test('keeps names of linked records in lists', () {
      final out = AiCompact.detail({
        'name': 'Ravi',
        'role': {'_id': '65f0c0ffee0000000000abcd', 'name': 'Site Engineer'},
        'sites': [
          {'_id': '65f0c0ffee0000000000abce', 'site_name': 'Pune'},
          {'_id': '65f0c0ffee0000000000abcf', 'site_name': 'Hosur'},
        ],
        'password': 'secret',
      });
      expect(out, {
        'name': 'Ravi',
        'role': 'Site Engineer',
        'sites': ['Pune', 'Hosur'],
      });
    });

    test('label ignores bare ids', () {
      expect(AiCompact.label('65f0c0ffee0000000000abcd'), isNull);
      expect(AiCompact.label([{'name': 'A'}, {'name': 'B'}]), 'A, B');
    });
  });

  group('repairMarkdownTables', () {
    test('fixes a separator row with the wrong column count', () {
      const broken = 'Completed projects:\n'
          '| Project Name | Status | Project Lead |\n'
          '| :--- | --- | --- | --- |\n'
          '| avi | completed | AvidusStore |';
      expect(
        repairMarkdownTables(broken),
        'Completed projects:\n\n'
        '| Project Name | Status | Project Lead |\n'
        '| --- | --- | --- |\n'
        '| avi | completed | AvidusStore |',
      );
    });

    test('pads short rows and leaves plain text alone', () {
      expect(
        repairMarkdownTables('| A | B |\n|---|---|\n| 1 |'),
        '| A | B |\n| --- | --- |\n| 1 |  |',
      );
      expect(repairMarkdownTables('no tables here'), 'no tables here');
    });
  });

  group('AiIntent.detect', () {
    test('user counts, with and without a breakdown', () {
      final plain = AiIntent.detect('Give me users count on the whole app for this logged in user')!;
      expect(plain.area, 'users');
      expect(plain.groupBy, isNull);

      final byRole = AiIntent.detect('How many users are there, by role?')!;
      expect(byRole.area, 'users');
      expect(byRole.groupBy, 'role');
    });

    test('per-project counts group the right area', () {
      final intent = AiIntent.detect('How many tasks does each project have?')!;
      expect(intent.area, 'tasks');
      expect(intent.groupBy, 'project');
      expect(AiIntent.detect('Show the latest purchase orders')!.area, 'purchase_orders');
      expect(AiIntent.detect('site wise requisitions count')!.groupBy, 'site');
    });

    test('people in a project become a team lookup', () {
      final intent = AiIntent.detect('What about the users in these projects?')!;
      expect(intent.team, isTrue);
    });

    test('general questions are left to the model', () {
      expect(AiIntent.detect('Explain what a rate comparative is'), isNull);
      expect(AiIntent.detect('Draft a polite follow-up to a vendor'), isNull);
    });

    test('approval and pending-for-me chips prefetch live data', () {
      expect(AiIntent.detect('What is pending for me today?')!.area, AiIntent.personalPending);
      expect(AiIntent.detect('What is waiting for my approval?')!.area, AiIntent.personalPending);
      expect(AiIntent.detect('Give me my overview')!.area, AiIntent.personalPending);
    });
  });

  test('AiDirectReply formats approval answers without the on-device model', () {
    final text = AiDirectReply.fromPrefetch(
      const AiIntent(area: AiIntent.personalPending),
      [
        (
          'get_my_overview()',
          {'name': 'Ravi', 'today': '2026-12-02', 'unread_notifications': 2},
        ),
        (
          'list_pending_approvals(area: all)',
          {
            'task_completions': {
              'count': 1,
              'items': [
                {'task_name': 'Slab work', 'status': 'pending_approval', 'project_name': 'Tower A'},
              ],
            },
          },
        ),
      ],
    );
    expect(text, isNotNull);
    expect(text!, contains('Ravi'));
    expect(text, contains('Slab work'));
    expect(text, isNot(contains('Nothing is waiting for your approval')));
  });

  test('AiChatMessage survives a JSON round trip', () {
    final message = AiChatMessage(
      id: 'a1',
      role: AiChatRole.assistant,
      text: '**3** tasks are overdue',
      createdAt: DateTime.utc(2026, 11, 4, 9),
      isError: true,
    );
    final back = AiChatMessage.fromJson(message.toJson())!;
    expect(back.id, 'a1');
    expect(back.role, AiChatRole.assistant);
    expect(back.text, message.text);
    expect(back.createdAt, message.createdAt);
    expect(back.isError, isTrue);
    expect(AiChatMessage.fromJson({'role': 'user'}), isNull);
  });
}
