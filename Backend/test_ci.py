"""
Suite de pruebas deterministas para CI/CD (GitHub Actions).
No depende de credenciales externas ni acceso a MoodleCloud o Gemini.
"""
from fastapi.testclient import TestClient
from app.main import app

client = TestClient(app)


def run_ci_tests():
    # 1. Root y Health check
    r_root = client.get("/")
    assert r_root.status_code == 200
    assert r_root.json()["estado"] == "operativo"

    r_health = client.get("/health")
    assert r_health.status_code == 200
    assert r_health.json()["status"] == "ok"
    assert r_health.json()["database"] in ("sqlite", "postgresql")

    # 2. Login en modo DEMO (offline-safe)
    r_login = client.post(
        "/api/auth/login",
        json={"codigo": "DEMO", "password": "demo123"},
    )
    assert r_login.status_code == 200
    login_data = r_login.json()
    assert "token" in login_data
    assert login_data["estudiante"]["id_estudiante"] == "EST-ADMIN"

    # 3. Inferencia directa del modelo ML (riesgo crítico)
    r_pred_high = client.post(
        "/api/predict",
        json={
            "promedio_calificaciones": 8.0,
            "tendencia_calificaciones": -0.8,
            "dias_inactividad": 14,
            "tasa_tareas_pendientes": 0.8,
            "margen_entrega_horas": -48.0,
            "asistencia_formal_sesiones": 0.5,
            "asistencia_virtual_regularidad": 0.2,
        },
    )
    assert r_pred_high.status_code == 200
    assert r_pred_high.json()["nivel_riesgo"] == "CRITICO"

    # 4. Inferencia directa del modelo ML (riesgo bajo)
    r_pred_low = client.post(
        "/api/predict",
        json={
            "promedio_calificaciones": 17.5,
            "tendencia_calificaciones": 0.6,
            "dias_inactividad": 0,
            "tasa_tareas_pendientes": 0.0,
            "margen_entrega_horas": 48.0,
            "asistencia_formal_sesiones": 0.98,
            "asistencia_virtual_regularidad": 1.0,
        },
    )
    assert r_pred_low.status_code == 200
    assert r_pred_low.json()["nivel_riesgo"] == "BAJO"

    # 5. Registro y lectura de revisiones diagnósticas metacognitivas
    r_rev = client.post("/api/estudiantes/EST-CI-TEST/cursos/CUR-CI-1/revision-diagnostico")
    assert r_rev.status_code == 200
    assert "CUR-CI-1" in r_rev.json()["cursos_revisados"]

    r_get_rev = client.get("/api/estudiantes/EST-CI-TEST/revisiones-diagnostico")
    assert r_get_rev.status_code == 200
    assert "CUR-CI-1" in r_get_rev.json()["cursos_revisados"]

    # 6. Tutor IA (funciona con Gemini o motor pedagógico local de respaldo)
    r_tutor = client.post(
        "/api/tutor/chat",
        json={
            "id_estudiante": "EST-ADMIN",
            "mensaje": "Ayúdame a organizar un plan de estudio",
            "historial": [],
        },
    )
    assert r_tutor.status_code == 200
    assert len(r_tutor.json()["respuesta"]) > 10

    print(">>> TODAS LAS PRUEBAS CI DEL BACKEND PASARON (6/6) <<<")


if __name__ == "__main__":
    run_ci_tests()
