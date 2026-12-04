import os
import sqlite3
import logging
from pathlib import Path
from typing import Any, Optional

logger = logging.getLogger("database")

BASE_DIR = Path(__file__).resolve().parent.parent
DB_PATH = BASE_DIR / "rumbo.db"


def _load_database_url() -> str:
    """Lee DATABASE_URL desde variables de entorno o desde Backend/.env."""
    url = os.getenv("DATABASE_URL", "").strip()
    if not url:
        env_file = BASE_DIR / ".env"
        if env_file.exists():
            for line in env_file.read_text(encoding="utf-8").splitlines():
                stripped = line.strip()
                if stripped.startswith("DATABASE_URL="):
                    url = stripped.split("=", 1)[1].strip().strip("'\"")
                    break
    if url.startswith("postgres://"):
        url = "postgresql://" + url[len("postgres://"):]
    return url


DATABASE_URL = _load_database_url()
USE_POSTGRES = DATABASE_URL.startswith("postgresql://")
DB_ENGINE = "postgresql" if USE_POSTGRES else "sqlite"

if USE_POSTGRES:
    import psycopg2
    import psycopg2.extras


class _PgCursorWrapper:
    """Adapta placeholders '?' de SQLite a '%s' de PostgreSQL de forma transparente."""

    def __init__(self, pg_cursor: Any):
        self._cur = pg_cursor

    def execute(self, query: str, params: Any = None):
        pg_query = query.replace("?", "%s")
        if params is not None:
            return self._cur.execute(pg_query, params)
        return self._cur.execute(pg_query)

    def executemany(self, query: str, seq_of_params: Any):
        pg_query = query.replace("?", "%s")
        return self._cur.executemany(pg_query, seq_of_params)

    def fetchone(self):
        return self._cur.fetchone()

    def fetchall(self):
        return self._cur.fetchall()

    def close(self):
        return self._cur.close()

    def __getattr__(self, name: str):
        return getattr(self._cur, name)


class _PgConnectionWrapper:
    """Envuelve una conexión psycopg2 exponiendo la misma interfaz que sqlite3.Connection."""

    def __init__(self, pg_conn: Any):
        self._conn = pg_conn

    def cursor(self) -> _PgCursorWrapper:
        return _PgCursorWrapper(
            self._conn.cursor(cursor_factory=psycopg2.extras.DictCursor)
        )

    def execute(self, query: str, params: Any = None) -> _PgCursorWrapper:
        cur = self.cursor()
        cur.execute(query, params)
        return cur

    def commit(self):
        return self._conn.commit()

    def rollback(self):
        return self._conn.rollback()

    def close(self):
        return self._conn.close()

    def __getattr__(self, name: str):
        return getattr(self._conn, name)


def get_db_connection():
    """
    Retorna una conexión a PostgreSQL Cloud si DATABASE_URL está configurado;
    de lo contrario usa SQLite local (rumbo.db) como respaldo de desarrollo.
    """
    if USE_POSTGRES:
        conn = psycopg2.connect(DATABASE_URL)
        return _PgConnectionWrapper(conn)

    conn = sqlite3.connect(DB_PATH, timeout=20.0)
    conn.row_factory = sqlite3.Row
    conn.execute("PRAGMA journal_mode=WAL;")
    conn.execute("PRAGMA foreign_keys=ON;")
    return conn


