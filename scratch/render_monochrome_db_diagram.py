from PIL import Image, ImageDraw, ImageFont

# Canvas dimensions
WIDTH = 1920
HEIGHT = 1080
BG_COLOR = (255, 255, 255)

try:
    font_tbl = ImageFont.truetype("C:/Windows/Fonts/segoeuib.ttf", 16)
    font_bold = ImageFont.truetype("C:/Windows/Fonts/segoeuib.ttf", 13)
    font_reg = ImageFont.truetype("C:/Windows/Fonts/segoeui.ttf", 13)
    font_type = ImageFont.truetype("C:/Windows/Fonts/segoeui.ttf", 12)
    font_pk = ImageFont.truetype("C:/Windows/Fonts/segoeuib.ttf", 11)
except Exception:
    font_tbl = ImageFont.load_default()
    font_bold = ImageFont.load_default()
    font_reg = ImageFont.load_default()
    font_type = ImageFont.load_default()
    font_pk = ImageFont.load_default()

im = Image.new("RGB", (WIDTH, HEIGHT), BG_COLOR)
draw = ImageDraw.Draw(im)

def draw_table(draw, x, y, w, title, cols):
    header_h = 32
    row_h = 24
    total_h = header_h + len(cols) * row_h
    
    # Outer box
    draw.rectangle([x, y, x + w, y + total_h], fill=(255, 255, 255), outline=(30, 41, 59), width=2)
    
    # Header box (light gray)
    draw.rectangle([x, y, x + w, y + header_h], fill=(241, 245, 249), outline=(30, 41, 59), width=2)
    draw.text((x + 12, y + 7), title, fill=(15, 23, 42), font=font_tbl)
    
    # Rows
    curr_y = y + header_h
    for col in cols:
        name = col[0]
        ctype = col[1]
        key = col[2] if len(col) > 2 else ""
        
        # Row line separator
        draw.line([x, curr_y, x + w, curr_y], fill=(226, 232, 240), width=1)
        
        # Key marker (PK / FK)
        if key:
            draw.text((x + 10, curr_y + 4), key, fill=(15, 23, 42), font=font_pk)
            draw.text((x + 46, curr_y + 3), name, fill=(15, 23, 42), font=font_bold)
        else:
            draw.text((x + 46, curr_y + 3), name, fill=(51, 65, 85), font=font_reg)
            
        # Data type (right aligned)
        draw.text((x + w - 12, curr_y + 4), ctype, fill=(100, 116, 139), font=font_type, anchor="rt")
        
        curr_y += row_h

    return (x, y, w, total_h)

# Tables definition
# 1. ESTUDIANTES
t_estudiantes = [
    ("id_estudiante", "TEXT", "PK"),
    ("username", "TEXT", "UQ"),
    ("nombre", "TEXT", ""),
    ("correo", "TEXT", ""),
    ("carrera", "TEXT", ""),
    ("ciclo", "TEXT", ""),
    ("token_moodle", "TEXT", ""),
    ("moodle_userid", "INTEGER", ""),
    ("last_login", "TIMESTAMP", "")
]

# 2. CURSOS
t_cursos = [
    ("id_curso", "TEXT", "PK"),
    ("id_estudiante", "TEXT", "FK"),
    ("moodle_id", "INTEGER", ""),
    ("nombre", "TEXT", ""),
    ("codigo", "TEXT", ""),
    ("docente", "TEXT", ""),
    ("creditos", "INTEGER", ""),
    ("fecha_estimacion", "TEXT", "")
]

# 3. METRICAS
t_metricas = [
    ("id", "INTEGER", "PK"),
    ("id_curso", "TEXT", "FK"),
    ("id_estudiante", "TEXT", "FK"),
    ("dias_inactividad", "INTEGER", ""),
    ("tareas_totales", "INTEGER", ""),
    ("tareas_pendientes", "INTEGER", ""),
    ("promedio_quizzes", "REAL", ""),
    ("accesos_esta_semana", "INTEGER", ""),
    ("promedio_historico", "REAL", ""),
    ("tendencia_calificaciones", "REAL", ""),
    ("margen_entrega_horas", "REAL", ""),
    ("asistencia_formal", "REAL", ""),
    ("asistencia_virtual", "REAL", ""),
    ("fecha_corte", "TEXT", "")
]

# 4. PREDICCIONES
t_predicciones = [
    ("id", "INTEGER", "PK"),
    ("id_curso", "TEXT", "FK"),
    ("id_estudiante", "TEXT", "FK"),
    ("probabilidad", "REAL", ""),
    ("porcentaje", "INTEGER", ""),
    ("nivel_riesgo", "TEXT", ""),
    ("rango_min", "INTEGER", ""),
    ("rango_max", "INTEGER", ""),
    ("alerta_titulo", "TEXT", ""),
    ("alerta_mensaje", "TEXT", ""),
    ("accion_recomendada", "TEXT", ""),
    ("paso_titulo", "TEXT", ""),
    ("paso_subtitulo", "TEXT", ""),
    ("paso_tipo", "TEXT", ""),
    ("is_sin_estimacion", "INTEGER", ""),
    ("factores_json", "TEXT", ""),
    ("updated_at", "TIMESTAMP", "")
]

# 5. HISTORIAL_ACCESOS
t_historial = [
    ("id", "INTEGER", "PK"),
    ("id_estudiante", "TEXT", "FK"),
    ("id_curso", "TEXT", "FK"),
    ("timestamp", "INTEGER", "")
]

# 6. REVISIONES_DIAGNOSTICO
t_revisiones = [
    ("id", "INTEGER", "PK"),
    ("id_estudiante", "TEXT", "FK"),
    ("id_curso", "TEXT", "FK"),
    ("semana_lunes", "TEXT", ""),
    ("created_at", "TIMESTAMP", "")
]

# Positions
b_est = draw_table(draw, 50, 60, 310, "estudiantes", t_estudiantes)
b_cur = draw_table(draw, 430, 60, 320, "cursos", t_cursos)
b_met = draw_table(draw, 820, 60, 350, "metricas", t_metricas)
b_pred = draw_table(draw, 1240, 60, 360, "predicciones", t_predicciones)

b_hist = draw_table(draw, 430, 360, 320, "historial_accesos", t_historial)
b_rev = draw_table(draw, 820, 500, 350, "revisiones_diagnostico", t_revisiones)

# Simple clean relationship connector lines (monochrome dark gray)
LINE_COLOR = (71, 85, 105)

# estudiantes -> cursos
draw.line([360, 100, 430, 100], fill=LINE_COLOR, width=2)

# cursos -> metricas
draw.line([750, 100, 820, 100], fill=LINE_COLOR, width=2)

# cursos -> predicciones (top arch)
draw.line([590, 60, 590, 30], fill=LINE_COLOR, width=2)
draw.line([590, 30, 1420, 30], fill=LINE_COLOR, width=2)
draw.line([1420, 30, 1420, 60], fill=LINE_COLOR, width=2)

# cursos -> historial_accesos
draw.line([590, 286, 590, 360], fill=LINE_COLOR, width=2)

# cursos -> revisiones_diagnostico
draw.line([750, 200, 785, 200], fill=LINE_COLOR, width=2)
draw.line([785, 200, 785, 540], fill=LINE_COLOR, width=2)
draw.line([785, 540, 820, 540], fill=LINE_COLOR, width=2)

# Crop with clean white margin
bbox = [30, 15, 1630, 680]
cropped = im.crop(bbox)
out_file = "DIAGRAMA_BD_SIMPLE.png"
cropped.save(out_file)
print(f"Diagram saved cleanly to {out_file} with size: {cropped.size}")
