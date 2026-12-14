/// One metadata field in a category's template, e.g. "Brand" or "State".
///
/// Stored as JSON inside the category row rather than as its own table:
/// templates are small, always read together with their category, and this
/// keeps the sync surface to three tables.
class FieldDefinition {
  const FieldDefinition({
    required this.key,
    required this.label,
    required this.sortOrder,
  });

  /// Stable identifier used as the key in `Item.fieldValues`. Never changes
  /// after creation, even if [label] is renamed.
  final String key;

  /// Display label.
  final String label;

  final int sortOrder;

  factory FieldDefinition.fromJson(Map<String, dynamic> json) =>
      FieldDefinition(
        key: json['key'] as String,
        label: json['label'] as String,
        sortOrder: (json['sortOrder'] as num?)?.toInt() ?? 0,
      );

  Map<String, dynamic> toJson() =>
      {'key': key, 'label': label, 'sortOrder': sortOrder};

  @override
  bool operator ==(Object other) =>
      other is FieldDefinition &&
      other.key == key &&
      other.label == label &&
      other.sortOrder == sortOrder;

  @override
  int get hashCode => Object.hash(key, label, sortOrder);
}
