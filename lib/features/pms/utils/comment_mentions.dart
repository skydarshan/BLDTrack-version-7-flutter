import 'package:flutter/foundation.dart';

import '../../../core/network/api_helpers.dart' show idOf, labelOf;

/// @mention helpers — aligned with web `commentMentions.js`.
class MentionUser {
  const MentionUser({required this.id, required this.name, this.email = ''});

  final String id;
  final String name;
  final String email;

  static MentionUser? fromMap(dynamic raw) {
    if (raw == null) return null;
    if (raw is Map) {
      final id = idOf(raw) ?? '';
      if (id.isEmpty) return null;
      final name = (raw['name'] ?? raw['user_name'] ?? raw['fullName'] ?? '')
          .toString()
          .trim();
      final email = raw['email']?.toString().trim() ?? '';
      final label = name.isNotEmpty ? name : (email.isNotEmpty ? email : 'User');
      return MentionUser(id: id, name: label, email: email);
    }
    final id = raw.toString().trim();
    if (id.isEmpty) return null;
    return MentionUser(id: id, name: 'User');
  }
}

final _mentionTokenRe = RegExp(r'@\[([^\]]+)\]\(([^)\s]+)\)');

String decodeMentionPlainText(String body) {
  return body.replaceAllMapped(_mentionTokenRe, (m) => '@${m.group(1)}');
}

String encodeMentionBody(String body, List<MentionUser> users) {
  final text = body;
  if (text.isEmpty || users.isEmpty) return text;
  final byName = users.toList()
    ..sort((a, b) => b.name.length.compareTo(a.name.length));

  final out = StringBuffer();
  var i = 0;
  while (i < text.length) {
    if (text[i] == '@') {
      MentionUser? matched;
      for (final u in byName) {
        final token = '@${u.name}';
        if (text.startsWith(token, i)) {
          final nextIndex = i + token.length;
          if (nextIndex >= text.length) {
            matched = u;
            break;
          }
          final next = text[nextIndex];
          if (RegExp(r'[\s.,!?;:)\]}]').hasMatch(next)) {
            matched = u;
            break;
          }
        }
      }
      if (matched != null) {
        out.write('@[${matched.name}](${matched.id})');
        i += matched.name.length + 1;
        continue;
      }
    }
    out.write(text[i]);
    i += 1;
  }
  return out.toString();
}

List<String> extractMentionIds(
  String body, {
  List<String> explicitIds = const [],
  List<MentionUser> users = const [],
}) {
  final fromTokens = <String>[];
  for (final m in _mentionTokenRe.allMatches(body)) {
    final id = m.group(2);
    if (id != null && id.isNotEmpty) fromTokens.add(id);
  }

  final plain = decodeMentionPlainText(body);
  final fromNames = <String>[];
  if (users.isNotEmpty) {
    final byName = {
      for (final u in users) u.name.toLowerCase(): u.id,
    };
    final re = RegExp(r'@([^\s@]+(?:\s+[^\s@]+)*)');
    for (final m in re.allMatches(plain)) {
      final id = byName[m.group(1)?.toLowerCase() ?? ''];
      if (id != null) fromNames.add(id);
    }
  }

  return {
    ...fromTokens,
    ...fromNames,
    ...explicitIds.map((e) => e.trim()).where((e) => e.isNotEmpty),
  }.toList();
}

@immutable
class CommentSegment {
  const CommentSegment.text(this.value) : isMention = false, id = null;
  const CommentSegment.mention(this.value, {required this.id}) : isMention = true;

  final bool isMention;
  final String value;
  final String? id;
}

List<CommentSegment> splitMentionSegments(String body, List<MentionUser> users) {
  final raw = body;
  if (raw.isEmpty) return const [];

  final segments = <CommentSegment>[];
  var last = 0;
  var foundToken = false;
  for (final m in _mentionTokenRe.allMatches(raw)) {
    foundToken = true;
    if (m.start > last) {
      segments.add(CommentSegment.text(raw.substring(last, m.start)));
    }
    segments.add(CommentSegment.mention(m.group(1) ?? 'User', id: m.group(2)));
    last = m.end;
  }
  if (foundToken) {
    if (last < raw.length) segments.add(CommentSegment.text(raw.substring(last)));
    return segments;
  }

  final decoded = decodeMentionPlainText(raw);
  final sorted = users.toList()..sort((a, b) => b.name.length.compareTo(a.name.length));
  if (sorted.isEmpty) return [CommentSegment.text(decoded)];

  var i = 0;
  final buf = StringBuffer();
  while (i < decoded.length) {
    if (decoded[i] == '@') {
      MentionUser? hit;
      for (final u in sorted) {
        final token = '@${u.name}';
        if (decoded.startsWith(token, i)) {
          final nextIndex = i + token.length;
          if (nextIndex >= decoded.length ||
              RegExp(r'[\s.,!?;:)\]}]').hasMatch(decoded[nextIndex])) {
            hit = u;
            break;
          }
        }
      }
      if (hit != null) {
        if (buf.isNotEmpty) {
          segments.add(CommentSegment.text(buf.toString()));
          buf.clear();
        }
        segments.add(CommentSegment.mention(hit.name, id: hit.id));
        i += hit.name.length + 1;
        continue;
      }
    }
    buf.write(decoded[i]);
    i += 1;
  }
  if (buf.isNotEmpty) segments.add(CommentSegment.text(buf.toString()));
  return segments.isEmpty ? [CommentSegment.text(decoded)] : segments;
}

List<CommentSegment> parseCommentBodyForDisplay(
  String body,
  List<MentionUser> users,
) {
  final raw = body.trim();
  if (raw.isEmpty) return const [];
  if (raw.contains('data-mention-id')) {
    return _splitHtmlMentionSegments(raw);
  }
  return splitMentionSegments(raw, users);
}

