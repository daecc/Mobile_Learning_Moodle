class ExamSummary {
  final int id;
  final String idCurso;
  final String nombreCurso;
  final String codigoCurso;
  final String titulo;
  final String descripcion;
  final int tiempoLimiteMin;
  final int totalPreguntas;
  final double notaMaxima;
  final int? ultimoIntentoId;
  final String? ultimoEstado;
  final double? ultimaNota;

  ExamSummary({
    required this.id,
    required this.idCurso,
    required this.nombreCurso,
    required this.codigoCurso,
    required this.titulo,
    required this.descripcion,
    required this.tiempoLimiteMin,
    required this.totalPreguntas,
    required this.notaMaxima,
    this.ultimoIntentoId,
    this.ultimoEstado,
    this.ultimaNota,
  });

  factory ExamSummary.fromJson(Map<String, dynamic> json) {
    return ExamSummary(
      id: json['id'] as int,
      idCurso: json['id_curso']?.toString() ?? '',
      nombreCurso: json['nombre_curso']?.toString() ?? '',
      codigoCurso: json['codigo_curso']?.toString() ?? '',
      titulo: json['titulo']?.toString() ?? '',
      descripcion: json['descripcion']?.toString() ?? '',
      tiempoLimiteMin: (json['tiempo_limite_min'] as num?)?.toInt() ?? 30,
      totalPreguntas: (json['total_preguntas'] as num?)?.toInt() ?? 0,
      notaMaxima: (json['nota_maxima'] as num?)?.toDouble() ?? 0.0,
      ultimoIntentoId: json['ultimo_intento_id'] as int?,
      ultimoEstado: json['ultimo_estado']?.toString(),
      ultimaNota: (json['ultima_nota'] as num?)?.toDouble(),
    );
  }
}

class ExamQuestion {
  final int id;
  final int orden;
  final String enunciado;
  final String tipo; // 'alternativas' | 'archivo'
  final double puntaje;
  final List<String> opciones;

  ExamQuestion({
    required this.id,
    required this.orden,
    required this.enunciado,
    required this.tipo,
    required this.puntaje,
    required this.opciones,
  });

  factory ExamQuestion.fromJson(Map<String, dynamic> json) {
    return ExamQuestion(
      id: json['id'] as int,
      orden: (json['orden'] as num?)?.toInt() ?? 1,
      enunciado: json['enunciado']?.toString() ?? '',
      tipo: json['tipo']?.toString() ?? 'alternativas',
      puntaje: (json['puntaje'] as num?)?.toDouble() ?? 1.0,
      opciones: (json['opciones'] as List<dynamic>? ?? [])
          .map((e) => e.toString())
          .toList(),
    );
  }
}

class ExamDetail {
  final int id;
  final String idCurso;
  final String titulo;
  final String descripcion;
  final int tiempoLimiteMin;
  final List<ExamQuestion> preguntas;

  ExamDetail({
    required this.id,
    required this.idCurso,
    required this.titulo,
    required this.descripcion,
    required this.tiempoLimiteMin,
    required this.preguntas,
  });

  factory ExamDetail.fromJson(Map<String, dynamic> json) {
    return ExamDetail(
      id: json['id'] as int,
      idCurso: json['id_curso']?.toString() ?? '',
      titulo: json['titulo']?.toString() ?? '',
      descripcion: json['descripcion']?.toString() ?? '',
      tiempoLimiteMin: (json['tiempo_limite_min'] as num?)?.toInt() ?? 30,
      preguntas: (json['preguntas'] as List<dynamic>? ?? [])
          .map((q) => ExamQuestion.fromJson(q as Map<String, dynamic>))
          .toList(),
    );
  }
}

class ExamAnswerReview {
  final int id;
  final int idPregunta;
  final int orden;
  final String enunciado;
  final String tipo;
  final double puntajeMaximo;
  final String respuestaCorrecta;
  final String respuestaEstudiante;
  final String archivoNombre;
  final int? esCorrecta; // 1, 0, null
  final double puntajeObtenido;
  final String comentarioDocente;

  ExamAnswerReview({
    required this.id,
    required this.idPregunta,
    required this.orden,
    required this.enunciado,
    required this.tipo,
    required this.puntajeMaximo,
    required this.respuestaCorrecta,
    required this.respuestaEstudiante,
    required this.archivoNombre,
    this.esCorrecta,
    required this.puntajeObtenido,
    required this.comentarioDocente,
  });

  factory ExamAnswerReview.fromJson(Map<String, dynamic> json) {
    return ExamAnswerReview(
      id: json['id'] as int,
      idPregunta: json['id_pregunta'] as int,
      orden: (json['orden'] as num?)?.toInt() ?? 1,
      enunciado: json['enunciado']?.toString() ?? '',
      tipo: json['tipo']?.toString() ?? 'alternativas',
      puntajeMaximo: (json['puntaje_maximo'] as num?)?.toDouble() ?? 0.0,
      respuestaCorrecta: json['respuesta_correcta']?.toString() ?? '',
      respuestaEstudiante: json['respuesta_estudiante']?.toString() ?? '',
      archivoNombre: json['archivo_nombre']?.toString() ?? '',
      esCorrecta: json['es_correcta'] as int?,
      puntajeObtenido: (json['puntaje_obtenido'] as num?)?.toDouble() ?? 0.0,
      comentarioDocente: json['comentario_docente']?.toString() ?? '',
    );
  }
}

class ExamAttemptHistory {
  final int id;
  final int idExamen;
  final String tituloExamen;
  final String nombreCurso;
  final String estado;
  final double notaObtenida;
  final double notaMaxima;
  final int aciertos;
  final int errores;
  final int pendientes;
  final int tiempoEmpleadoSeg;
  final String fechaEnvio;
  final List<ExamAnswerReview> respuestas;

  ExamAttemptHistory({
    required this.id,
    required this.idExamen,
    required this.tituloExamen,
    required this.nombreCurso,
    required this.estado,
    required this.notaObtenida,
    required this.notaMaxima,
    required this.aciertos,
    required this.errores,
    required this.pendientes,
    required this.tiempoEmpleadoSeg,
    required this.fechaEnvio,
    required this.respuestas,
  });

  factory ExamAttemptHistory.fromJson(Map<String, dynamic> json) {
    return ExamAttemptHistory(
      id: json['id'] as int,
      idExamen: json['id_examen'] as int,
      tituloExamen: json['titulo_examen']?.toString() ?? '',
      nombreCurso: json['nombre_curso']?.toString() ?? '',
      estado: json['estado']?.toString() ?? 'calificado',
      notaObtenida: (json['nota_obtenida'] as num?)?.toDouble() ?? 0.0,
      notaMaxima: (json['nota_maxima'] as num?)?.toDouble() ?? 0.0,
      aciertos: (json['aciertos'] as num?)?.toInt() ?? 0,
      errores: (json['errores'] as num?)?.toInt() ?? 0,
      pendientes: (json['pendientes'] as num?)?.toInt() ?? 0,
      tiempoEmpleadoSeg: (json['tiempo_empleado_seg'] as num?)?.toInt() ?? 0,
      fechaEnvio: json['fecha_envio']?.toString() ?? '',
      respuestas: (json['respuestas'] as List<dynamic>? ?? [])
          .map((r) => ExamAnswerReview.fromJson(r as Map<String, dynamic>))
          .toList(),
    );
  }
}
