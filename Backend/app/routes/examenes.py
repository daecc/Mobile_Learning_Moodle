import json
import uuid
import requests
from pathlib import Path
from typing import List, Optional
from fastapi import APIRouter, HTTPException, UploadFile, File, Query
from fastapi.responses import FileResponse
from pydantic import BaseModel
from app.database import get_db_connection, USE_POSTGRES
from app.services.moodle_service import MOODLE_BASE_URL, BROWSER_HEADERS

router = APIRouter(prefix="/api/examenes", tags=["Exámenes"])

UPLOAD_DIR = Path(__file__).resolve().parent.parent.parent / "uploads" / "examenes"
UPLOAD_DIR.mkdir(parents=True, exist_ok=True)


# --- Modelos Pydantic ---

class PreguntaCreate(BaseModel):
    enunciado: str
    tipo: str  # 'alternativas' | 'archivo'
    puntaje: float = 1.0
    opciones: List[str] = []
    respuesta_correcta: str = ""


class ExamenCreate(BaseModel):
    id_curso: str
    titulo: str
    descripcion: str = ""
    tiempo_limite_min: int = 30
    publicado: bool = True
    creado_por: str = "Docente"
    preguntas: List[PreguntaCreate]


class RespuestaEstudianteInput(BaseModel):
    id_pregunta: int
    respuesta_estudiante: str = ""
    archivo_nombre: str = ""
    archivo_ruta: str = ""


class ExamenSubmitRequest(BaseModel):
    id_estudiante: str
    tiempo_empleado_seg: int = 0
    respuestas: List[RespuestaEstudianteInput]


class CalificarRespuestaRequest(BaseModel):
    es_correcta: bool
    puntaje_obtenido: float
    comentario_docente: str = ""


def _insert_and_get_id(cur, query: str, params: tuple) -> int:
    if USE_POSTGRES:
        cur.execute(query + " RETURNING id;", params)
        row = cur.fetchone()
        return row["id"] if isinstance(row, dict) else row[0]
    else:
        cur.execute(query + ";", params)
        return cur.lastrowid


def _normalizar_id_curso(cur, id_curso: str) -> str:
    """Convierte el ID numérico de Moodle (ej. '11') al ID interno de la tabla cursos (ej. 'CUR-Curso202W0904')."""
    id_curso = (id_curso or "").strip()
    if id_curso.isdigit():
        cur.execute("SELECT id_curso FROM cursos WHERE moodle_id = ? LIMIT 1;", (int(id_curso),))
        row = cur.fetchone()
        if row:
            return row["id_curso"]
        return f"CUR-{id_curso}"
    return id_curso



class DocenteLoginRequest(BaseModel):
    username: str
    password: str


# ==========================================
# ENDPOINTS PARA PANEL WEB (DOCENTE)
# ==========================================

