import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/book_model.dart';

class GoogleDriveService {
  static final GoogleDriveService _instance = GoogleDriveService._internal();
  factory GoogleDriveService() => _instance;
  GoogleDriveService._internal();

  static const _apiKey = 'AIzaSyCW47NeIUSMg9Tzp3DI3zFSvqtoCOxblek';
  static const _baseUrl = 'https://www.googleapis.com/drive/v3';

  static const libraryFolderId = '1iDWSeecjU_Hvj7wHQ2TtRxIMWJe_aWW0';
  static const examFolderId = '1U1w9weN2v4JP62t6Bl7-QTUwlF6lcUjB';

  Future<List<BookModel>> listBooks({String folderId = libraryFolderId}) async {
    final uri = Uri.parse(
      '$_baseUrl/files'
      '?q=${Uri.encodeComponent("'$folderId' in parents and mimeType='application/pdf' and trashed=false")}'
      '&fields=files(id,name,thumbnailLink)'
      '&orderBy=name'
      '&key=$_apiKey',
    );

    final response = await http.get(uri);
    if (response.statusCode != 200) {
      throw Exception('Failed to load books: ${response.body}');
    }

    final data = jsonDecode(response.body);
    final files = data['files'] as List<dynamic>? ?? [];
    return files.map((f) => BookModel(
      id: f['id'] ?? '',
      name: f['name'] ?? 'Unknown',
      thumbnailLink: f['thumbnailLink'],
    )).toList();
  }

}
