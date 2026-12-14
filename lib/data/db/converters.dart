import 'dart:convert';

import 'package:drift/drift.dart';

import '../models/field_definition.dart';

/// Drift type converters for the JSON text columns.

class FieldDefinitionListConverter
    extends TypeConverter<List<FieldDefinition>, String> {
  const FieldDefinitionListConverter();

  @override
  List<FieldDefinition> fromSql(String fromDb) {
    final list = jsonDecode(fromDb) as List<dynamic>;
    return list
        .map((e) => FieldDefinition.fromJson(e as Map<String, dynamic>))
        .toList()
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
  }

  @override
  String toSql(List<FieldDefinition> value) =>
      jsonEncode(value.map((f) => f.toJson()).toList());
}

class StringListConverter extends TypeConverter<List<String>, String> {
  const StringListConverter();

  @override
  List<String> fromSql(String fromDb) =>
      (jsonDecode(fromDb) as List<dynamic>).cast<String>();

  @override
  String toSql(List<String> value) => jsonEncode(value);
}

class StringMapConverter extends TypeConverter<Map<String, String>, String> {
  const StringMapConverter();

  @override
  Map<String, String> fromSql(String fromDb) =>
      (jsonDecode(fromDb) as Map<String, dynamic>).cast<String, String>();

  @override
  String toSql(Map<String, String> value) => jsonEncode(value);
}
