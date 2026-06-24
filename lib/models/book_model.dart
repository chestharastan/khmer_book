class BookModel {
  final String id;
  final String name;
  final String? thumbnailLink;

  const BookModel({
    required this.id,
    required this.name,
    this.thumbnailLink,
  });

  String get displayName => name.replaceAll(RegExp(r'\.pdf$', caseSensitive: false), '');
}
