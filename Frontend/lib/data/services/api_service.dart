import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../core/constants/api_constants.dart';
import '../models/course_model.dart';
import '../models/risk_detail_model.dart';
import '../models/student_model.dart';
import '../models/chat_message_model.dart';
import 'local_cache_service.dart';

class _ApiAuthException implements Exception {
  final String message;
  const _ApiAuthException(this.message);

  @override
  String toString() => 'Exception: $message';
}

/// Resultado consolidado de las revisiones de diagnóstico y semanas previas
class DiagnosticReviewsResult {
  final List<String> cursosRevisados;
  final int semanasPreviasCompletadas;

  const DiagnosticReviewsResult({
    this.cursosRevisados = const [],
    this.semanasPreviasCompletadas = 0,
  });
}

/// Cliente HTTP hacia la Rumbo API con caché SQLite local (`sqflite`) para
/// operación offline real y respaldo de demostración.
class ApiService {
  final http.Client _client;
  final String baseUrl;
  final LocalCacheStore _cache;

  bool _isOfflineMode = false;
  DateTime? _lastCacheTimestamp;

  bool get isOfflineMode => _isOfflineMode;
  DateTime? get lastCacheTimestamp => _lastCacheTimestamp;

  ApiService({
    http.Client? client,
    String? baseUrl,
    LocalCacheStore? cacheStore,
  })  : _client = client ?? http.Client(),
        baseUrl = baseUrl ?? ApiConstants.baseUrl,
        _cache = cacheStore ?? LocalCacheService();

  // ---------------------------------------------------------------------------
  // Autenticación
  // ---------------------------------------------------------------------------