@router.post("/docente/login")
def login_docente(payload: DocenteLoginRequest):
    """Autentica al docente contra Moodle y verifica que tenga rol de profesor/admin."""
    username = payload.username.strip()
    password = payload.password.strip()
    if not username or not password:
        raise HTTPException(status_code=400, detail="Ingresa tu usuario y contraseña de Moodle.")

    # 1. Obtener token en Moodle
    try:
        token_res = requests.post(
            f"{MOODLE_BASE_URL}/login/token.php",
            data={
                "username": username,
                "password": password,
                "service": "moodle_mobile_app",
            },
            headers=BROWSER_HEADERS,
            timeout=15,
        )
        token_data = token_res.json()
    except Exception as e:
        raise HTTPException(status_code=502, detail=f"Error conectando con Moodle: {e}")

    if "token" not in token_data:
        raise HTTPException(
            status_code=401,
            detail=token_data.get("error", "Credenciales de Moodle incorrectas."),
        )

    token = token_data["token"]
    ws_url = f"{MOODLE_BASE_URL}/webservice/rest/server.php"

    # 2. Obtener info del usuario en Moodle
    site_info = requests.get(
        ws_url,
        params={
            "wstoken": token,
            "wsfunction": "core_webservice_get_site_info",
            "moodlewsrestformat": "json",
        },
        headers=BROWSER_HEADERS,
        timeout=15,
    ).json()

    userid = site_info.get("userid")
    fullname = site_info.get("fullname", username)
    is_admin = bool(site_info.get("userissiteadmin", False))

    # 3. Obtener cursos del usuario
    courses = requests.get(
        ws_url,
        params={
            "wstoken": token,
            "wsfunction": "core_enrol_get_users_courses",
            "moodlewsrestformat": "json",
            "userid": userid,
        },
        headers=BROWSER_HEADERS,
        timeout=15,
    ).json()

    if not isinstance(courses, list):
        courses = []

    # 4. Filtrar solo los cursos donde tiene rol de docente (editingteacher, teacher, manager) o es admin
    cursos_dictados = []
    teacher_roles = {"editingteacher", "teacher", "manager", "coursecreator"}

    for c in courses:
        cid = c.get("id")
        if not cid:
            continue
        es_docente_curso = is_admin
        if not es_docente_curso:
            try:
                enrolled = requests.get(
                    ws_url,
                    params={
                        "wstoken": token,
                        "wsfunction": "core_enrol_get_enrolled_users",
                        "moodlewsrestformat": "json",
                        "courseid": cid,
                    },
                    timeout=15,
                ).json()
                if isinstance(enrolled, list):
                    for u in enrolled:
                        if u.get("id") == userid:
                            roles = {r.get("shortname", "") for r in u.get("roles", [])}
                            if roles & teacher_roles:
                                es_docente_curso = True
                            break
            except Exception:
                pass

        if es_docente_curso:
            # Mismo formato que moodle_service (tabla cursos) para que coincida con la matrícula
            c_idnumber = (c.get("idnumber") or "").strip()
            internal_id = f"CUR-{c_idnumber}" if c_idnumber else f"CUR-{cid}"
            cursos_dictados.append({
                "id_curso": internal_id,
                "nombre": c.get("fullname", f"Curso {cid}"),
                "codigo": c.get("shortname", ""),
            })

    if not cursos_dictados and not is_admin:
        raise HTTPException(
            status_code=403,
            detail="Acceso denegado: tu cuenta de Moodle no tiene rol de docente en ningún curso.",
        )

    return {
        "token": token,
        "docente": {
            "id": str(userid),
            "nombre": fullname,
            "username": username,
            "is_admin": is_admin,
        },
        "cursos": cursos_dictados,
    }


@router.get("/cursos")
def listar_cursos_disponibles():
    """Lista los cursos sincronizados desde Moodle para el selector del docente."""
    conn = get_db_connection()
    try:
        cur = conn.cursor()
        cur.execute("""
            SELECT DISTINCT id_curso, nombre, codigo
            FROM cursos
            ORDER BY nombre ASC;
        """)
        rows = cur.fetchall()
        return [
            {
                "id_curso": r["id_curso"],
                "nombre": r["nombre"],
                "codigo": r["codigo"] or "",
            }
            for r in rows
        ]
    finally:
        conn.close()


