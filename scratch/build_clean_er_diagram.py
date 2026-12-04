import os
from PIL import Image, ImageDraw, ImageFont

# Canvas dimensions
WIDTH = 2600
HEIGHT = 1350
BG_COLOR = (248, 250, 252) # Clean slate light background

# Fonts
try:
    font_header = ImageFont.truetype("C:/Windows/Fonts/segoeuib.ttf", 26)
    font_subheader = ImageFont.truetype("C:/Windows/Fonts/segoeui.ttf", 16)
    font_bold = ImageFont.truetype("C:/Windows/Fonts/segoeuib.ttf", 18)
    font_regular = ImageFont.truetype("C:/Windows/Fonts/segoeui.ttf", 18)
    font_badge = ImageFont.truetype("C:/Windows/Fonts/segoeuib.ttf", 13)
    font_type = ImageFont.truetype("C:/Windows/Fonts/segoeui.ttf", 16)
    font_rel = ImageFont.truetype("C:/Windows/Fonts/segoeuib.ttf", 15)
except Exception:
    font_header = ImageFont.load_default()
    font_subheader = ImageFont.load_default()
    font_bold = ImageFont.load_default()
    font_regular = ImageFont.load_default()
    font_badge = ImageFont.load_default()
    font_type = ImageFont.load_default()
    font_rel = ImageFont.load_default()

im = Image.new("RGB", (WIDTH, HEIGHT), BG_COLOR)
draw = ImageDraw.Draw(im)