def init_db():
    conn = get_db_connection()
    cursor = conn.cursor()

    pk_auto = "SERIAL PRIMARY KEY" if USE_POSTGRES else "INTEGER PRIMARY KEY AUTOINCREMENT"
    real_type = "DOUBLE PRECISION" if USE_POSTGRES else "REAL"

    try:
        # 1. Tabla Estudiantes
        cursor.execute("""
        CREATE TABLE IF NOT EXISTS estudiantes (
            id_estudiante TEXT PRIMARY KEY,
            username TEXT UNIQUE,
            nombre TEXT NOT NULL,
            correo TEXT,
            carrera TEXT DEFAULT 'Ingeniería de Sistemas',
            ciclo TEXT DEFAULT 'Pregrado',
            token_moodle TEXT,
            moodle_userid INTEGER,
            last_login TIMESTAMP DEFAULT CURRENT_TIMESTAMP
        );
        """)

        # 2. Tabla Cursos
        cursor.execute("""
        CREATE TABLE IF NOT EXISTS cursos (
            id_curso TEXT NOT NULL,
            moodle_id INTEGER,
            nombre TEXT NOT NULL,
            codigo TEXT,
            docente TEXT,
            creditos INTEGER DEFAULT 3,
            id_estudiante TEXT NOT NULL,
            fecha_estimacion TEXT,
            PRIMARY KEY (id_curso, id_estudiante),
            FOREIGN KEY (id_estudiante) REFERENCES estudiantes(id_estudiante) ON DELETE CASCADE
        );
        """)

        # 3. Tabla Metricas de Actividad (extraídas de Moodle)
        cursor.execute(f"""
        CREATE TABLE IF NOT EXISTS metricas (
            id {pk_auto},
            id_curso TEXT NOT NULL,
            id_estudiante TEXT NOT NULL,
            dias_inactividad INTEGER DEFAULT 0,
            tareas_totales INTEGER DEFAULT 0,
            tareas_pendientes INTEGER DEFAULT 0,
            promedio_quizzes {real_type} DEFAULT 0.0,
            accesos_esta_semana INTEGER DEFAULT 1,
            promedio_historico {real_type} DEFAULT 12.0,
            tendencia_calificaciones {real_type} DEFAULT 0.0,
            margen_entrega_horas {real_type} DEFAULT 24.0,
            asistencia_formal {real_type} DEFAULT 0.85,
            asistencia_virtual {real_type} DEFAULT 0.75,
            fecha_corte TEXT,
            FOREIGN KEY (id_curso, id_estudiante) REFERENCES cursos(id_curso, id_estudiante) ON DELETE CASCADE,
            FOREIGN KEY (id_estudiante) REFERENCES estudiantes(id_estudiante) ON DELETE CASCADE
        );
        """)

        # Migración no destructiva de columnas para bases de datos existentes
        nuevas_columnas = [
            ("tendencia_calificaciones", f"{real_type} DEFAULT 0.0"),
            ("margen_entrega_horas", f"{real_type} DEFAULT 24.0"),
            ("asistencia_formal", f"{real_type} DEFAULT 0.85"),
            ("asistencia_virtual", f"{real_type} DEFAULT 0.75"),
        ]
        if USE_POSTGRES:
            for col_name, col_type in nuevas_columnas:
                cursor.execute(
                    f"ALTER TABLE metricas ADD COLUMN IF NOT EXISTS {col_name} {col_type};"
                )
        else:
            cursor.execute("PRAGMA table_info(metricas);")
            existing_cols = [row[1] for row in cursor.fetchall()]
            for col_name, col_type in nuevas_columnas:
                if col_name not in existing_cols:
                    cursor.execute(f"ALTER TABLE metricas ADD COLUMN {col_name} {col_type};")

        # 4. Tabla Predicciones de Riesgo (calculadas por la IA)
        cursor.execute(f"""
        CREATE TABLE IF NOT EXISTS predicciones (
            id {pk_auto},
            id_curso TEXT NOT NULL,
            id_estudiante TEXT NOT NULL,
            probabilidad {real_type} NOT NULL,
            porcentaje INTEGER NOT NULL,
            nivel_riesgo TEXT NOT NULL,
            rango_min INTEGER DEFAULT 0,
            rango_max INTEGER DEFAULT 0,
            alerta_titulo TEXT,
            alerta_mensaje TEXT,
            accion_recomendada TEXT,
            paso_titulo TEXT,
            paso_subtitulo TEXT,
            paso_tipo TEXT,
            is_sin_estimacion INTEGER DEFAULT 0,
            factores_json TEXT,
            updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
            FOREIGN KEY (id_curso, id_estudiante) REFERENCES cursos(id_curso, id_estudiante) ON DELETE CASCADE,
            FOREIGN KEY (id_estudiante) REFERENCES estudiantes(id_estudiante) ON DELETE CASCADE
        );
        """)

        # 5. Tabla Historial de Accesos por curso
        cursor.execute(f"""
        CREATE TABLE IF NOT EXISTS historial_accesos (
            id {pk_auto},
            id_estudiante TEXT NOT NULL,
            id_curso TEXT NOT NULL,
            timestamp BIGINT NOT NULL,
            UNIQUE(id_estudiante, id_curso, timestamp)
        );
        """)

        # 6. Tabla Revisiones de Diagnóstico Metacognitivo ("Estratega del Aprendizaje")
        cursor.execute(f"""
        CREATE TABLE IF NOT EXISTS revisiones_diagnostico (
            id {pk_auto},
            id_estudiante TEXT NOT NULL,
            id_curso TEXT NOT NULL,
            semana_lunes TEXT NOT NULL,
            created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
            UNIQUE(id_estudiante, id_curso, semana_lunes)
        );
        """)

        # 7. Tablas del Módulo de Exámenes
        cursor.execute(f"""
        CREATE TABLE IF NOT EXISTS examenes (
            id {pk_auto},
            id_curso TEXT NOT NULL,
            titulo TEXT NOT NULL,
            descripcion TEXT DEFAULT '',
            tiempo_limite_min INTEGER DEFAULT 30,
            publicado INTEGER DEFAULT 1,
            creado_por TEXT DEFAULT 'Docente',
            created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
        );
        """)

        cursor.execute(f"""
        CREATE TABLE IF NOT EXISTS examen_preguntas (
            id {pk_auto},
            id_examen INTEGER NOT NULL,
            orden INTEGER DEFAULT 1,
            enunciado TEXT NOT NULL,
            tipo TEXT NOT NULL,
            puntaje REAL DEFAULT 1.0,
            opciones_json TEXT DEFAULT '[]',
            respuesta_correcta TEXT DEFAULT '',
            FOREIGN KEY (id_examen) REFERENCES examenes(id) ON DELETE CASCADE
        );
        """)

        cursor.execute(f"""
        CREATE TABLE IF NOT EXISTS examen_intentos (
            id {pk_auto},
            id_examen INTEGER NOT NULL,
            id_estudiante TEXT NOT NULL,
            id_curso TEXT NOT NULL,
            estado TEXT NOT NULL,
            nota_obtenida REAL DEFAULT 0.0,
            nota_maxima REAL DEFAULT 0.0,
            aciertos INTEGER DEFAULT 0,
            errores INTEGER DEFAULT 0,
            pendientes INTEGER DEFAULT 0,
            tiempo_empleado_seg INTEGER DEFAULT 0,
            fecha_envio TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
            FOREIGN KEY (id_examen) REFERENCES examenes(id) ON DELETE CASCADE
        );
        """)

        cursor.execute(f"""
        CREATE TABLE IF NOT EXISTS examen_respuestas (
            id {pk_auto},
            id_intento INTEGER NOT NULL,
            id_pregunta INTEGER NOT NULL,
            respuesta_estudiante TEXT DEFAULT '',
            archivo_nombre TEXT DEFAULT '',
            archivo_ruta TEXT DEFAULT '',
            es_correcta INTEGER,
            puntaje_obtenido REAL DEFAULT 0.0,
            comentario_docente TEXT DEFAULT '',
            FOREIGN KEY (id_intento) REFERENCES examen_intentos(id) ON DELETE CASCADE,
            FOREIGN KEY (id_pregunta) REFERENCES examen_preguntas(id) ON DELETE CASCADE
        );
        """)

        conn.commit()
        logger.info(f"Base de datos inicializada correctamente usando motor: {DB_ENGINE}")
    finally:
        conn.close()


# Inicializar al importar
init_db()