final _htmlMentionRe = RegExp(
  '<span[^>]*data-mention-id=["\']([^"\']+)["\'][^>]*>([^<]*)</span>',
  caseSensitive: false,
);

List<CommentSegment> _splitHtmlMentionSegments(String html) {
  final segments = <CommentSegment>[];
  var last = 0;
  for (final m in _htmlMentionRe.allMatches(html)) {
    if (m.start > last) {
      segments.add(CommentSegment.text(_stripTags(html.substring(last, m.start))));
    }
    var label = (m.group(2) ?? '').trim();
    if (label.startsWith('@')) label = label.substring(1);
    segments.add(CommentSegment.mention(
      label.isEmpty ? 'User' : label,
      id: m.group(1),
    ));
    last = m.end;
  }
  if (last < html.length) {
    segments.add(CommentSegment.text(_stripTags(html.substring(last))));
  }
  return segments.where((s) => s.value.trim().isNotEmpty).toList();
}

String _stripTags(String input) {
  return input.replaceAll(RegExp(r'<[^>]+>'), '').replaceAll('&nbsp;', ' ');
}

class MentionQuery {
  const MentionQuery({required this.start, required this.end, required this.query});
  final int start;
  final int end;
  final String query;
}

MentionQuery? getActiveMentionQuery(String value, int caret) {
  final text = value;
  final pos = caret.clamp(0, text.length);
  final before = text.substring(0, pos);
  final match = RegExp(r'(^|[\s([{])@([^@\n]*)$').firstMatch(before);
  if (match == null) return null;
  final query = match.group(2) ?? '';
  return MentionQuery(
    start: before.length - query.length - 1,
    end: pos,
    query: query,
  );
}

List<MentionUser> filterMentionUsers(List<MentionUser> users, String query, {int limit = 8}) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return users.take(limit).toList();

  final scored = <({MentionUser u, int score})>[];
  for (final u in users) {
    final name = u.name.toLowerCase();
    final email = u.email.toLowerCase();
    var score = 0;
    if (name == q || email == q) {
      score = 100;
    } else if (name.startsWith(q) || email.startsWith(q)) {
      score = 80;
    } else if (name.contains(q) || email.contains(q)) {
      score = 40;
    } else if (q.startsWith('$name ') ||
        (name.isNotEmpty && q.startsWith(name) && q.length > name.length && q[name.length] == ' ')) {
      score = 70;
    }
    if (score > 0) scored.add((u: u, score: score));
  }
  scored.sort((a, b) {
    final c = b.score.compareTo(a.score);
    if (c != 0) return c;
    return a.u.name.compareTo(b.u.name);
  });
  return scored.take(limit).map((e) => e.u).toList();
}

({String value, int caret}) insertMention(String value, int caret, MentionUser user) {
  final active = getActiveMentionQuery(value, caret);
  final token = '@${user.name} ';
  if (active == null) {
    final pos = caret.clamp(0, value.length);
    final next = '${value.substring(0, pos)}$token${value.substring(pos)}';
    return (value: next, caret: pos + token.length);
  }
  final next =
      '${value.substring(0, active.start)}$token${value.substring(active.end)}';
  return (value: next, caret: active.start + token.length);
}

List<Map<String, dynamic>> collectMentionCandidateMaps(
  dynamic first, [
  dynamic second,
  dynamic third,
  dynamic fourth,
  dynamic fifth,
  dynamic sixth,
  dynamic seventh,
  dynamic eighth,
  dynamic ninth,
  dynamic tenth,
]) {
  final map = <String, Map<String, dynamic>>{};
  void add(dynamic item) {
    if (item == null) return;
    if (item is Iterable && item is! Map && item is! String) {
      for (final x in item) {
        add(x);
      }
      return;
    }
    if (item is Map) {
      final id = idOf(item) ?? '';
      if (id.isNotEmpty) map[id] = Map<String, dynamic>.from(item);
      return;
    }
    final id = item.toString().trim();
    if (id.isNotEmpty) map.putIfAbsent(id, () => {'_id': id});
  }

  for (final g in [
    first,
    second,
    third,
    fourth,
    fifth,
    sixth,
    seventh,
    eighth,
    ninth,
    tenth,
  ]) {
    add(g);
  }
  final list = map.values.toList();
  list.sort((x, y) => labelOf(x).compareTo(labelOf(y)));
  return list;
}

Map<String, dynamic> prepareCommentPayload(String raw, List<MentionUser> users) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return {'body': '', 'mentions': <String>[]};
  final encoded = encodeMentionBody(trimmed, users);
  final mentions = extractMentionIds(encoded, users: users).take(20).toList();
  return {'body': encoded, 'mentions': mentions};
}

List<MentionUser> mapsToMentionUsers(Iterable<Map<String, dynamic>> rows) {
  return rows.map(MentionUser.fromMap).whereType<MentionUser>().toList();
}

List<MentionUser> mergeMentionUsers(
  List<MentionUser> base,
  Iterable<dynamic> extras,
) {
  final map = {for (final u in base) u.id: u};
  for (final raw in extras) {
    final u = MentionUser.fromMap(raw);
    if (u != null) map[u.id] = u;
  }
  return map.values.toList();
}

List<MentionUser> mentionUsersForComment(
  List<MentionUser> candidates,
  Map<String, dynamic> row,
) {
  final fromRow = row['mentions'] is List ? row['mentions'] as List : const [];
  return mergeMentionUsers(candidates, [
    row['created_by'],
    ...fromRow,
  ]);
}