# Helper to draw rounded rectangle with border
def draw_card(draw, x, y, w, h, radius, header_color, title, subtitle, rows):
    # Shadow
    draw.rounded_rectangle([x + 3, y + 4, x + w + 3, y + h + 4], radius=radius, fill=(226, 232, 240))
    # Body
    draw.rounded_rectangle([x, y, x + w, y + h], radius=radius, fill=(255, 255, 255), outline=(203, 213, 225), width=2)
    
    # Header
    header_h = 68
    # Header background (clipped rounded corners at top)
    header_im = Image.new("RGB", (w, header_h), header_color)
    # Paste header with top rounded corners
    draw.rounded_rectangle([x, y, x + w, y + header_h + radius], radius=radius, fill=header_color)
    draw.rectangle([x, y + header_h, x + w, y + header_h + radius], fill=(255, 255, 255))
    draw.line([x, y + header_h, x + w, y + header_h], fill=(203, 213, 225), width=2)
    
    # Title & Subtitle
    draw.text((x + w // 2, y + 14), title, fill=(255, 255, 255), font=font_header, anchor="mt")
    draw.text((x + w // 2, y + 43), subtitle, fill=(226, 232, 240), font=font_subheader, anchor="mt")

    # Rows
    row_y = y + header_h + 10
    row_h = 34
    for r in rows:
        badge = r.get("badge")
        name = r.get("name", "")
        dtype = r.get("type", "")
        is_sep = r.get("separator", False)
        
        if is_sep:
            draw.line([x + 12, row_y + 4, x + w - 12, row_y + 4], fill=(226, 232, 240), width=1)
            row_y += 10
            continue
            
        cur_x = x + 18
        if badge:
            # Badge colors
            b_bg = (245, 158, 11) if "PK" in badge else ((59, 130, 246) if "FK" in badge else (16, 185, 129))
            if "PK" in badge and "FK" in badge:
                b_bg = (139, 92, 246)
            b_w = 26 if len(badge) <= 2 else (44 if len(badge) <= 4 else 56)
            draw.rounded_rectangle([cur_x, row_y + 3, cur_x + b_w, row_y + 23], radius=4, fill=b_bg)
            draw.text((cur_x + b_w // 2, row_y + 4), badge, fill=(255, 255, 255), font=font_badge, anchor="mt")
            cur_x += b_w + 10
        else:
            cur_x += 36

        # Column name
        draw.text((cur_x, row_y + 4), name, fill=(15, 23, 42), font=font_bold if badge else font_regular)
        # Data type
        draw.text((x + w - 18, row_y + 5), dtype, fill=(100, 116, 139), font=font_type, anchor="rt")
        
        row_y += row_h

# TABLES DEFINITION
# 1. ESTUDIANTES
t_estudiantes = {
    "x": 60, "y": 90, "w": 460, "h": 460,
    "header_color": (30, 41, 59),
    "title": "estudiantes",
    "subtitle": "Perfiles y Credenciales Institucionales",
    "rows": [
        {"badge": "PK", "name": "id_estudiante", "type": "TEXT"},
        {"badge": "UQ", "name": "username", "type": "TEXT (UNIQUE)"},
        {"name": "nombre", "type": "TEXT NOT NULL"},
        {"name": "correo", "type": "TEXT"},
        {"name": "carrera", "type": "TEXT"},
        {"name": "ciclo", "type": "TEXT"},
        {"name": "token_moodle", "type": "TEXT"},
        {"name": "moodle_userid", "type": "INTEGER"},
        {"name": "last_login", "type": "TIMESTAMP"}
    ]
}

# 2. CURSOS
t_cursos = {
    "x": 580, "y": 90, "w": 480, "h": 430,
    "header_color": (37, 99, 235),
    "title": "cursos",
    "subtitle": "Asignaturas Matriculadas por Alumno",
    "rows": [
        {"badge": "PK", "name": "id_curso", "type": "TEXT"},
        {"badge": "PK,FK", "name": "id_estudiante", "type": "TEXT"},
        {"name": "moodle_id", "type": "INTEGER"},
        {"name": "nombre", "type": "TEXT NOT NULL"},
        {"name": "codigo", "type": "TEXT"},
        {"name": "docente", "type": "TEXT"},
        {"name": "creditos", "type": "INTEGER DEFAULT 3"},
        {"name": "fecha_estimacion", "type": "TEXT"}
    ]
}

# 3. METRICAS
t_metricas = {
    "x": 1130, "y": 90, "w": 480, "h": 640,
    "header_color": (5, 150, 105),
    "title": "metricas",
    "subtitle": "Telemetría y Actividad Extraída de Moodle",
    "rows": [
        {"badge": "PK", "name": "id", "type": "INTEGER (AI)"},
        {"badge": "FK", "name": "id_curso", "type": "TEXT"},
        {"badge": "FK", "name": "id_estudiante", "type": "TEXT"},
        {"name": "dias_inactividad", "type": "INTEGER"},
        {"name": "tareas_totales", "type": "INTEGER"},
        {"name": "tareas_pendientes", "type": "INTEGER"},
        {"name": "promedio_quizzes", "type": "REAL"},
        {"name": "accesos_esta_semana", "type": "INTEGER"},
        {"name": "promedio_historico", "type": "REAL (0..20)"},
        {"name": "tendencia_calificaciones", "type": "REAL (Slope)"},
        {"name": "margen_entrega_horas", "type": "REAL (Horas)"},
        {"name": "asistencia_formal", "type": "REAL (0..1)"},
        {"name": "asistencia_virtual", "type": "REAL (0..1)"},
        {"name": "fecha_corte", "type": "TEXT"}
    ]
}

# 4. PREDICCIONES
t_predicciones = {
    "x": 1680, "y": 90, "w": 520, "h": 740,
    "header_color": (185, 28, 28),
    "title": "predicciones",
    "subtitle": "Inferencia del Modelo IA y Explicabilidad XAI",
    "rows": [
        {"badge": "PK", "name": "id", "type": "INTEGER (AI)"},
        {"badge": "FK", "name": "id_curso", "type": "TEXT"},
        {"badge": "FK", "name": "id_estudiante", "type": "TEXT"},
        {"name": "probabilidad", "type": "REAL (0.0..1.0)"},
        {"name": "porcentaje", "type": "INTEGER (0..100 %)"},
        {"name": "nivel_riesgo", "type": "TEXT (BAJO/MOD/CRIT)"},
        {"name": "rango_min", "type": "INTEGER (H6 Nielsen)"},
        {"name": "rango_max", "type": "INTEGER (H6 Nielsen)"},
        {"name": "alerta_titulo", "type": "TEXT"},
        {"name": "alerta_mensaje", "type": "TEXT"},
        {"name": "accion_recomendada", "type": "TEXT"},
        {"name": "paso_titulo", "type": "TEXT"},
        {"name": "paso_subtitulo", "type": "TEXT"},
        {"name": "paso_tipo", "type": "TEXT"},
        {"name": "is_sin_estimacion", "type": "INTEGER (0 | 1)"},
        {"name": "factores_json", "type": "TEXT (DTO SHAP)"},
        {"name": "updated_at", "type": "TIMESTAMP"}
    ]
}

# 5. HISTORIAL_ACCESOS
t_historial = {
    "x": 380, "y": 660, "w": 460, "h": 320,
    "header_color": (124, 58, 237),
    "title": "historial_accesos",
    "subtitle": "Auditoría de Actividad (Gamificación)",
    "rows": [
        {"badge": "PK", "name": "id", "type": "INTEGER (AI)"},
        {"badge": "FK", "name": "id_estudiante", "type": "TEXT"},
        {"badge": "FK", "name": "id_curso", "type": "TEXT"},
        {"name": "timestamp", "type": "INTEGER (Unix)"},
        {"separator": True},
        {"badge": "UQ", "name": "UNIQUE(est, cur, time)", "type": "CONSTRAINT"}
    ]
}

# 6. REVISIONES_DIAGNOSTICO
t_revisiones = {
    "x": 900, "y": 660, "w": 490, "h": 350,
    "header_color": (192, 38, 211),
    "title": "revisiones_diagnostico",
    "subtitle": "Seguimiento Metacognitivo del Estudiante",
    "rows": [
        {"badge": "PK", "name": "id", "type": "INTEGER (AI)"},
        {"badge": "FK", "name": "id_estudiante", "type": "TEXT"},
        {"badge": "FK", "name": "id_curso", "type": "TEXT"},
        {"name": "semana_lunes", "type": "TEXT (YYYY-MM-DD)"},
        {"name": "created_at", "type": "TIMESTAMP"},
        {"separator": True},
        {"badge": "UQ", "name": "UNIQUE(est, cur, sem)", "type": "CONSTRAINT"}
    ]
}

all_tables = [t_estudiantes, t_cursos, t_metricas, t_predicciones, t_historial, t_revisiones]

# DRAW CONNECTOR LINES
def draw_pill(draw, x, y, text, color):
    # Pill label
    tw = int(font_rel.getlength(text)) if hasattr(font_rel, "getlength") else 50
    w = tw + 18
    h = 24
    draw.rounded_rectangle([x - w // 2, y - h // 2, x + w // 2, y + h // 2], radius=12, fill=(255, 255, 255), outline=color, width=2)
    draw.text((x, y - 7), text, fill=color, font=font_rel, anchor="mt")

# 1. Estudiantes -> Cursos
draw.line([520, 160, 580, 160], fill=(37, 99, 235), width=3)
draw_pill(draw, 550, 160, "1 : N", (37, 99, 235))

# 2. Cursos -> Metricas
draw.line([1060, 160, 1130, 160], fill=(5, 150, 105), width=3)
draw_pill(draw, 1095, 160, "1 : N", (5, 150, 105))

# 3. Cursos -> Predicciones (Arch over the top)
draw.line([820, 90, 820, 42], fill=(185, 28, 28), width=3)
draw.line([820, 42, 1940, 42], fill=(185, 28, 28), width=3)
draw.line([1940, 42, 1940, 90], fill=(185, 28, 28), width=3)
# Arrow head pointing to predicciones
draw.polygon([(1940, 92), (1934, 82), (1946, 82)], fill=(185, 28, 28))
draw_pill(draw, 1380, 42, "1 : N (Inferencia IA)", (185, 28, 28))

# 4. Cursos -> Historial Accesos
draw.line([720, 520, 720, 590], fill=(124, 58, 237), width=3)
draw.line([720, 590, 610, 590], fill=(124, 58, 237), width=3)
draw.line([610, 590, 610, 660], fill=(124, 58, 237), width=3)
draw.polygon([(610, 662), (604, 652), (616, 652)], fill=(124, 58, 237))
draw_pill(draw, 665, 590, "1 : N (Días Activos)", (124, 58, 237))

# 5. Cursos -> Revisiones Diagnóstico
draw.line([880, 520, 880, 590], fill=(192, 38, 211), width=3)
draw.line([880, 590, 1145, 590], fill=(192, 38, 211), width=3)
draw.line([1145, 590, 1145, 660], fill=(192, 38, 211), width=3)
draw.polygon([(1145, 662), (1139, 652), (1151, 652)], fill=(192, 38, 211))
draw_pill(draw, 1012, 590, "1 : N (Revisión Semanal)", (192, 38, 211))

# DRAW ALL TABLE CARDS
for t in all_tables:
    draw_card(draw, t["x"], t["y"], t["w"], t["h"], 14, t["header_color"], t["title"], t["subtitle"], t["rows"])

# Crop tightly around content with margin
crop_x1 = 40
crop_y1 = 20
crop_x2 = 2220
crop_y2 = 1040
final_im = im.crop((crop_x1, crop_y1, crop_x2, crop_y2))

# Save directly
out_path = "DIAGRAMA_ER_DATABASE.png"
final_im.save(out_path)
print(f"Generated clean ER diagram at: {out_path} with size: {final_im.size}")

