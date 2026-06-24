import 'dart:convert';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import '../models/exam_model.dart';

class DriveSaveService {
  static final DriveSaveService _instance = DriveSaveService._internal();
  factory DriveSaveService() => _instance;
  DriveSaveService._internal();

  Future<String> saveExam(ExamModel exam) async {
    final dir = await getApplicationDocumentsDirectory();
    final examsDir = Directory('${dir.path}/exams');
    if (!await examsDir.exists()) await examsDir.create(recursive: true);

    final safeName = exam.title.replaceAll(RegExp(r'[^a-zA-Z0-9_\-]'), '_');
    final fileName = '${safeName}_${DateTime.now().millisecondsSinceEpoch}.json';
    final file = File('${examsDir.path}/$fileName');
    await file.writeAsString(jsonEncode(exam.toJson()));
    return fileName;
  }

  Future<List<ExamModel>> loadSavedExams() async {
    final dir = await getApplicationDocumentsDirectory();
    final examsDir = Directory('${dir.path}/exams');
    if (!await examsDir.exists()) return [];

    final files = await examsDir.list().where((f) => f.path.endsWith('.json')).toList();
    final exams = <ExamModel>[];
    for (final f in files) {
      try {
        final json = jsonDecode(await File(f.path).readAsString());
        exams.add(ExamModel.fromJson(json, json['bookName'] ?? ''));
      } catch (_) {}
    }
    exams.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return exams;
  }
}
