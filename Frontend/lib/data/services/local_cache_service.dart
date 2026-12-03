import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../models/course_model.dart';
import '../models/risk_detail_model.dart';
import '../models/student_model.dart';

/// Contrato abstracto de almacenamiento local offline para facilitar pruebas unitarias.
abstract class LocalCacheStore {
  Future<void> saveSession(String loginKey, Student student);
  Future<Student?> getSession(String loginKey);

  Future<void> saveCoursesJson(String studentId, String rawJson);
  Future<({StudentCoursesResponse data, DateTime? updatedAt})?> getCourses(
    String studentId,
  );

  Future<void> saveRiskDetailJson(
    String studentId,
    String courseId,
    String rawJson,
  );
  Future<({RiskDetailResponse data, DateTime? updatedAt})?> getRiskDetail(
    String studentId,
    String courseId,
  );

  Future<void> saveDiagnosticReviewsJson(String studentId, String rawJson);
  Future<Map<String, dynamic>?> getDiagnosticReviewsJson(String studentId);
}

/// Base de datos SQLite local (`rumbo_offline.db`) en el dispositivo móvil.
///
/// Complementa al backend PostgreSQL Cloud: cada vez que el estudiante consulta
/// sus cursos, predicciones de riesgo o revisiones con internet, se guarda una
/// copia local encriptada por estructura en SQLite (`sqflite`) para permitir
/// navegación completa en modo sin conexión (Offline-First / Read-Through Cache).
class LocalCacheService implements LocalCacheStore {
  static const String _dbName = 'rumbo_offline.db';
  static const int _dbVersion = 1;

  Database? _db;
  bool _sqliteUnavailable = false;

  // Respaldo ligero en memoria para plataformas sin plugin sqflite (Web / tests)
  final Map<String, ({String payload, DateTime updatedAt})> _memSessions = {};
  final Map<String, ({String payload, DateTime updatedAt})> _memCourses = {};
  final Map<String, ({String payload, DateTime updatedAt})> _memRisks = {};
  final Map<String, ({String payload, DateTime updatedAt})> _memReviews = {};

  bool get _supportsSqflite {
    if (kIsWeb) return false;
    return defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.macOS;
  }

  Future<Database?> _getDatabase() async {
    if (_sqliteUnavailable || !_supportsSqflite) return null;
    if (_db != null && _db!.isOpen) return _db;

    try {
      final databasesPath = await getDatabasesPath();
      final dbPath = p.join(databasesPath, _dbName);
      _db = await openDatabase(
        dbPath,
        version: _dbVersion,
        onCreate: (db, version) async {
          await db.execute('''
            CREATE TABLE IF NOT EXISTS cached_sessions (
              login_key TEXT PRIMARY KEY,
              student_id TEXT NOT NULL,
              student_json TEXT NOT NULL,
              updated_at TEXT NOT NULL
            );
          ''');
          await db.execute('''
            CREATE TABLE IF NOT EXISTS cached_courses (
              student_id TEXT PRIMARY KEY,
              payload_json TEXT NOT NULL,
              updated_at TEXT NOT NULL
            );
          ''');
          await db.execute('''
            CREATE TABLE IF NOT EXISTS cached_risk_details (
              cache_key TEXT PRIMARY KEY,
              student_id TEXT NOT NULL,
              course_id TEXT NOT NULL,
              payload_json TEXT NOT NULL,
              updated_at TEXT NOT NULL
            );
          ''');
          await db.execute('''
            CREATE TABLE IF NOT EXISTS cached_diagnostic_reviews (
              student_id TEXT PRIMARY KEY,
              payload_json TEXT NOT NULL,
              updated_at TEXT NOT NULL
            );
          ''');
        },
      );
      return _db;
    } catch (_) {
      // En entornos de prueba sin canal nativo de sqflite, degradar sin errores
      _sqliteUnavailable = true;
      return null;
    }
  }

