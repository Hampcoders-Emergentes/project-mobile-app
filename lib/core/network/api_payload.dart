import 'dart:convert';

typedef ApiObject = Map<String, Object?>;

ApiObject apiObject(Object? value) {
  final decoded = value is String ? jsonDecode(value) : value;
  if (decoded is ApiObject) return decoded;
  throw const FormatException('Expected an API object');
}

String apiText(ApiObject object, String key) {
  final value = object[key];
  if (value is String && value.trim().isNotEmpty) return value;
  throw FormatException('Missing or invalid field: $key');
}

List<T> apiList<T>(ApiObject object, String key, T Function(ApiObject) parse) {
  final value = object[key];
  if (value is! List<Object?>) throw FormatException('Invalid list: $key');
  return List.unmodifiable(value.map((item) => parse(apiObject(item))));
}
