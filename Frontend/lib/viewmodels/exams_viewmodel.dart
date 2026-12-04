import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../core/constants/api_constants.dart';
import '../data/models/exam_model.dart';

class ExamsViewModel extends ChangeNotifier {
  bool _isLoading = false;
  String? _errorMessage;
  List<ExamSummary> _exams = [];
  List<ExamAttemptHistory> _history = [];

  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  List<ExamSummary> get exams => _exams;
  List<ExamAttemptHistory> get history => _history;

  Future<void> loadExamsAndHistory(String studentId) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final examsUri = Uri.parse(
        '${ApiConstants.baseUrl}${ApiConstants.examenesEndpoint}/estudiante/$studentId',
      );
      final histUri = Uri.parse(
        '${ApiConstants.baseUrl}${ApiConstants.examenesEndpoint}/estudiante/$studentId/historial',
      );

      final responses = await Future.wait([
        http.get(examsUri).timeout(ApiConstants.timeout),
        http.get(histUri).timeout(ApiConstants.timeout),
      ]);

      if (responses[0].statusCode == 200) {
        final List<dynamic> list = jsonDecode(responses[0].body);
        _exams = list
            .map((e) => ExamSummary.fromJson(e as Map<String, dynamic>))
            .toList();
      } else {
        throw Exception('Error cargando exámenes (${responses[0].statusCode})');
      }

      if (responses[1].statusCode == 200) {
        final List<dynamic> list = jsonDecode(responses[1].body);
        _history = list
            .map((e) => ExamAttemptHistory.fromJson(e as Map<String, dynamic>))
            .toList();
      }
    } catch (e) {
      _errorMessage = e.toString().replaceFirst('Exception: ', '');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<ExamDetail> fetchExamDetail(int examId, String studentId) async {
    final uri = Uri.parse(
      '${ApiConstants.baseUrl}${ApiConstants.examenesEndpoint}/$examId/detalle?id_estudiante=$studentId',
    );
    final res = await http.get(uri).timeout(ApiConstants.timeout);
    if (res.statusCode == 200) {
      return ExamDetail.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
    }
    throw Exception('No se pudo cargar el examen (${res.statusCode})');
  }

  Future<Map<String, String>> uploadFile(
    String fileName,
    List<int> bytes,
  ) async {
    final uri = Uri.parse(
      '${ApiConstants.baseUrl}${ApiConstants.examenesEndpoint}/upload',
    );
    final request = http.MultipartRequest('POST', uri);
    request.files.add(
      http.MultipartFile.fromBytes('file', bytes, filename: fileName),
    );
    final streamed = await request.send().timeout(ApiConstants.timeout);
    final res = await http.Response.fromStream(streamed);
    if (res.statusCode == 200) {
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      return {
        'archivo_nombre': data['archivo_nombre']?.toString() ?? fileName,
        'archivo_ruta': data['archivo_ruta']?.toString() ?? '',
      };
    }
    throw Exception('Error subiendo archivo (${res.statusCode})');
  }

  Future<Map<String, dynamic>> submitExam({
    required int examId,
    required String studentId,
    required int tiempoEmpleadoSeg,
    required List<Map<String, dynamic>> respuestas,
  }) async {
    final uri = Uri.parse(
      '${ApiConstants.baseUrl}${ApiConstants.examenesEndpoint}/$examId/enviar',
    );
    final res = await http
        .post(
          uri,
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'id_estudiante': studentId,
            'tiempo_empleado_seg': tiempoEmpleadoSeg,
            'respuestas': respuestas,
          }),
        )
        .timeout(ApiConstants.timeout);

    if (res.statusCode == 200) {
      final result = jsonDecode(res.body) as Map<String, dynamic>;
      await loadExamsAndHistory(studentId);
      return result;
    }
    throw Exception('Error enviando examen (${res.statusCode})');
  }
}