@router.post("")
def crear_examen(payload: ExamenCreate):
    """Crea un examen con sus preguntas desde el panel del docente."""
    if not payload.preguntas:
        raise HTTPException(status_code=400, detail="El examen debe tener al menos una pregunta.")

    conn = get_db_connection()
    try:
        cur = conn.cursor()
        id_curso = _normalizar_id_curso(cur, payload.id_curso)
        examen_id = _insert_and_get_id(
            cur,
            """
            INSERT INTO examenes (id_curso, titulo, descripcion, tiempo_limite_min, publicado, creado_por)
            VALUES (?, ?, ?, ?, ?, ?)
            """,
            (
                id_curso,
                payload.titulo,
                payload.descripcion,
                payload.tiempo_limite_min,
                1 if payload.publicado else 0,
                payload.creado_por,
            ),
        )

        for idx, p in enumerate(payload.preguntas, start=1):
            cur.execute(
                """
                INSERT INTO examen_preguntas
                (id_examen, orden, enunciado, tipo, puntaje, opciones_json, respuesta_correcta)
                VALUES (?, ?, ?, ?, ?, ?, ?);
                """,
                (
                    examen_id,
                    idx,
                    p.enunciado,
                    p.tipo,
                    p.puntaje,
                    json.dumps(p.opciones, ensure_ascii=False),
                    p.respuesta_correcta,
                ),
            )

        conn.commit()
        return {"id": examen_id, "mensaje": "Examen creado correctamente."}
    finally:
        conn.close()


@router.get("/docente")
def listar_examenes_docente():
    """Lista todos los exámenes creados con métricas de entregas y revisiones pendientes."""
    conn = get_db_connection()
    try:
        cur = conn.cursor()
        cur.execute("""
            SELECT
                e.id,
                e.id_curso,
                e.titulo,
                e.descripcion,
                e.tiempo_limite_min,
                e.publicado,
                e.created_at,
                (SELECT COUNT(*) FROM examen_preguntas p WHERE p.id_examen = e.id) AS total_preguntas,
                (SELECT COUNT(*) FROM examen_intentos i WHERE i.id_examen = e.id) AS total_entregas,
                (SELECT COUNT(*) FROM examen_intentos i WHERE i.id_examen = e.id AND i.estado = 'pendiente_revision') AS pendientes_revision,
                (SELECT c.nombre FROM cursos c WHERE c.id_curso = e.id_curso LIMIT 1) AS nombre_curso
            FROM examenes e
            ORDER BY e.id DESC;
        """)
        rows = cur.fetchall()
        return [dict(r) for r in rows]
    finally:
        conn.close()


@router.get("/{id_examen}/entregas")
def listar_entregas_examen(id_examen: int):
    """Lista los intentos de estudiantes para un examen y sus respuestas."""
    conn = get_db_connection()
    try:
        cur = conn.cursor()
        cur.execute(
            """
            SELECT i.*, est.nombre AS nombre_estudiante
            FROM examen_intentos i
            LEFT JOIN estudiantes est ON est.id_estudiante = i.id_estudiante
            WHERE i.id_examen = ?
            ORDER BY i.id DESC;
            """,
            (id_examen,),
        )
        intentos = [dict(r) for r in cur.fetchall()]

        for intento in intentos:
            cur.execute(
                """
                SELECT
                    r.id,
                    r.id_pregunta,
                    p.enunciado,
                    p.tipo,
                    p.puntaje AS puntaje_maximo,
                    p.respuesta_correcta,
                    r.respuesta_estudiante,
                    r.archivo_nombre,
                    r.archivo_ruta,
                    r.es_correcta,
                    r.puntaje_obtenido,
                    r.comentario_docente
                FROM examen_respuestas r
                JOIN examen_preguntas p ON p.id = r.id_pregunta
                WHERE r.id_intento = ?
                ORDER BY p.orden ASC;
                """,
                (intento["id"],),
            )
            intento["respuestas"] = [dict(x) for x in cur.fetchall()]

        return intentos
    finally:
        conn.close()


