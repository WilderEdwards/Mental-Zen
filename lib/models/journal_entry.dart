import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:mental_zen/models/firestore_time.dart';

/// Mirrors `users/{uid}/journal/{entryId}` in Firestore.
///
/// Supports optimistic concurrency via [revision] (detects if another device
/// updated the entry while editing) and soft-delete via [deletedAt] for Undo.
class JournalEntry {
  const JournalEntry({
    required this.id,
    required this.title,
    required this.body,
    required this.tags,
    required this.revision,
    required this.updatedAt,
    this.deletedAt,
  });

  static const int maxTags = 5;
  static const int maxBodyLength = 5000;

  final String id;
  final String title;
  final String body;
  final List<String> tags;
  final int revision;
  final DateTime updatedAt;
  final DateTime? deletedAt;

  bool get isDeleted => deletedAt != null;

  JournalEntry copyWith({
    String? id,
    String? title,
    String? body,
    List<String>? tags,
    int? revision,
    DateTime? updatedAt,
    DateTime? deletedAt,
    bool clearDeletedAt = false,
  }) {
    return JournalEntry(
      id: id ?? this.id,
      title: title ?? this.title,
      body: body ?? this.body,
      tags: tags ?? this.tags,
      revision: revision ?? this.revision,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: clearDeletedAt ? null : (deletedAt ?? this.deletedAt),
    );
  }

  Map<String, dynamic> toMap({bool serverTimestamp = false}) => {
        'title': title,
        'body': body,
        'tags': tags.take(maxTags).toList(),
        'revision': revision,
        'updatedAt': serverTimestamp ? FieldValue.serverTimestamp() : updatedAt,
        'deletedAt': serverTimestamp
            ? (deletedAt == null ? null : FieldValue.serverTimestamp())
            : deletedAt,
      };

  factory JournalEntry.fromMap(String id, Map<String, dynamic> map) {
    final rawTags = (map['tags'] as List<dynamic>?) ?? const [];
    return JournalEntry(
      id: id,
      title: (map['title'] as String?) ?? '',
      body: (map['body'] as String?) ?? '',
      tags: rawTags.map((e) => e.toString()).take(maxTags).toList(),
      revision: (map['revision'] as num?)?.toInt() ?? 1,
      updatedAt: parseFirestoreDate(map['updatedAt']) ?? DateTime.now(),
      deletedAt: parseFirestoreDate(map['deletedAt']),
    );
  }
}

/// Thrown when saving a journal entry whose server/store revision is newer
/// than the revision the user started editing.
class JournalRevisionConflictException implements Exception {
  JournalRevisionConflictException(this.latestEntry);
  final JournalEntry latestEntry;
}

/// Thrown when a journal entry cannot be saved (too long, offline, denied).
/// The editor keeps the local draft and shows [message].
class JournalValidationException implements Exception {
  const JournalValidationException(this.message);
  final String message;
}