  Future<Student> login(String codigo, String password) async {
    try {
      final resp = await _client
          .post(
            Uri.parse('$baseUrl${ApiConstants.loginEndpoint}'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'codigo': codigo, 'password': password}),
          )
          .timeout(ApiConstants.timeout);

      if (resp.statusCode == 200) {
        final body = jsonDecode(resp.body) as Map<String, dynamic>;
        final student = Student.fromJson(body['estudiante'] as Map<String, dynamic>);
        _isOfflineMode = false;
        await _cache.saveSession(codigo, student);
        return student;
      }

      // Error de credenciales rechazadas por Moodle (no usar caché offline)
      if (resp.statusCode == 400 || resp.statusCode == 401 || resp.statusCode == 403) {
        try {
          final body = jsonDecode(resp.body);
          if (body is Map && body.containsKey('detail')) {
            throw _ApiAuthException(body['detail'].toString());
          }
        } catch (e) {
          if (e is _ApiAuthException) rethrow;
        }
        throw _ApiAuthException('Credenciales incorrectas (${resp.statusCode}).');
      }

      throw Exception('Error del servidor (${resp.statusCode}).');
    } on _ApiAuthException {
      rethrow;
    } catch (e) {
      // Sin conexión o servidor no disponible: intentar sesión guardada en SQLite local
      final cachedStudent = await _cache.getSession(codigo);
      if (cachedStudent != null) {
        _isOfflineMode = true;
        return cachedStudent;
      }

      // Si el código es explícitamente DEMO sin red
      if (codigo.trim().toUpperCase() == 'DEMO') {
        _isOfflineMode = true;
        return demoStudent;
      }
      rethrow;
    }
  }

  // ---------------------------------------------------------------------------
  // Cursos
  // ---------------------------------------------------------------------------

  /// Obtiene los cursos del estudiante. Si no hay conexión, lee la última copia
  /// real almacenada en la base de datos SQLite local (`sqflite`).
  Future<StudentCoursesResponse> getStudentCourses(
    String studentId, {
    bool refresh = false,
  }) async {
    try {
      final query = refresh ? '?refresh=true' : '';
      final resp = await _client
          .get(Uri.parse('$baseUrl${ApiConstants.coursesEndpoint}/$studentId/cursos$query'))
          .timeout(ApiConstants.timeout);
      if (resp.statusCode == 200) {
        final parsed = StudentCoursesResponse.fromJson(
          jsonDecode(resp.body) as Map<String, dynamic>,
        );
        _isOfflineMode = false;
        _lastCacheTimestamp = DateTime.now();
        await _cache.saveCoursesJson(studentId, resp.body);
        return parsed;
      }
      throw Exception('Respuesta ${resp.statusCode}');
    } catch (e) {
      // 1. Intentar caché real en SQLite local (modo offline)
      final cached = await _cache.getCourses(studentId);
      if (cached != null) {
        _isOfflineMode = true;
        _lastCacheTimestamp = cached.updatedAt;
        return cached.data;
      }

      // 2. Respaldo demo únicamente para usuario DEMO o pruebas
      final upper = studentId.toUpperCase();
      if (upper.contains('DEMO') || studentId == 'EST-0001') {
        _isOfflineMode = true;
        return getDemoCourses(studentId);
      }
      rethrow;
    }
  }

  /// Detalle de riesgo de un curso. Si no hay conexión, lee desde SQLite local.
  Future<RiskDetailResponse> getCourseRiskDetail(
    String studentId,
    String courseId, {
    bool refresh = false,
  }) async {
    try {
      final query = refresh ? '?refresh=true' : '';
      final resp = await _client
          .get(
            Uri.parse(
              '$baseUrl${ApiConstants.coursesEndpoint}/$studentId/cursos/$courseId/riesgo$query',
            ),
          )
          .timeout(ApiConstants.timeout);
      if (resp.statusCode == 200) {
        final parsed = RiskDetailResponse.fromJson(
          jsonDecode(resp.body) as Map<String, dynamic>,
        );
        _isOfflineMode = false;
        await _cache.saveRiskDetailJson(studentId, courseId, resp.body);
        return parsed;
      }
      throw Exception('Respuesta ${resp.statusCode}');
    } catch (e) {
      // 1. Intentar caché real en SQLite local (modo offline)
      final cached = await _cache.getRiskDetail(studentId, courseId);
      if (cached != null) {
        _isOfflineMode = true;
        _lastCacheTimestamp = cached.updatedAt;
        return cached.data;
      }

      // 2. Respaldo demo únicamente para usuario DEMO o pruebas
      final upper = studentId.toUpperCase();
      if (upper.contains('DEMO') || studentId == 'EST-0001') {
        _isOfflineMode = true;
        return getDemoRiskDetail(studentId, courseId);
      }
      rethrow;
    }
  }

  // ---------------------------------------------------------------------------
  // Tutor Inteligente IA
  // ---------------------------------------------------------------------------

  Future<TutorChatResponseModel> sendMessageToTutor({
    required String studentId,
    String? courseId,
    required String message,
    List<Map<String, String>> history = const [],
  }) async {
    try {
      final resp = await _client
          .post(
            Uri.parse('$baseUrl${ApiConstants.tutorEndpoint}'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'id_estudiante': studentId,
              'id_curso': courseId,
              'mensaje': message,
              'historial': history,
            }),
          )
          .timeout(ApiConstants.timeout);

      if (resp.statusCode == 200) {
        return TutorChatResponseModel.fromJson(
          jsonDecode(resp.body) as Map<String, dynamic>,
        );
      }
      throw Exception('Error del tutor (${resp.statusCode})');
    } catch (e) {
      // Fallback local en caso de desconexión
      return TutorChatResponseModel(
        respuesta:
            'Hola, estoy operando en modo local asistido (sin conexión). Para mejorar tu desempeño, revisa tus cursos guardados en el dispositivo y prioriza las tareas pendientes para mantener tu riesgo en zona segura.',
        sugerencias: [
          '¿Cómo organizo mis horarios?',
          'Tips para estudiar mejor',
          'Revisar mis tareas',
        ],
      );
    }
  }

  // ---------------------------------------------------------------------------
  // Revisiones de Diagnóstico Metacognitivo ("Estratega del Aprendizaje")
  // ---------------------------------------------------------------------------

  Future<DiagnosticReviewsResult> getDiagnosticReviews(String studentId) async {
    try {
      final resp = await _client
          .get(
            Uri.parse('$baseUrl/api/estudiantes/$studentId/revisiones-diagnostico'),
          )
          .timeout(ApiConstants.timeout);

      if (resp.statusCode == 200) {
        await _cache.saveDiagnosticReviewsJson(studentId, resp.body);
        final body = jsonDecode(resp.body) as Map<String, dynamic>;
        final list = body['cursos_revisados'] as List<dynamic>?;
        final semanas = (body['semanas_previas_completadas'] as num?)?.toInt() ?? 0;
        return DiagnosticReviewsResult(
          cursosRevisados: list?.map((e) => e.toString()).toList() ?? [],
          semanasPreviasCompletadas: semanas,
        );
      }
      throw Exception('Respuesta ${resp.statusCode}');
    } catch (_) {
      final cached = await _cache.getDiagnosticReviewsJson(studentId);
      if (cached != null) {
        final list = cached['cursos_revisados'] as List<dynamic>?;
        final semanas = (cached['semanas_previas_completadas'] as num?)?.toInt() ?? 0;
        return DiagnosticReviewsResult(
          cursosRevisados: list?.map((e) => e.toString()).toList() ?? [],
          semanasPreviasCompletadas: semanas,
        );
      }
      return const DiagnosticReviewsResult();
    }
  }

  Future<DiagnosticReviewsResult> recordDiagnosticReview(
    String studentId,
    String courseId,
  ) async {
    try {
      final resp = await _client
          .post(
            Uri.parse('$baseUrl/api/estudiantes/$studentId/cursos/$courseId/revision-diagnostico'),
          )
          .timeout(ApiConstants.timeout);

      if (resp.statusCode == 200) {
        await _cache.saveDiagnosticReviewsJson(studentId, resp.body);
        final body = jsonDecode(resp.body) as Map<String, dynamic>;
        final list = body['cursos_revisados'] as List<dynamic>?;
        final semanas = (body['semanas_previas_completadas'] as num?)?.toInt() ?? 0;
        return DiagnosticReviewsResult(
          cursosRevisados: list?.map((e) => e.toString()).toList() ?? [],
          semanasPreviasCompletadas: semanas,
        );
      }
      throw Exception('Respuesta ${resp.statusCode}');
    } catch (_) {
      // Guardar revisión localmente en caché si no hay internet
      final existing = await _cache.getDiagnosticReviewsJson(studentId) ??
          <String, dynamic>{
            'cursos_revisados': <String>[],
            'semanas_previas_completadas': 0,
          };
      final list = (existing['cursos_revisados'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toSet() ??
          <String>{};
      list.add(courseId);
      final updated = {
        'cursos_revisados': list.toList(),
        'semanas_previas_completadas':
            (existing['semanas_previas_completadas'] as num?)?.toInt() ?? 0,
      };
      await _cache.saveDiagnosticReviewsJson(studentId, jsonEncode(updated));
      return DiagnosticReviewsResult(
        cursosRevisados: list.toList(),
        semanasPreviasCompletadas:
            (existing['semanas_previas_completadas'] as num?)?.toInt() ?? 0,
      );
    }
  }

  // ---------------------------------------------------------------------------
  // Data de demostración (offline)
  // ---------------------------------------------------------------------------

  static const Student demoStudent = Student(
    idEstudiante: 'EST-0001',
    nombre: 'Valeria Quispe',
    carrera: 'Ingeniería de Software',
    ciclo: 'Pregrado',
    email: 'valeria.quispe@universidad.edu.pe',
  );

  StudentCoursesResponse getDemoCourses(String studentId) {
    return StudentCoursesResponse(
      idEstudiante: demoStudent.idEstudiante,
      nombreEstudiante: demoStudent.nombre,
      totalCursos: _demoCourses.length,
      resumenRiesgo: const RiskDistributionSummary(
        bajo: 1,
        moderado: 2,
        critico: 1,
        sinEstimacion: 1,
      ),
      cursos: _demoCourses,
    );
  }

  static const List<CourseRiskSummary> _demoCourses = [
    CourseRiskSummary(
      idCurso: 'CUR-001',
      nombreCurso: 'Patrones de Diseño de Software',
      codigoCurso: 'IS-401',
      creditos: 4,
      docente: 'Mg. Carlos Mendoza',
      probabilidadRiesgo: 0.85,
      porcentajeRiesgo: 85,
      nivelRiesgo: 'CRITICO',
    ),
    CourseRiskSummary(
      idCurso: 'CUR-002',
      nombreCurso: 'Ingeniería de Requisitos',
      codigoCurso: 'IS-402',
      creditos: 4,
      docente: 'Ing. Renzo Huamán',
      probabilidadRiesgo: 0.52,
      porcentajeRiesgo: 52,
      nivelRiesgo: 'MODERADO',
    ),
    CourseRiskSummary(
      idCurso: 'CUR-003',
      nombreCurso: 'Arquitectura de Software',
      codigoCurso: 'IS-403',
      creditos: 3,
      docente: 'Dr. Fernando Quispe',
      probabilidadRiesgo: 0.41,
      porcentajeRiesgo: 41,
      nivelRiesgo: 'MODERADO',
    ),
    CourseRiskSummary(
      idCurso: 'CUR-004',
      nombreCurso: 'Base de Datos II',
      codigoCurso: 'IS-404',
      creditos: 4,
      docente: 'Mg. Patricia Morales',
      probabilidadRiesgo: 0.18,
      porcentajeRiesgo: 18,
      nivelRiesgo: 'BAJO',
    ),
    CourseRiskSummary(
      idCurso: 'CUR-005',
      nombreCurso: 'Gestión de Proyectos de Software',
      codigoCurso: 'IS-405',
      creditos: 3,
      docente: 'Ing. Jorge Alarcón',
      probabilidadRiesgo: -1.0,
      porcentajeRiesgo: -1,
      nivelRiesgo: 'SIN_ESTIMACION',
      fechaEstimacion: 'Desde el 19 de oct.',
    ),
  ];

  RiskDetailResponse getDemoRiskDetail(String studentId, String courseId) {
    switch (courseId) {
      case 'CUR-001':
        return _criticoPatrones;
      case 'CUR-002':
        return _moderadoRequisitos;
      case 'CUR-003':
        return _moderadoArquitectura;
      case 'CUR-005':
        return _sinEstimacionGestion;
      case 'CUR-004':
      default:
        return _seguroBaseDatos;
    }
  }

  static const RiskDetailResponse _criticoPatrones = RiskDetailResponse(
    idEstudiante: 'EST-0001',
    idCurso: 'CUR-001',
    nombreCurso: 'Patrones de Diseño de Software',
    codigoCurso: 'IS-401',
    fechaCorte: '2026-10-14',
    probabilidadRiesgo: 0.85,
    porcentajeRiesgo: 85,
    nivelRiesgo: 'CRITICO',
    alertaTitulo: 'ALERTA TEMPRANA',
    alertaMensaje: 'Detectamos señales de riesgo. Aún estás a tiempo de mejorar.',
    accionRecomendada:
        'Conéctate hoy a Moodle, revisa las tareas vencidas y solicita una tutoría.',
    rangoMin: 78,
    rangoMax: 91,
    pasoTitulo: 'Prioridad inmediata',
    pasoSubtitulo: 'Entrega la Tarea 4: Patrón Observer',
    pasoTipo: 'task',
    actualizadoLabel: 'Actualizado hoy, 07:30 · se recalcula a diario',
    siguientePasoDetalle: 'Vence el viernes 16 de octubre',
    factores: FactoresBundle(
      periodo: 'últimas 4 semanas',
      sumanRiesgo: 4,
      jueganFavor: 2,
      reflexionOpciones: [
        'Organizar mi tiempo',
        'Entender los temas',
        'Participar más en clase',
        'No estoy seguro',
      ],
      riesgos: [
        RiskFactor(
          clave: 'inactividad',
          titulo: 'Llevas 5 días sin entrar al curso',
          subtitulo: 'Antes entrabas cada 2 días, en promedio.',
          impacto: 'aumenta',
          influencia: 3,
          chartType: 'day_circles',
          chartValues: [1, 1, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0],
        ),
        RiskFactor(
          clave: 'cuestionarios',
          titulo: 'Tu promedio en los últimos 3 cuestionarios es 11/20',
          subtitulo: 'Empezaste con 14 y ha ido bajando de a poco.',
          impacto: 'aumenta',
          influencia: 3,
          chartType: 'quiz_trend',
          chartValues: [14, 12, 11],
        ),
        RiskFactor(
          clave: 'tareas',
          titulo: 'Tienes 2 tareas pendientes',
          subtitulo: 'Entregaste 3 de 5. La Tarea 4 vence el viernes 16.',
          impacto: 'aumenta',
          influencia: 2,
          chartType: 'tasks_timeline',
          chartValues: [1, 1, 1, 0, 0],
          tareas: [
            TaskDetailItem(
              id: 1,
              nombre: 'Tarea 1: Introducción y Caso de Estudio',
              estado: 'entregada',
              fechaLimite: '02/10/2026 23:59',
              fechaEntrega: '01/10/2026 19:30',
              calificacion: '16.0 / 20',
            ),
            TaskDetailItem(
              id: 2,
              nombre: 'Tarea 2: Análisis de Requisitos',
              estado: 'entregada',
              fechaLimite: '09/10/2026 23:59',
              fechaEntrega: '09/10/2026 21:10',
              calificacion: '14.5 / 20',
            ),
            TaskDetailItem(
              id: 3,
              nombre: 'Tarea 3: Diseño de Arquitectura',
              estado: 'entregada',
              fechaLimite: '16/10/2026 23:59',
              fechaEntrega: '15/10/2026 22:00',
              calificacion: '15.0 / 20',
            ),
            TaskDetailItem(
              id: 4,
              nombre: 'Tarea 4: Implementación de Módulos Core',
              estado: 'pendiente',
              fechaLimite: '23/10/2026 23:59',
            ),
            TaskDetailItem(
              id: 5,
              nombre: 'Tarea 5: Informe Final de Calidad',
              estado: 'pendiente',
              fechaLimite: '30/10/2026 23:59',
            ),
          ],
        ),
        RiskFactor(
          clave: 'accesos',
          titulo: 'Constancia semanal: 1 día activo',
          subtitulo: 'Registraste estudio en 1 día esta semana frente a la meta recomendada (4 días).',
          impacto: 'aumenta',
          influencia: 2,
          chartType: 'weekly_logins',
          chartValues: [1, 4],
        ),
      ],
      favorables: [
        RiskFactor(
          clave: 'parcial',
          titulo: 'Sacaste 14/20 en el examen parcial',
          subtitulo: 'Demuestra que entiendes la base del curso.',
          impacto: 'reduce',
          influencia: 2,
        ),
        RiskFactor(
          clave: 'entregas',
          titulo: 'Entregaste a tiempo tus 3 primeras tareas',
          subtitulo: 'La constancia sostiene tu avance.',
          impacto: 'reduce',
          influencia: 2,
        ),
      ],
    ),
  );

  static const RiskDetailResponse _moderadoRequisitos = RiskDetailResponse(
    idEstudiante: 'EST-0001',
    idCurso: 'CUR-002',
    nombreCurso: 'Ingeniería de Requisitos',
    codigoCurso: 'IS-402',
    fechaCorte: '2026-10-14',
    probabilidadRiesgo: 0.52,
    porcentajeRiesgo: 52,
    nivelRiesgo: 'MODERADO',
    alertaTitulo: 'Atención requerida',
    alertaMensaje: 'Hay algunas señales que conviene atender.',
    accionRecomendada:
        'Planifica tus próximas 48 horas y entrega los ejercicios pendientes.',
    rangoMin: 44,
    rangoMax: 60,
    pasoTitulo: 'Qué puedes hacer ahora',
    pasoSubtitulo: 'Entrega la Tarea 2: Casos de uso',
    pasoTipo: 'task',
    actualizadoLabel: 'Actualizado hoy, 07:30 · se recalcula a diario',
    siguientePasoDetalle: 'Vence el martes 15 de octubre',
  );

  static const RiskDetailResponse _moderadoArquitectura = RiskDetailResponse(
    idEstudiante: 'EST-0001',
    idCurso: 'CUR-003',
    nombreCurso: 'Arquitectura de Software',
    codigoCurso: 'IS-403',
    fechaCorte: '2026-10-14',
    probabilidadRiesgo: 0.41,
    porcentajeRiesgo: 41,
    nivelRiesgo: 'MODERADO',
    alertaTitulo: 'Atención requerida',
    alertaMensaje: 'Hay algunas señales que conviene atender.',
    accionRecomendada:
        'Revisa el último módulo práctico y resuelve las dudas con el docente.',
    rangoMin: 33,
    rangoMax: 49,
    pasoTitulo: 'Qué puedes hacer ahora',
    pasoSubtitulo: 'Repasa el módulo de vistas arquitectónicas',
    pasoTipo: 'task',
    actualizadoLabel: 'Actualizado hoy, 07:30 · se recalcula a diario',
  );

  static const RiskDetailResponse _seguroBaseDatos = RiskDetailResponse(
    idEstudiante: 'EST-0001',
    idCurso: 'CUR-004',
    nombreCurso: 'Base de Datos II',
    codigoCurso: 'IS-404',
    fechaCorte: '2026-10-14',
    probabilidadRiesgo: 0.18,
    porcentajeRiesgo: 18,
    nivelRiesgo: 'BAJO',
    alertaTitulo: 'Vas por buen camino',
    alertaMensaje: 'Vas por buen camino en este curso.',
    accionRecomendada:
        'Mantén tu ritmo constante y participa en los foros del curso.',
    rangoMin: 11,
    rangoMax: 27,
    pasoTitulo: 'Para mantener el ritmo',
    pasoSubtitulo: 'Cuestionario 4: Normalización',
    pasoTipo: 'quiz',
    actualizadoLabel: 'Actualizado hoy, 07:30 · se recalcula a diario',
    siguientePasoDetalle: 'Se abre el miércoles 14 de octubre',
    factores: FactoresBundle(
      periodo: 'últimas 4 semanas',
      sumanRiesgo: 1,
      jueganFavor: 4,
      reflexionOpciones: [
        'Organizar mi tiempo',
        'Entender los temas',
        'Participar más en clase',
        'No estoy seguro',
      ],
      riesgos: [
        RiskFactor(
          clave: 'cuestionarios',
          titulo: 'Tu promedio en cuestionarios es 17/20',
          subtitulo: 'Vas bien, mantén el ritmo de repaso.',
          impacto: 'aumenta',
          influencia: 1,
          chartType: 'quiz_trend',
          chartValues: [16, 17, 17],
        ),
      ],
      favorables: [
        RiskFactor(
          clave: 'tareas',
          titulo: 'Has completado el 100% de entregas',
          subtitulo: 'Entregaste todas las tareas a tiempo.',
          impacto: 'reduce',
          influencia: 3,
          chartType: 'tasks_timeline',
          chartValues: [1, 1, 1, 1],
          tareas: [
            TaskDetailItem(
              id: 11,
              nombre: 'Laboratorio 1: Configuración de Entorno',
              estado: 'entregada',
              fechaLimite: '05/10/2026 23:59',
              fechaEntrega: '04/10/2026 18:20',
              calificacion: '18.0 / 20',
            ),
            TaskDetailItem(
              id: 12,
              nombre: 'Laboratorio 2: Programación Asíncrona',
              estado: 'entregada',
              fechaLimite: '12/10/2026 23:59',
              fechaEntrega: '11/10/2026 20:00',
              calificacion: '17.5 / 20',
            ),
            TaskDetailItem(
              id: 13,
              nombre: 'Laboratorio 3: Consumo de APIs REST',
              estado: 'entregada',
              fechaLimite: '19/10/2026 23:59',
              fechaEntrega: '18/10/2026 15:45',
              calificacion: '19.0 / 20',
            ),
            TaskDetailItem(
              id: 14,
              nombre: 'Laboratorio 4: Pruebas y Despliegue',
              estado: 'entregada',
              fechaLimite: '26/10/2026 23:59',
              fechaEntrega: '24/10/2026 19:10',
              calificacion: '16.0 / 20',
            ),
          ],
        ),
        RiskFactor(
          clave: 'accesos',
          titulo: 'Entras al curso 5 veces por semana',
          subtitulo: 'Por encima del promedio de tu sección.',
          impacto: 'reduce',
          influencia: 2,
        ),
        RiskFactor(
          clave: 'materiales',
          titulo: 'Revisaste el 90% de los materiales',
          subtitulo: 'Consultas las lecturas y diapositivas.',
          impacto: 'reduce',
          influencia: 2,
        ),
        RiskFactor(
          clave: 'participacion',
          titulo: 'Participas activamente en los foros',
          subtitulo: 'Tus aportes ayudan a consolidar el tema.',
          impacto: 'reduce',
          influencia: 2,
        ),
      ],
    ),
  );

  static const RiskDetailResponse _sinEstimacionGestion = RiskDetailResponse(
    idEstudiante: 'EST-0001',
    idCurso: 'CUR-005',
    nombreCurso: 'Gestión de Proyectos de Software',
    codigoCurso: 'IS-405',
    fechaCorte: '2026-10-14',
    probabilidadRiesgo: -1.0,
    porcentajeRiesgo: -1,
    nivelRiesgo: 'SIN_ESTIMACION',
    alertaTitulo: 'Sin estimación todavía',
    alertaMensaje: 'Aún no hay suficiente actividad para estimar',
    accionRecomendada: 'Ingresa al curso para que podamos calcular tu riesgo.',
    rangoMin: 0,
    rangoMax: 0,
    actualizadoLabel: 'Revisado hoy, 07:30',
    mensajeSinEstimacion: 'Aún no hay suficiente actividad para estimar',
    progresoSemana: 'Semana 1 de 2',
    progresoActual: 1,
    progresoTotal: 2,
  );
}