@router.post("/respuestas/{id_respuesta}/calificar")
def calificar_respuesta(id_respuesta: int, payload: CalificarRespuestaRequest):
    """Califica manualmente una respuesta (ej. foto o documento) y recalcula el intento."""
    conn = get_db_connection()
    try:
        cur = conn.cursor()
        cur.execute("SELECT id_intento FROM examen_respuestas WHERE id = ?;", (id_respuesta,))
        row = cur.fetchone()
        if not row:
            raise HTTPException(status_code=404, detail="Respuesta no encontrada.")
        id_intento = row["id_intento"]

        cur.execute(
            """
            UPDATE examen_respuestas
            SET es_correcta = ?, puntaje_obtenido = ?, comentario_docente = ?
            WHERE id = ?;
            """,
            (1 if payload.es_correcta else 0, payload.puntaje_obtenido, payload.comentario_docente, id_respuesta),
        )

        # Recalcular métricas del intento
        cur.execute(
            """
            SELECT es_correcta, puntaje_obtenido
            FROM examen_respuestas
            WHERE id_intento = ?;
            """,
            (id_intento,),
        )
        resps = cur.fetchall()
        nota_obtenida = sum(float(r["puntaje_obtenido"] or 0) for r in resps)
        aciertos = sum(1 for r in resps if r["es_correcta"] == 1)
        errores = sum(1 for r in resps if r["es_correcta"] == 0)
        pendientes = sum(1 for r in resps if r["es_correcta"] is None)
        estado = "pendiente_revision" if pendientes > 0 else "calificado"

        cur.execute(
            """
            UPDATE examen_intentos
            SET nota_obtenida = ?, aciertos = ?, errores = ?, pendientes = ?, estado = ?
            WHERE id = ?;
            """,
            (round(nota_obtenida, 2), aciertos, errores, pendientes, estado, id_intento),
        )
        conn.commit()
        return {
            "mensaje": "Respuesta calificada.",
            "estado_intento": estado,
            "nota_obtenida": round(nota_obtenida, 2),
        }
    finally:
        conn.close()


@router.get("/archivo/{id_respuesta}")
def descargar_archivo_respuesta(id_respuesta: int):
    """Devuelve el archivo o foto subido por el estudiante."""
    conn = get_db_connection()
    try:
        cur = conn.cursor()
        cur.execute(
            "SELECT archivo_nombre, archivo_ruta FROM examen_respuestas WHERE id = ?;",
            (id_respuesta,),
        )
        row = cur.fetchone()
        if not row or not row["archivo_ruta"]:
            raise HTTPException(status_code=404, detail="Archivo no encontrado.")

        file_path = UPLOAD_DIR / row["archivo_ruta"]
        if not file_path.exists():
            raise HTTPException(status_code=404, detail="Archivo físico no encontrado.")

        return FileResponse(path=str(file_path), filename=row["archivo_nombre"] or file_path.name)
    finally:
        conn.close()


# ==========================================
# ENDPOINTS PARA APP MÓVIL (ESTUDIANTE)
# ==========================================

@router.post("/upload")
async def subir_archivo_examen(file: UploadFile = File(...)):
    """Sube una foto o documento para una pregunta de examen."""
    ext = Path(file.filename or "archivo").suffix
    unique_name = f"{uuid.uuid4().hex}{ext}"
    dest = UPLOAD_DIR / unique_name
    content = await file.read()
    dest.write_bytes(content)
    return {"archivo_nombre": file.filename or unique_name, "archivo_ruta": unique_name}


@router.get("/estudiante/{id_estudiante}")
def listar_examenes_estudiante(id_estudiante: str):
    """Lista los exámenes publicados únicamente de los cursos donde el estudiante está matriculado."""
    conn = get_db_connection()
    try:
        cur = conn.cursor()
        cur.execute(
            """
            SELECT
                e.id,
                e.id_curso,
                c.nombre AS nombre_curso,
                c.codigo AS codigo_curso,
                e.titulo,
                e.descripcion,
                e.tiempo_limite_min,
                e.created_at,
                (SELECT COUNT(*) FROM examen_preguntas p WHERE p.id_examen = e.id) AS total_preguntas,
                (SELECT COALESCE(SUM(p.puntaje), 0) FROM examen_preguntas p WHERE p.id_examen = e.id) AS nota_maxima,
                (SELECT i.id FROM examen_intentos i WHERE i.id_examen = e.id AND i.id_estudiante = ? ORDER BY i.id DESC LIMIT 1) AS ultimo_intento_id,
                (SELECT i.estado FROM examen_intentos i WHERE i.id_examen = e.id AND i.id_estudiante = ? ORDER BY i.id DESC LIMIT 1) AS ultimo_estado,
                (SELECT i.nota_obtenida FROM examen_intentos i WHERE i.id_examen = e.id AND i.id_estudiante = ? ORDER BY i.id DESC LIMIT 1) AS ultima_nota
            FROM examenes e
            INNER JOIN cursos c ON c.id_curso = e.id_curso AND c.id_estudiante = ?
            WHERE e.publicado = 1
            ORDER BY e.id DESC;
            """,
            (id_estudiante, id_estudiante, id_estudiante, id_estudiante),
        )
        rows = cur.fetchall()
        return [dict(r) for r in rows]
    finally:
        conn.close()