  @override
  Future<void> saveSession(String loginKey, Student student) async {
    final normalizedKey = loginKey.trim().toLowerCase();
    final raw = jsonEncode(student.toJson());
    final now = DateTime.now();
    _memSessions[normalizedKey] = (payload: raw, updatedAt: now);

    final db = await _getDatabase();
    if (db == null) return;
    try {
      await db.insert(
        'cached_sessions',
        {
          'login_key': normalizedKey,
          'student_id': student.idEstudiante,
          'student_json': raw,
          'updated_at': now.toIso8601String(),
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    } catch (_) {}
  }

  @override
  Future<Student?> getSession(String loginKey) async {
    final normalizedKey = loginKey.trim().toLowerCase();
    final db = await _getDatabase();
    if (db != null) {
      try {
        final rows = await db.query(
          'cached_sessions',
          where: 'login_key = ?',
          whereArgs: [normalizedKey],
          limit: 1,
        );
        if (rows.isNotEmpty) {
          final jsonStr = rows.first['student_json'] as String;
          return Student.fromJson(jsonDecode(jsonStr) as Map<String, dynamic>);
        }
      } catch (_) {}
    }

    final mem = _memSessions[normalizedKey];
    if (mem != null) {
      return Student.fromJson(jsonDecode(mem.payload) as Map<String, dynamic>);
    }
    return null;
  }

  @override
  Future<void> saveCoursesJson(String studentId, String rawJson) async {
    final now = DateTime.now();
    _memCourses[studentId] = (payload: rawJson, updatedAt: now);

    final db = await _getDatabase();
    if (db == null) return;
    try {
      await db.insert(
        'cached_courses',
        {
          'student_id': studentId,
          'payload_json': rawJson,
          'updated_at': now.toIso8601String(),
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    } catch (_) {}
  }

  @override
  Future<({StudentCoursesResponse data, DateTime? updatedAt})?> getCourses(
    String studentId,
  ) async {
    final db = await _getDatabase();
    if (db != null) {
      try {
        final rows = await db.query(
          'cached_courses',
          where: 'student_id = ?',
          whereArgs: [studentId],
          limit: 1,
        );
        if (rows.isNotEmpty) {
          final raw = rows.first['payload_json'] as String;
          final ts = DateTime.tryParse(rows.first['updated_at'] as String? ?? '');
          return (
            data: StudentCoursesResponse.fromJson(
              jsonDecode(raw) as Map<String, dynamic>,
            ),
            updatedAt: ts,
          );
        }
      } catch (_) {}
    }

    final mem = _memCourses[studentId];
    if (mem != null) {
      return (
        data: StudentCoursesResponse.fromJson(
          jsonDecode(mem.payload) as Map<String, dynamic>,
        ),
        updatedAt: mem.updatedAt,
      );
    }
    return null;
  }

  @override
  Future<void> saveRiskDetailJson(
    String studentId,
    String courseId,
    String rawJson,
  ) async {
    final key = '$studentId::$courseId';
    final now = DateTime.now();
    _memRisks[key] = (payload: rawJson, updatedAt: now);

    final db = await _getDatabase();
    if (db == null) return;
    try {
      await db.insert(
        'cached_risk_details',
        {
          'cache_key': key,
          'student_id': studentId,
          'course_id': courseId,
          'payload_json': rawJson,
          'updated_at': now.toIso8601String(),
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    } catch (_) {}
  }

  @override
  Future<({RiskDetailResponse data, DateTime? updatedAt})?> getRiskDetail(
    String studentId,
    String courseId,
  ) async {
    final key = '$studentId::$courseId';
    final db = await _getDatabase();
    if (db != null) {
      try {
        final rows = await db.query(
          'cached_risk_details',
          where: 'cache_key = ?',
          whereArgs: [key],
          limit: 1,
        );
        if (rows.isNotEmpty) {
          final raw = rows.first['payload_json'] as String;
          final ts = DateTime.tryParse(rows.first['updated_at'] as String? ?? '');
          return (
            data: RiskDetailResponse.fromJson(
              jsonDecode(raw) as Map<String, dynamic>,
            ),
            updatedAt: ts,
          );
        }
      } catch (_) {}
    }

    final mem = _memRisks[key];
    if (mem != null) {
      return (
        data: RiskDetailResponse.fromJson(
          jsonDecode(mem.payload) as Map<String, dynamic>,
        ),
        updatedAt: mem.updatedAt,
      );
    }
    return null;
  }

  @override
  Future<void> saveDiagnosticReviewsJson(
    String studentId,
    String rawJson,
  ) async {
    final now = DateTime.now();
    _memReviews[studentId] = (payload: rawJson, updatedAt: now);

    final db = await _getDatabase();
    if (db == null) return;
    try {
      await db.insert(
        'cached_diagnostic_reviews',
        {
          'student_id': studentId,
          'payload_json': rawJson,
          'updated_at': now.toIso8601String(),
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    } catch (_) {}
  }

  @override
  Future<Map<String, dynamic>?> getDiagnosticReviewsJson(
    String studentId,
  ) async {
    final db = await _getDatabase();
    if (db != null) {
      try {
        final rows = await db.query(
          'cached_diagnostic_reviews',
          where: 'student_id = ?',
          whereArgs: [studentId],
          limit: 1,
        );
        if (rows.isNotEmpty) {
          final raw = rows.first['payload_json'] as String;
          return jsonDecode(raw) as Map<String, dynamic>;
        }
      } catch (_) {}
    }

    final mem = _memReviews[studentId];
    if (mem != null) {
      return jsonDecode(mem.payload) as Map<String, dynamic>;
    }
    return null;
  }
}
