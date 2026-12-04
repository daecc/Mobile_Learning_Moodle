import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../data/models/exam_model.dart';
import '../../viewmodels/exams_viewmodel.dart';

class ExamTakeScreen extends StatefulWidget {
  final int examId;
  final String studentId;

  const ExamTakeScreen({
    super.key,
    required this.examId,
    required this.studentId,
  });

  @override
  State<ExamTakeScreen> createState() => _ExamTakeScreenState();
}

class _ExamTakeScreenState extends State<ExamTakeScreen> {
  ExamDetail? _detail;
  bool _loading = true;
  bool _submitting = false;
  String? _error;
  final DateTime _startTime = DateTime.now();

  final Map<int, String> _selectedOptions = {};
  final Map<int, Map<String, String>> _uploadedFiles = {};

  @override
  void initState() {
    super.initState();
    _loadDetail();
  }

  Future<void> _loadDetail() async {
    try {
      final vm = context.read<ExamsViewModel>();
      final d = await vm.fetchExamDetail(widget.examId, widget.studentId);
      if (mounted) {
        setState(() {
          _detail = d;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString().replaceFirst('Exception: ', '');
          _loading = false;
        });
      }
    }
  }

  Future<void> _pickAndUploadFile(int questionId) async {
    final result = await FilePicker.platform.pickFiles(withData: true);
    if (result == null || result.files.isEmpty) return;

    final file = result.files.first;
    if (file.bytes == null) return;

    try {
      final vm = context.read<ExamsViewModel>();
      final uploaded = await vm.uploadFile(file.name, file.bytes!);
      if (mounted) {
        setState(() {
          _uploadedFiles[questionId] = uploaded;
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al subir archivo: $e')),
        );
      }
    }
  }

  Future<void> _submit() async {
    if (_detail == null || _submitting) return;
    setState(() => _submitting = true);

    final elapsed = DateTime.now().difference(_startTime).inSeconds;
    final respuestas = _detail!.preguntas.map((q) {
      if (q.tipo == 'alternativas') {
        return {
          'id_pregunta': q.id,
          'respuesta_estudiante': _selectedOptions[q.id] ?? '',
          'archivo_nombre': '',
          'archivo_ruta': '',
        };
      } else {
        final fileData = _uploadedFiles[q.id];
        return {
          'id_pregunta': q.id,
          'respuesta_estudiante': '',
          'archivo_nombre': fileData?['archivo_nombre'] ?? '',
          'archivo_ruta': fileData?['archivo_ruta'] ?? '',
        };
      }
    }).toList();

    try {
      final vm = context.read<ExamsViewModel>();
      final res = await vm.submitExam(
        examId: _detail!.id,
        studentId: widget.studentId,
        tiempoEmpleadoSeg: elapsed,
        respuestas: respuestas,
      );
      if (!mounted) return;
      await showDialog(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text('Examen enviado'),
          content: Text(
            'Nota actual: ${res['nota_obtenida']} / ${res['nota_maxima']}\n'
            'Aciertos: ${res['aciertos']} · Errores: ${res['errores']}\n'
            'Pendientes de revisión: ${res['pendientes']}',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Aceptar'),
            ),
          ],
        ),
      );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() => _submitting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al enviar: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return Scaffold(
        appBar: AppBar(title: const Text('Cargando examen...')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    if (_error != null || _detail == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Examen')),
        body: Center(child: Text(_error ?? 'Error desconocido')),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(_detail!.titulo),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_detail!.descripcion.isNotEmpty) ...[
            Text(_detail!.descripcion),
            const SizedBox(height: 12),
          ],
          ..._detail!.preguntas.map((q) {
            return Card(
              margin: const EdgeInsets.only(bottom: 14),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${q.orden}. ${q.enunciado} (${q.puntaje} pts)',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 10),
                    if (q.tipo == 'alternativas')
                      ...q.opciones.map(
                        (op) => RadioListTile<String>(
                          title: Text(op),
                          value: op,
                          groupValue: _selectedOptions[q.id],
                          onChanged: (val) {
                            if (val != null) {
                              setState(() => _selectedOptions[q.id] = val);
                            }
                          },
                        ),
                      )
                    else
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ElevatedButton.icon(
                            onPressed: () => _pickAndUploadFile(q.id),
                            icon: const Icon(Icons.upload_file),
                            label: const Text('Subir foto o documento'),
                          ),
                          if (_uploadedFiles[q.id] != null) ...[
                            const SizedBox(height: 6),
                            Text(
                              'Adjuntado: ${_uploadedFiles[q.id]!['archivo_nombre']}',
                              style: const TextStyle(color: Colors.green),
                            ),
                          ],
                        ],
                      ),
                  ],
                ),
              ),
            );
          }),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: _submitting ? null : _submit,
            child: _submitting
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Enviar Examen'),
          ),
        ],
      ),
    );
  }
}