@router.get("/{id_examen}/detalle")
def obtener_detalle_examen(id_examen: int, id_estudiante: str = Query(...)):
    """Obtiene las preguntas de un examen validando matrícula en Moodle (tabla cursos)."""
    conn = get_db_connection()
    try:
        cur = conn.cursor()
        cur.execute("SELECT * FROM examenes WHERE id = ? AND publicado = 1;", (id_examen,))
        examen = cur.fetchone()
        if not examen:
            raise HTTPException(status_code=404, detail="Examen no encontrado.")

        # Validar matrícula del estudiante en el curso
        cur.execute(
            "SELECT 1 FROM cursos WHERE id_curso = ? AND id_estudiante = ?;",
            (examen["id_curso"], id_estudiante),
        )
        if not cur.fetchone():
            raise HTTPException(status_code=403, detail="No estás matriculado en este curso.")

        cur.execute(
            """
            SELECT id, orden, enunciado, tipo, puntaje, opciones_json
            FROM examen_preguntas
            WHERE id_examen = ?
            ORDER BY orden ASC;
            """,
            (id_examen,),
        )
        preguntas = []
        for p in cur.fetchall():
            preguntas.append(
                {
                    "id": p["id"],
                    "orden": p["orden"],
                    "enunciado": p["enunciado"],
                    "tipo": p["tipo"],
                    "puntaje": p["puntaje"],
                    "opciones": json.loads(p["opciones_json"] or "[]"),
                }
            )

        return {
            "id": examen["id"],
            "id_curso": examen["id_curso"],
            "titulo": examen["titulo"],
            "descripcion": examen["descripcion"],
            "tiempo_limite_min": examen["tiempo_limite_min"],
            "preguntas": preguntas,
        }
    finally:
        conn.close()


