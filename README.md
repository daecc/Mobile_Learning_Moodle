# Rumbo · Mobile Learning Moodle
> **Sistema Inteligente de Analítica Predictiva y Prevención del Riesgo Académico en Moodle**  
> *Facultad de Ingeniería de Sistemas e Informática (FISI) — Universidad Nacional Mayor de San Marcos (UNMSM)*  
> *Curso: Taller de Construcción de Software Móvil (9.° ciclo) — Docente: Dr. Iván Carlo Petrlik Azabache*

---

## 📋 Tabla de Contenidos
1. [Descripción General](#-descripción-general)
2. [Arquitectura Cloud y Estrategia de Datos Híbrida (PostgreSQL + Offline)](#-arquitectura-cloud-y-estrategia-de-datos-híbrida-postgresql--offline)
3. [Flujo de Datos Completo (Moodle ➔ FastAPI + Neon ➔ ML ➔ Flutter + sqflite)](#-flujo-de-datos-completo)
4. [Explicación Pantalla por Pantalla para la Demo](#-explicación-pantalla-por-pantalla-para-la-demo)
5. [Alineación con las Guías y Teoría del Curso (`Teoria_usar`)](#-alineación-con-las-guías-y-teoría-del-curso-teoria_usar)
6. [Estructura del Repositorio (MVVM + FastAPI)](#-estructura-del-repositorio)
7. [Base de Datos Relacional Cloud (`PostgreSQL` en Neon) y Caché Móvil (`sqflite`)](#-base-de-datos-relacional-cloud-postgresql-y-caché-móvil-sqflite)
8. [Modelo de Machine Learning y Explicabilidad XAI](#-modelo-de-machine-learning-y-explicabilidad-xai)
9. [Gamificación: Sistema de 6 Rangos adaptado a 14 Semanas](#-gamificación-sistema-de-6-rangos-adaptado-a-14-semanas)
10. [Despliegue, Stack Android y CI/CD con GitHub Actions](#-despliegue-stack-android-y-cicd-con-github-actions)
11. [Guía de Instalación y Ejecución Rápida](#-guía-de-instalación-y-ejecución-rápida)
12. [Preguntas Típicas del Jurado y Cómo Responder](#-preguntas-típicas-del-jurado-y-cómo-responder)

---

## 🎯 Descripción General

**RUMBO** (`pe.edu.unmsm.fisi.rumbo`, versión `1.0.0+1`) es una plataforma móvil orientada a la **retención estudiantil y autorregulación del aprendizaje** en la educación superior. Se conecta directamente al aula virtual **MoodleCloud** (`https://rumbo-fisi.moodlecloud.com`) para:
1. Extraer en tiempo real las **7 métricas conductuales y académicas** del estudiante (promedio, tendencia de notas, inactividad, tareas pendientes, margen de entrega, asistencia formal y presencia virtual).
2. Procesar estos indicadores mediante un modelo de **Machine Learning (`LogisticRegression` + `StandardScaler` con explicabilidad XAI)** para predecir oportunamente el riesgo de desaprobación o rezago.
3. Ofrecer al estudiante alertas tempranas, dashboards explicativos con gráficos visuales, un **Tutor IA contextual (Google Gemini + motor pedagógico offline)** y un sistema de gamificación de 6 rangos.
4. Garantizar **operación real en la nube (Render + PostgreSQL administrado en Neon)** y **funcionamiento offline en el dispositivo Android (`sqflite`)** cuando se pierde la conexión a internet.

---

## ☁️ Arquitectura Cloud y Estrategia de Datos Híbrida (PostgreSQL + Offline)

Alineado con la **Fase 1 (Nube mínima viable)** del documento [`Despliegue/Arquitectura_Cloud_RUMBO (4).pdf`](Despliegue/Arquitectura_Cloud_RUMBO%20(4).pdf), el sistema combina **persistencia centralizada en la nube** con **caché offline en el dispositivo móvil**:

| Capa | Tecnología | Ubicación | Rol en la Arquitectura |
| :--- | :--- | :--- | :--- |
| **Frontend Móvil** | Flutter `3.47.6` (Dart `3.13.5`) · Patrón MVVM + Provider | Android APK (`pe.edu.unmsm.fisi.rumbo`) | UI reactiva, consumo REST HTTPS y gestión offline. |
| **Backend Cloud** | Python `3.11.9` · FastAPI + Uvicorn + `Dockerfile` | **Render** (`https://mobile-learning-moodle-9u02.onrender.com`) | API REST, integración MoodleCloud, inferencia ML y Tutor IA. |
| **Base de Datos Principal** | **PostgreSQL Administrado** (`psycopg2`, SSL `require`) | **Neon Cloud** (`US West Oregon`) | Fuente única de verdad (6 tablas). Persiste ante reinicios del contenedor. |
| **Base de Datos Offline** | **SQLite local (`sqflite` · `rumbo_offline.db`)** | Memoria interna de cada celular Android | Caché de lectura (4 tablas) para consultar sesión, cursos, riesgo y revisiones sin internet. |
| **Preferencias Locales** | `SharedPreferences` (Laboratorio 06) | Dispositivo móvil | Persistencia inmediata del Modo Claro / Modo Oscuro (`app_theme_is_dark`). |
| **Respaldo Local / CI** | SQLite (`Backend/rumbo.db`, excluido de Git) | Entorno local sin `DATABASE_URL` y CI | Permite correr desarrollo local y pruebas CI sin tocar la BD de producción. |

> **Verificación en vivo del despliegue Cloud:**  
> `GET https://mobile-learning-moodle-9u02.onrender.com/health` → `{"status": "ok", "database": "postgresql"}`  
> Documentación interactiva OpenAPI/Swagger: `https://mobile-learning-moodle-9u02.onrender.com/docs`

> **Hoja de ruta evolutiva (Fases 2 y 3 en [`Despliegue/Arquitectura_Cloud_RUMBO (4).pdf`](Despliegue/Arquitectura_Cloud_RUMBO%20(4).pdf)):**  
> Desacople del login mediante cola de mensajería + worker asíncrono, autenticación JWT firmada, cifrado de tokens en reposo, Terraform (IaC) y observabilidad centralizada.

---

## 🧠 Flujo de Datos Completo

```mermaid
sequenceDiagram
    autonumber
    actor Estudiante as Estudiante (App Flutter)
    participant LocalDB as SQLite Local (sqflite)
    participant Backend as FastAPI en Render (Docker)
    participant Moodle as MoodleCloud LMS
    participant ML as Pipeline Scikit-Learn (LogReg + XAI)
    participant PG as PostgreSQL Cloud (Neon SSL)

    Estudiante->>Backend: 1. POST /api/auth/login (codigo, password)
    Backend->>Moodle: 2. /login/token.php (service: moodle_mobile_app)
    Moodle-->>Backend: 3. Token oficial y moodle_userid
    Backend->>Moodle: 4. Web Services en paralelo (cursos, tareas, entregas, notas)
    Moodle-->>Backend: 5. Telemetría académica real
    Backend->>ML: 6. StandardScaler + LogisticRegression.predict_proba()
    ML-->>Backend: 7. Probabilidad (0..1), Nivel (Bajo/Mod/Crítico) y Factores XAI
    Backend->>PG: 8. Persiste estudiantes, cursos, metricas y predicciones (SSL)
    Backend-->>Estudiante: 9. JSON tipado con perfil, cursos y semáforo de riesgo
    Estudiante->>LocalDB: 10. Guarda copia local en rumbo_offline.db (modo offline)
    Note over Estudiante,LocalDB: Si se activa Modo Avión, ApiService lee desde LocalDB<br/>y muestra el banner "Modo sin conexión (SQLite local)"
```

---

## 📱 Explicación Pantalla por Pantalla para la Demo

| Pantalla | Qué Mostrar | Concepto Clave a Mencionar |
| :--- | :--- | :--- |
| **1. Login (`LoginScreen`)** | Inicio de sesión real con cuenta MoodleCloud (y acceso `DEMO` para contingencia). | Autenticación oficial con Moodle Web Services + restauración de sesión offline ante caída de red (rechazando 401 si la clave es incorrecta). |
| **2. Asignaturas (`CoursesScreen`)** | Tarjeta resumen (crítico/moderado/seguro), lista ordenada por prioridad, *pull-to-refresh* y **prueba en Modo Avión** mostrando el banner amarillo **"Modo sin conexión (SQLite local)"**. | Heurística de Nielsen (Visibilidad del estado) + **Offline-First con `sqflite`**. |
| **3. Riesgo y Factores (`RiskScreen` & `FactorsScreen`)** | Tacómetro visual con margen de incertidumbre (ej. `78–91%`), alerta contextual, 7 métricas metacognitivas y 4 gráficos explicativos (días activos, notas, línea de tiempo de tareas y constancia). | **Heurística H6 de Nielsen** + **Inteligencia Artificial Explicable (XAI)**. |
| **4. Gamificación y Metacognición (`GamificationScreen` & `MetacognitiveScreen`)** | 6 rangos progresivos en 14 semanas, barra de XP permanente, avatar `TierAvatar` y 5 misiones semanales renovables. | Autorregulación metacognitiva basada en Mobile Learning. |
| **5. Tutor IA (`TutorScreen`) y Menú Lateral (`AppDrawer`)** | Chat contextual con **Google Gemini** (con respaldo pedagógico local offline) + Switch **Modo Oscuro / Modo Claro**. | Integración LLM con resiliencia offline + **Persistencia local con `SharedPreferences` (Lab 06)**. |

---

## 📚 Alineación con las Guías y Teoría del Curso (`Teoria_usar`)

| Sesión / Guía | Tema del Curso | Implementación en Rumbo | Ubicación en el Repositorio |
| :--- | :--- | :--- | :--- |
| **Sesión 3 PPTX** | Planificación Ágil Scrum | Historias de usuario, sprints y análisis de modelos del Grupo 5. | [`Docs/InformacionSobreLaApp/`](Docs/InformacionSobreLaApp/) |
| **Sesión 3 Lab** | Widgets, ListView, Tabs y Drawer | UI modular en Flutter, listas reactivas, `AppDrawer` y `LiquidGlassNavBar`. | [`Frontend/lib/views/widgets/`](Frontend/lib/views/widgets/) |
| **Sesión 4 Lab** | Consumo de API REST JSON (`http`) | Cliente HTTP tipado con deserialización `fromJson` y caché offline. | [`Frontend/lib/data/services/api_service.dart`](Frontend/lib/data/services/api_service.dart) |
| **Sesión 5 Lab** | Backend con **FastAPI** | Servidor ASGI con Uvicorn, routers REST, esquemas Pydantic v2 y Swagger `/docs`. | [`Backend/app/main.py`](Backend/app/main.py), [`Backend/app/routes/`](Backend/app/routes/) |
| **Sesión 6 Lab** | **SharedPreferences** (Persistencia Local) | Persistencia local de Modo Claro/Oscuro verificada con pruebas unitarias. | [`Frontend/lib/viewmodels/theme_viewmodel.dart`](Frontend/lib/viewmodels/theme_viewmodel.dart) |
| **Sesión 7 Lab** | IA y Despliegue Cloud | Modelo ML (`LogisticRegression`), Render + Neon PostgreSQL y `Dockerfile`. | [`Backend/app/services/ml_service.py`](Backend/app/services/ml_service.py), [`render.yaml`](render.yaml) |
| **Diseño Móvil PPTX** | Arquitectura MVVM, DI y **SQLite** | MVVM con Provider, 64 pruebas unitarias/widgets y SQLite local (`sqflite`) + PostgreSQL Cloud. | [`Frontend/lib/data/services/local_cache_service.dart`](Frontend/lib/data/services/local_cache_service.dart), [`Backend/app/database.py`](Backend/app/database.py) |
| **Unidad III · Despliegue PPTX** | Identidad, Versionado, Ambientes y **CI/CD** | `pe.edu.unmsm.fisi.rumbo` (`1.0.0+1`), `--dart-define`, GitHub Actions (3 jobs + artefacto APK) e informe de despliegue. | [`.github/workflows/ci.yml`](.github/workflows/ci.yml), [`Docs/Documentacion_Despliegue_MobileApp.docx`](Docs/Documentacion_Despliegue_MobileApp.docx) |

---

## 🏛 Estructura del Repositorio

### Frontend: Patrón MVVM + Caché Offline en Flutter
```text
Frontend/
├── android/app/build.gradle.kts          # applicationId: pe.edu.unmsm.fisi.rumbo · NDK 28.2
├── lib/
│   ├── core/
│   │   ├── constants/api_constants.dart  # URL inyectable vía --dart-define=RUMBO_API_URL
│   │   └── theme/app_theme.dart          # Tokens de diseño Light / Dark
│   ├── data/
│   │   ├── models/                       # DTOs inmutables (Student, Course, RiskDetail, Tier)
│   │   └── services/
│   │       ├── api_service.dart          # Cliente REST HTTPS + conmutación automática offline
│   │       ├── local_cache_service.dart  # Base de datos SQLite local (sqflite · rumbo_offline.db)
│   │       └── sync_coordinator.dart     # Coordinador global de refresco entre vistas
│   ├── viewmodels/                       # ChangeNotifier (Auth, Courses, Riesgo, Meta, Theme, Tutor)
│   └── views/                            # Screens + Widgets (LiquidGlassNavBar, AppDrawer, Charts)
└── test/                                 # 64 pruebas unitarias y de widgets (incluye offline_cache_test.dart)
```

### Backend: FastAPI, ML y Motor Dual PostgreSQL / SQLite
```text
Backend/
├── app/
│   ├── routes/                           # auth.py, cursos.py, predict.py, tutor.py
│   ├── services/                         # moodle_service.py, ml_service.py, data_service.py
│   ├── database.py                       # Adaptador dual PostgreSQL Cloud (psycopg2) / SQLite WAL
│   ├── models.py                         # Esquemas Pydantic v2
│   └── main.py                           # FastAPI + CORS + /health (reporta motor BD activo)
├── ml_models/                            # model.joblib, scaler.joblib, features.joblib
├── Dockerfile                            # Imagen Python 3.11-slim portable a Cloud Run / Azure / ECS
├── test_ci.py                            # Suite determinista de pruebas CI (6/6)
└── requirements.txt                      # Dependencias (fastapi, scikit-learn, psycopg2-binary, httpx...)
```

> 📄 **Documentación y Diagramas en el repositorio:**
> - Informe Técnico de Despliegue (Word): [`Docs/Documentacion_Despliegue_MobileApp.docx`](Docs/Documentacion_Despliegue_MobileApp.docx)
> - Arquitectura Cloud Objetivo (PDF): [`Despliegue/Arquitectura_Cloud_RUMBO (4).pdf`](Despliegue/Arquitectura_Cloud_RUMBO%20(4).pdf)
> - Guión de Exposición: [`Docs/Guion_Exposicion_Despliegue.md`](Docs/Guion_Exposicion_Despliegue.md)
> - Diagramas de Arquitectura, Multicapa C4 y ER: [`Docs/ARQUITECTURA_DE_LA_APP.md`](Docs/ARQUITECTURA_DE_LA_APP.md), [`Docs/DIAGRAMA_MULTICAPA_BACKEND.md`](Docs/DIAGRAMA_MULTICAPA_BACKEND.md), [`Docs/DIAGRAMA_BASE_DE_DATOS.md`](Docs/DIAGRAMA_BASE_DE_DATOS.md)

---

## 🗄 Base de Datos Relacional Cloud (`PostgreSQL`) y Caché Móvil (`sqflite`)

### 1. Base de Datos Principal en la Nube (PostgreSQL en Neon)
Configurada en [`Backend/app/database.py`](Backend/app/database.py) mediante `DATABASE_URL` con SSL y claves foráneas compuestas con borrado en cascada (`ON DELETE CASCADE`). Consta de **6 tablas**:
1. **`estudiantes`**: Perfil universitario, `username` único de Moodle y token Web Service.
2. **`cursos`**: Asignaturas matriculadas con clave primaria compuesta `(id_curso, id_estudiante)`.
3. **`metricas`**: Telemetría de 7 variables extraída de Moodle (inactividad, tareas, promedio, slope, margen de entrega, asistencia formal y virtual).
4. **`predicciones`**: Resultado ML (probabilidad, porcentaje, nivel de riesgo, rango H6 y `factores_json`).
5. **`historial_accesos`**: Marcas de tiempo UNIX para validar días activos semanales.
6. **`revisiones_diagnostico`**: Registro semanal (`semana_lunes`) para el logro *Estratega del Aprendizaje*.

### 2. Caché Local en Android (`sqflite` · `rumbo_offline.db`)
Implementado en [`Frontend/lib/data/services/local_cache_service.dart`](Frontend/lib/data/services/local_cache_service.dart) con **4 tablas locales**:
- `cached_sessions`, `cached_courses`, `cached_risk_details` y `cached_diagnostic_reviews`.
- Cada petición exitosa en línea actualiza la copia local; ante pérdida de red o **Modo Avión**, [`ApiService`](Frontend/lib/data/services/api_service.dart) entrega los datos reales almacenados en el teléfono y activa el banner visual **"Modo sin conexión (SQLite local)"**.

---

## 🤖 Modelo de Machine Learning y Explicabilidad XAI

- **Algoritmo seleccionado:** `LogisticRegression` (`C=1.0`, `max_iter=1000`) + `StandardScaler` sobre **7 variables operativas** extraíbles directamente desde MoodleCloud (ver entrenamiento en [`Entrenamiento/MobileLearning/train_model.py`](Entrenamiento/MobileLearning/train_model.py) y comparativa de modelos en [`Docs/graficas_ml/`](Docs/graficas_ml/)).
- **Bandas de decisión oficiales ([`ml_service.py`](Backend/app/services/ml_service.py)):**
  - 🟢 **BAJO (`0% – 30%`):** Ritmo de estudio estable y seguro.
  - 🟡 **MODERADO (`31% – 60%`):** Señales tempranas de rezago que conviene atender.
  - 🔴 **CRÍTICO (`61% – 100%`):** Alta probabilidad de desaprobación; activa plan correctivo inmediato.
- **Explicabilidad (XAI):** Combina los coeficientes ponderados ($\beta$) del modelo lineal con descomposición transparente de factores conductuales (factores que aumentan el riesgo vs. factores que juegan a favor) y margen de confianza visual (**Heurística H6 de Nielsen**).

---

## 🎮 Gamificación: Sistema de 6 Rangos adaptado a 14 Semanas

| Rango | Título | XP Acumulado | Distintivo |
| :---: | :--- | :---: | :--- |
| **1** | 🥉 **Novato del Aula** | 0 – 349 XP | Borde gris pizarra |
| **2** | 🥈 **Aprendiz Constante** | 350 – 799 XP | Borde azul cielo |
| **3** | 🥇 **Explorador Académico** | 800 – 1,399 XP | Borde esmeralda |
| **4** | 💎 **Estratega Digital** | 1,400 – 2,099 XP | Borde violeta real |
| **5** | 👑 **Maestro del Aprendizaje** | 2,100 – 2,899 XP | Borde dorado ambarino |
| **6** | 🌌 **Erudito Legendario** | 2,900+ XP | Borde gradiente arcoíris |

- El **XP acumulado nunca se borra** durante el ciclo; las **5 misiones semanales** (*Constancia Semanal*, *Estratega del Aprendizaje*, *As de los Cuestionarios*, *Mente Inquisitiva*, *Entrega Impecable*) se renuevan cada lunes.

---

## 🚀 Despliegue, Stack Android y CI/CD con GitHub Actions

### Stack de Compilación Fijado (Reproducible)
- **Flutter:** `3.47.6` (`Dart 3.13.5`) · **JDK:** `21 LTS` · **Gradle:** `8.14` · **AGP:** `8.11.1` · **Kotlin:** `2.2.20` · **Android SDK:** API `35` (Android 15) · **NDK:** `28.2.13676358`.
- **Identificador y versión:** `pe.edu.unmsm.fisi.rumbo` · `1.0.0+1`.
- **Optimizaciones Release (`flutter build apk --release`):** Compilación AOT a código nativo ARM, Tree-Shaking de íconos (>99 % de reducción) y compactación R8/ProGuard.

### Pipeline CI/CD ([`.github/workflows/ci.yml`](.github/workflows/ci.yml))
Se ejecuta automáticamente en cada `push` y `pull_request`:
1. **`backend-ci`:** Python `3.11` → `pip install -r requirements.txt` → `python test_ci.py` (**6/6 pruebas aprobadas**).
2. **`flutter-ci`:** Flutter `3.47.6` → `flutter pub get` → `flutter analyze` (**0 errores**) → `flutter test` (**64/64 pruebas aprobadas**).
3. **`android-build`:** JDK `21` + Flutter `3.47.6` → `flutter build apk --release --dart-define=RUMBO_API_URL=https://mobile-learning-moodle-9u02.onrender.com` → publica el artefacto descargable **`rumbo-app-release-apk`**.
4. **Render CD:** Despliega automáticamente la rama `main` validando `/health` contra PostgreSQL en Neon.

---

## 💻 Guía de Instalación y Ejecución Rápida

### 1. Levantar el Backend localmente (FastAPI)
```bash
cd Backend
python -m venv venv
.\venv\Scripts\activate          # En Linux/macOS: source venv/bin/activate
pip install -r requirements.txt
# Opcional: copia Backend/.env.example a Backend/.env si deseas conectar a PostgreSQL/Gemini
uvicorn app.main:app --reload --port 8000
```

### 2. Levantar el Frontend o Compilar APK (Flutter)
```bash
cd Frontend
flutter pub get

# Apuntar al backend desplegado en Render (por defecto)
flutter run

# O apuntar al backend local en emulador Android
flutter run --dart-define=RUMBO_API_URL=http://10.0.2.2:8000

# Compilar APK de producción
flutter build apk --release --dart-define=RUMBO_API_URL=https://mobile-learning-moodle-9u02.onrender.com
```

### 3. Ejecutar las Pruebas Automatizadas
```bash
# Backend (suite CI sin dependencias externas):
cd Backend && python test_ci.py          # 6/6 pruebas aprobadas

# Frontend:
cd Frontend && flutter analyze           # No issues found!
cd Frontend && flutter test              # 64/64 All tests passed!
```

> **Acceso de pruebas:** La aplicación soporta autenticación real con cuentas estudiantiles registradas en `https://rumbo-fisi.moodlecloud.com` y un modo de contingencia offline ingresando usuario **`DEMO`**.

---

## ❓ Preguntas Típicas del Jurado y Cómo Responder

1. **«¿Por qué tienen PostgreSQL en la nube Y SQLite en el celular?»**  
   *PostgreSQL administrado en Neon es la fuente única de verdad centralizada y persistente para todos los estudiantes (resolviendo el disco efímero de Render). SQLite (`sqflite`) en el celular cumple otro rol: caché local de solo el usuario activo para que la app funcione en Modo Avión sin caerse.*
2. **«¿Cómo aseguran que no se rompa nada antes de desplegar?»**  
   *Con el pipeline CI/CD en GitHub Actions (`.github/workflows/ci.yml`), que bloquea la compilación del APK si falla cualquiera de las 6 pruebas del backend, el análisis estático (`flutter analyze`) o las 64 pruebas de Flutter.*
3. **«¿Por qué MVVM en Flutter y FastAPI en el backend?»**  
   *MVVM con `Provider` desacopla las vistas de la red y del caché `sqflite`, permitiendo inyectar mocks en 64 pruebas unitarias/widgets. FastAPI ofrece validación Pydantic v2, Swagger automático en `/docs` y alto rendimiento ASGI.*
4. **«¿Dónde evidencian `SharedPreferences` del Laboratorio 06?»**  
   *En [`ThemeViewModel`](Frontend/lib/viewmodels/theme_viewmodel.dart), persistiendo `app_theme_is_dark` para recordar el Modo Claro/Oscuro al instante al reiniciar la app, cubierto por [`theme_viewmodel_test.dart`](Frontend/test/theme_viewmodel_test.dart).*
5. **«¿Qué falta para llevarlo a Google Play o iOS?»**  
   *Para Play Store: generar un AAB (`flutter build appbundle --release`) firmado con Keystore de carga y Play App Signing. Para iOS: compilar el mismo código Dart/sqflite en un runner `macos-latest` con Xcode y cuenta Apple Developer (`.ipa`).*
