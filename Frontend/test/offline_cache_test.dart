import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rumbo_app/data/services/api_service.dart';
import 'package:rumbo_app/data/services/local_cache_service.dart';

void main() {
  group('Modo Offline con LocalCacheService', () {
    test('Guarda cursos online y los devuelve desde caché cuando falla la red', () async {
      bool isOnline = true;
      final cache = LocalCacheService();

      final mockClient = MockClient((request) async {
        if (!isOnline) {
          throw http.ClientException('Sin conexión a internet');
        }
        return http.Response(
          jsonEncode({
            'id_estudiante': 'EST-DAVID',
            'nombre_estudiante': 'David Quispe',
            'total_cursos': 1,
            'resumen_riesgo': {
              'bajo': 1,
              'moderado': 0,
              'critico': 0,
              'sin_estimacion': 0,
            },
            'cursos': [
              {
                'id_curso': 'CUR-101',
                'nombre_curso': 'Taller de Software Móvil',
                'codigo_curso': 'SW-907',
                'creditos': 4,
                'docente': 'Dr. Petrlik',
                'probabilidad_riesgo': 0.15,
                'porcentaje_riesgo': 15,
                'nivel_riesgo': 'BAJO',
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });

      final api = ApiService(
        client: mockClient,
        baseUrl: 'https://test.local',
        cacheStore: cache,
      );

      // 1. Consulta online -> guarda en caché
      final onlineResp = await api.getStudentCourses('EST-DAVID');
      expect(api.isOfflineMode, false);
      expect(onlineResp.cursos.length, 1);
      expect(onlineResp.cursos.first.nombreCurso, 'Taller de Software Móvil');

      // 2. Desconexión -> sirve la misma data real desde caché local
      isOnline = false;
      final offlineResp = await api.getStudentCourses('EST-DAVID');
      expect(api.isOfflineMode, true);
      expect(offlineResp.cursos.length, 1);
      expect(offlineResp.cursos.first.nombreCurso, 'Taller de Software Móvil');
    });

    test('Login restaura sesión offline ante caída de red pero rechaza 401', () async {
      int mode = 0; // 0 = 200 OK, 1 = network error, 2 = 401 Unauthorized
      final cache = LocalCacheService();

      final mockClient = MockClient((request) async {
        if (mode == 1) {
          throw http.ClientException('Sin conexión');
        }
        if (mode == 2) {
          return http.Response(
            jsonEncode({'detail': 'Credenciales inválidas'}),
            401,
          );
        }
        return http.Response(
          jsonEncode({
            'token': 'tok_123',
            'estudiante': {
              'id_estudiante': 'EST-DAVID',
              'nombre': 'David Quispe',
              'carrera': 'Ingeniería de Software',
              'ciclo': '9no ciclo',
              'email': 'david@unmsm.edu.pe',
            },
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });

      final api = ApiService(
        client: mockClient,
        baseUrl: 'https://test.local',
        cacheStore: cache,
      );

      // 1. Login online exitoso
      final onlineStudent = await api.login('david', 'pass123');
      expect(onlineStudent.idEstudiante, 'EST-DAVID');
      expect(api.isOfflineMode, false);

      // 2. Sin red -> restaura sesión cacheada
      mode = 1;
      final offlineStudent = await api.login('david', 'pass123');
      expect(offlineStudent.idEstudiante, 'EST-DAVID');
      expect(api.isOfflineMode, true);

      // 3. Con red pero clave incorrecta (401) -> debe fallar, no usar caché
      mode = 2;
      expect(
        () => api.login('david', 'clave_mala'),
        throwsA(isA<Exception>()),
      );
    });
  });
}