@router.post("/{id_examen}/enviar")
def enviar_examen(id_examen: int, payload: ExamenSubmitRequest):
    """Registra el intento del estudiante, autocalifica alternativas y guarda métricas."""
    conn = get_db_connection()
    try:
        cur = conn.cursor()
        cur.execute("SELECT * FROM examenes WHERE id = ?;", (id_examen,))
        examen = cur.fetchone()
        if not examen:
            raise HTTPException(status_code=404, detail="Examen no encontrado.")

        # Validar matrícula
        cur.execute(
            "SELECT 1 FROM cursos WHERE id_curso = ? AND id_estudiante = ?;",
            (examen["id_curso"], payload.id_estudiante),
        )
        if not cur.fetchone():
            raise HTTPException(status_code=403, detail="No estás matriculado en este curso.")

        cur.execute(
            "SELECT * FROM examen_preguntas WHERE id_examen = ? ORDER BY orden ASC;",
            (id_examen,),
        )
        preguntas = {p["id"]: dict(p) for p in cur.fetchall()}
        nota_maxima = sum(float(p["puntaje"]) for p in preguntas.values())

        resp_map = {r.id_pregunta: r for r in payload.respuestas}
        nota_obtenida = 0.0
        aciertos = 0
        errores = 0
        pendientes = 0
        evaluaciones = []

        for pid, p in preguntas.items():
            r_in = resp_map.get(pid)
            resp_texto = r_in.respuesta_estudiante if r_in else ""
            arch_nom = r_in.archivo_nombre if r_in else ""
            arch_ruta = r_in.archivo_ruta if r_in else ""

            if p["tipo"] == "alternativas":
                correcta = (resp_texto.strip() == (p["respuesta_correcta"] or "").strip())
                es_corr = 1 if correcta else 0
                pts = float(p["puntaje"]) if correcta else 0.0
                nota_obtenida += pts
                if correcta:
                    aciertos += 1
                else:
                    errores += 1
            else:
                es_corr = None
                pts = 0.0
                pendientes += 1

            evaluaciones.append((pid, resp_texto, arch_nom, arch_ruta, es_corr, pts))

        estado = "pendiente_revision" if pendientes > 0 else "calificado"
        intento_id = _insert_and_get_id(
            cur,
            """
            INSERT INTO examen_intentos
            (id_examen, id_estudiante, id_curso, estado, nota_obtenida, nota_maxima, aciertos, errores, pendientes, tiempo_empleado_seg)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            """,
            (
                id_examen,
                payload.id_estudiante,
                examen["id_curso"],
                estado,
                round(nota_obtenida, 2),
                round(nota_maxima, 2),
                aciertos,
                errores,
                pendientes,
                payload.tiempo_empleado_seg,
            ),
        )

        for pid, resp_texto, arch_nom, arch_ruta, es_corr, pts in evaluaciones:
            cur.execute(
                """
                INSERT INTO examen_respuestas
                (id_intento, id_pregunta, respuesta_estudiante, archivo_nombre, archivo_ruta, es_correcta, puntaje_obtenido)
                VALUES (?, ?, ?, ?, ?, ?, ?);
                """,
                (intento_id, pid, resp_texto, arch_nom, arch_ruta, es_corr, pts),
            )

        conn.commit()
        return {
            "id_intento": intento_id,
            "estado": estado,
            "nota_obtenida": round(nota_obtenida, 2),
            "nota_maxima": round(nota_maxima, 2),
            "aciertos": aciertos,
            "errores": errores,
            "pendientes": pendientes,
            "tiempo_empleado_seg": payload.tiempo_empleado_seg,
        }
    finally:
        conn.close()


@router.get("/estudiante/{id_estudiante}/historial")
def historial_examenes_estudiante(id_estudiante: str):
    """Devuelve el historial de exámenes rendidos con notas, métricas y respuestas correctas."""
    conn = get_db_connection()
    try:
        cur = conn.cursor()
        cur.execute(
            """
            SELECT
                i.*,
                e.titulo AS titulo_examen,
                c.nombre AS nombre_curso
            FROM examen_intentos i
            JOIN examenes e ON e.id = i.id_examen
            LEFT JOIN cursos c ON c.id_curso = i.id_curso AND c.id_estudiante = i.id_estudiante
            WHERE i.id_estudiante = ?
            ORDER BY i.id DESC;
            """,
            (id_estudiante,),
        )
        intentos = [dict(r) for r in cur.fetchall()]

        for intento in intentos:
            cur.execute(
                """
                SELECT
                    r.id,
                    r.id_pregunta,
                    p.orden,
                    p.enunciado,
                    p.tipo,
                    p.puntaje AS puntaje_maximo,
                    p.respuesta_correcta,
                    r.respuesta_estudiante,
                    r.archivo_nombre,
                    r.es_correcta,
                    r.puntaje_obtenido,
                    r.comentario_docente
                FROM examen_respuestas r
                JOIN examen_preguntas p ON p.id = r.id_pregunta
                WHERE r.id_intento = ?
                ORDER BY p.orden ASC;
                """,
                (intento["id"],),
            )
            intento["respuestas"] = [dict(x) for x in cur.fetchall()]

        return intentos
    finally:
        conn.close()
