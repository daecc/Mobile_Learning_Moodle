# 🎤 Guión de Exposición – Despliegue, Arquitectura Cloud y Modo Offline
**Proyecto:** RUMBO – Mobile Learning Moodle (UNMSM – FISI, 9.° ciclo)  
**Tiempo estimado:** 8–10 minutos  

---

## 1. INTRODUCCIÓN (1 min)
> *"Buenos días/tardes profesor y compañeros. Voy a exponer la arquitectura cloud, el modo sin conexión y el despliegue con integración continua (CI/CD) de nuestra aplicación móvil **RUMBO**, integrada con MoodleCloud y un modelo de Machine Learning para la predicción temprana del riesgo académico."*

---

## 2. ARQUITECTURA CLOUD + ESTRATEGIA OFFLINE HÍBRIDA (2 min)
> *"Evolucionamos el proyecto a una arquitectura Cloud real (Fase 1 de nuestra hoja de ruta) combinada con soporte offline en el celular:"*

1. **En la Nube (Backend + PostgreSQL administrado):**
   - *"El backend FastAPI corre en **Render** con un `Dockerfile` reproducible y se conecta vía SSL a una base de datos **PostgreSQL administrada en Neon** con nuestras 6 tablas relacionales."*
   - *"Esto resuelve el problema del disco efímero: aunque el contenedor se reinicie o escale, los datos persisten en PostgreSQL. Además, podemos verificarlo en vivo entrando a `/health`, que responde `{"status": "ok", "database": "postgresql"}`, y auditar las tablas en Neon o pgAdmin 4."*
2. **En el Celular (SQLite local con `sqflite` para Modo Offline):**
   - *"Aquí es clave diferenciar las dos bases de datos: **PostgreSQL en la nube** es la fuente única de verdad para todos los usuarios; mientras que cada celular tiene una mini base **SQLite local (`sqflite`)** que guarda la última copia real de los cursos, riesgos y sesión del estudiante."*
   - *"Si el alumno pierde internet o activa **Modo Avión**, la app no se cae: lee desde SQLite local y muestra un banner de **Modo sin conexión (SQLite local)**. Al volver la red, se resincroniza con la nube."*
   - *"Además, seguimos usando `SharedPreferences` (Laboratorio 06) para recordar el Modo Claro/Oscuro al instante."*

---

## 3. IDENTIDAD, AMBIENTES Y COMPILACIÓN ANDROID (2 min)
> *"Siguiendo los requisitos de despliegue móvil de la Unidad III:"*
- **Identidad y versión trazable:** *"Cambiamos el paquete por defecto a un identificador institucional propio: `pe.edu.unmsm.fisi.rumbo`, versión `1.0.0+1`."*
- **Stack fijado:** *"Flutter/Dart 3.9, JDK 21 LTS, Gradle 8.14, AGP 8.11.1, Kotlin 2.2.20 y Android SDK API 35."*
- **Ambientes:** *"Inyectamos la URL del backend con `--dart-define=RUMBO_API_URL=...`, separando entorno local (`10.0.2.2:8000` + `DEMO`) del entorno Cloud en Render + Neon."*
- **Optimizaciones del APK (`flutter build apk --release`):** *"Compilación AOT a código nativo ARM, Tree-Shaking de íconos (>99 % de reducción) y compactación R8/ProGuard."*

---

## 4. CI/CD CON GITHUB ACTIONS (2 min)
> *"Implementamos un pipeline completo en `.github/workflows/ci.yml` que se dispara automáticamente en cada `push` y `pull request`:"*
1. **`backend-ci`:** *"Prepara Python 3.11, instala dependencias y ejecuta 6 pruebas automatizadas de API, ML y BD."*
2. **`flutter-ci`:** *"Ejecuta `flutter pub get`, `flutter analyze` (0 errores) y `flutter test` (64/64 pruebas unitarias y de widgets, incluyendo pruebas del caché offline)."*
3. **`android-build`:** *"Solo si ambos jobs anteriores pasan en verde, configura JDK 21, compila el APK release apuntando a Render y lo publica como artefacto descargable (`rumbo-app-release-apk`) trazable al commit."*
4. **Render CD:** *"En paralelo, Render despliega automáticamente los cambios de la rama `main` verificando `/health`."*

---

## 5. VALIDACIÓN QA Y DECISIÓN DE LIBERACIÓN (1.5 min)
> *"Probamos el APK en un dispositivo Android físico: instalación limpia, login real contra MoodleCloud (mostrando los registros apareciendo en Neon PostgreSQL), detalle de riesgo/factores, prueba en **Modo Avión** comprobando el banner offline, cambio de tema y Tutor IA."*
> *"Con los 3 jobs de GitHub Actions en verde, `/health` en PostgreSQL operativo y las pruebas funcionales aprobadas, nuestra **decisión formal de liberación** es **APROBADO para entorno de pruebas / distribución interna**."*

---

## 💡 RESPUESTAS RÁPIDAS ANTE PREGUNTAS DEL PROFESOR

| Pregunta | Respuesta sólida |
| :--- | :--- |
| **¿Por qué usan PostgreSQL en la nube Y SQLite en el celular?** | *"PostgreSQL en Neon es la fuente central de verdad persistente para todos los usuarios; SQLite (`sqflite`) en el celular funciona solo como caché local de lectura para que la app siga operativa sin internet (Offline-First)."* |
| **¿Qué falta para llegar a producción masiva (Google Play)?** | *"Firmar un AAB (`flutter build appbundle`) con Keystore de carga en Play App Signing, y aplicar las Fases 2 y 3 de nuestro documento Cloud: autenticación JWT firmada y cola/worker asíncrono para desacoplar la sincronización de Moodle."* |
| **¿Cómo sería para iOS?** | *"El código Dart y `sqflite` son 100 % compatibles con iOS; solo se requeriría un runner `macos-latest` con Xcode y cuenta Apple Developer para firmar y generar el `.ipa`."* |
