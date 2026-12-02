/// Mirrors `resources/{resourceId}` in Firestore (public read, restricted write).
class SupportResource {
  const SupportResource({
    required this.id,
    required this.title,
    required this.category,
    required this.durationLabel,
    required this.description,
    required this.sourceName,
    required this.sourceUrl,
    required this.reviewDate,
    this.isUrgent = false,
  });

  final String id;
  final String title;
  final String category; // e.g. 'Grounding', 'Campus', 'Urgent'
  final String durationLabel; // e.g. '2 min'
  final String description;
  final String sourceName;
  final String sourceUrl;
  final String reviewDate; // e.g. 'Nov 2026'
  final bool isUrgent;

  Map<String, dynamic> toMap() => {
        'title': title,
        'category': category,
        'durationLabel': durationLabel,
        'description': description,
        'sourceName': sourceName,
        'sourceUrl': sourceUrl,
        'reviewDate': reviewDate,
        'isUrgent': isUrgent,
      };

  factory SupportResource.fromMap(String id, Map<String, dynamic> map) {
    return SupportResource(
      id: id,
      title: (map['title'] as String?) ?? '',
      category: (map['category'] as String?) ?? 'Grounding',
      durationLabel: (map['durationLabel'] as String?) ?? '2 min',
      description: (map['description'] as String?) ?? '',
      sourceName: (map['sourceName'] as String?) ?? '',
      sourceUrl: (map['sourceUrl'] as String?) ?? '',
      reviewDate: (map['reviewDate'] as String?) ?? '',
      isUrgent: (map['isUrgent'] as bool?) ?? false,
    );
  }
}
