import 'package:flutter/material.dart';
import '../../data/models/exam_model.dart';

class ExamReviewScreen extends StatelessWidget {
  final ExamAttemptHistory attempt;

  const ExamReviewScreen({super.key, required this.attempt});

  @override
  Widget build(BuildContext context) {
    final isCalificado = attempt.estado == 'calificado';

    return Scaffold(
      appBar: AppBar(title: Text(attempt.tituloExamen)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Nota: ${attempt.notaObtenida} / ${attempt.notaMaxima}',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                      ),
                      Chip(
                        label: Text(
                          isCalificado ? 'Calificado' : 'Pendiente de revisión',
                        ),
                        backgroundColor: isCalificado
                            ? Colors.green.withValues(alpha: 0.2)
                            : Colors.orange.withValues(alpha: 0.2),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text('Curso: ${attempt.nombreCurso}'),
                  const SizedBox(height: 4),
                  Text(
                    'Aciertos: ${attempt.aciertos} · Errores: ${attempt.errores} · Pendientes: ${attempt.pendientes}',
                  ),
                  Text('Tiempo empleado: ${attempt.tiempoEmpleadoSeg} seg'),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Revisión de preguntas',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
          ),
          const SizedBox(height: 8),
          ...attempt.respuestas.map((r) {
            Color borderColor = Colors.orange;
            String statusText = 'Pendiente de revisión';
            if (r.esCorrecta == 1) {
              borderColor = Colors.green;
              statusText = 'Correcta (+${r.puntajeObtenido} pts)';
            } else if (r.esCorrecta == 0) {
              borderColor = Colors.red;
              statusText = 'Incorrecta (0 / ${r.puntajeMaximo} pts)';
            }

            return Card(
              margin: const EdgeInsets.only(bottom: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(color: borderColor.withValues(alpha: 0.6)),
              ),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${r.orden}. ${r.enunciado}',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    if (r.tipo == 'alternativas') ...[
                      Text(
                        'Tu respuesta: ${r.respuestaEstudiante.isEmpty ? "(sin respuesta)" : r.respuestaEstudiante}',
                      ),
                      Text(
                        'Respuesta correcta: ${r.respuestaCorrecta}',
                        style: const TextStyle(
                          color: Colors.green,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ] else ...[
                      Text(
                        'Archivo enviado: ${r.archivoNombre.isEmpty ? "(ninguno)" : r.archivoNombre}',
                      ),
                    ],
                    const SizedBox(height: 6),
                    Text(
                      statusText,
                      style: TextStyle(
                        color: borderColor,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (r.comentarioDocente.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        'Comentario del docente: ${r.comentarioDocente}',
                        style: const TextStyle(fontStyle: FontStyle.italic),
                      ),
                    ],
                  ],
                ),
              ),
            );
          }),
        ],
      ),
    );
  }
}
