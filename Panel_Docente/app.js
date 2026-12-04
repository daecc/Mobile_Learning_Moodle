const API_BASE_URL = "http://localhost:8000";

const cursoSelect = document.getElementById("cursoSelect");
const preguntasContainer = document.getElementById("preguntasContainer");
const listaExamenesDocente = document.getElementById("listaExamenesDocente");
const entregasCard = document.getElementById("entregasCard");
const entregasTitulo = document.getElementById("entregasTitulo");
const listaEntregas = document.getElementById("listaEntregas");
const toastEl = document.getElementById("toast");

const loginSection = document.getElementById("loginSection");
const panelApp = document.getElementById("panelApp");
const docenteNombreEl = document.getElementById("docenteNombre");
const btnLogout = document.getElementById("btnLogout");

let preguntas = [];
let docenteSession = null;

function getApi() {
  return API_BASE_URL.replace(/\/+$/, "");
}

function showToast(msg, isError = false) {
  toastEl.textContent = msg;
  toastEl.style.background = isError ? "#ef4444" : "#3b82f6";
  toastEl.classList.remove("hidden");
  setTimeout(() => toastEl.classList.add("hidden"), 3200);
}

function aplicarSesion(session) {
  docenteSession = session;
  if (!session) {
    sessionStorage.removeItem("rumbo_docente_session");
    loginSection.classList.remove("hidden");
    panelApp.classList.add("hidden");
    docenteNombreEl.classList.add("hidden");
    btnLogout.classList.add("hidden");
    return;
  }

  sessionStorage.setItem("rumbo_docente_session", JSON.stringify(session));
  loginSection.classList.add("hidden");
  panelApp.classList.remove("hidden");
  docenteNombreEl.textContent = `Prof. ${session.docente.nombre}`;
  docenteNombreEl.classList.remove("hidden");
  btnLogout.classList.remove("hidden");

  const cursos = session.cursos || [];
  cursoSelect.innerHTML = cursos.length
    ? cursos.map((c) => `<option value="${c.id_curso}">${c.nombre} (${c.codigo || c.id_curso})</option>`).join("")
    : `<option value="">No tienes cursos asignados como docente</option>`;
}

document.getElementById("btnLogin").addEventListener("click", async () => {
  const username = document.getElementById("loginUser").value.trim();
  const password = document.getElementById("loginPass").value.trim();
  if (!username || !password) return showToast("Ingresa usuario y contraseña de Moodle", true);

  try {
    const res = await fetch(`${getApi()}/api/examenes/docente/login`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ username, password }),
    });
    const data = await res.json();
    if (!res.ok) {
      return showToast(data.detail || "Acceso denegado", true);
    }
    aplicarSesion(data);
    showToast(`Bienvenido, ${data.docente.nombre}`);
  } catch (e) {
    showToast("Error conectando con el servidor", true);
  }
});

btnLogout.addEventListener("click", () => {
  aplicarSesion(null);
});

// Tabs
document.querySelectorAll(".tab").forEach((btn) => {
  btn.addEventListener("click", () => {
    document.querySelectorAll(".tab").forEach((b) => b.classList.remove("active"));
    document.querySelectorAll(".tab-content").forEach((c) => c.classList.remove("active"));
    btn.classList.add("active");
    document.getElementById(`tab-${btn.dataset.tab}`).classList.add("active");
    if (btn.dataset.tab === "revisar") cargarExamenesDocente();
  });
});

function renderPreguntas() {
  if (!preguntas.length) {
    preguntasContainer.innerHTML = `<p style="color:#94a3b8">Agrega preguntas de alternativas o de foto/documento.</p>`;
    return;
  }
  preguntasContainer.innerHTML = preguntas
    .map((p, idx) => {
      const isAlt = p.tipo === "alternativas";
      return `
        <div class="question-item">
          <div class="question-top">
            <div>
              <strong>Pregunta ${idx + 1}</strong>
              <span class="pill ${isAlt ? "pill-alt" : "pill-file"}">
                ${isAlt ? "Alternativas" : "Foto / Documento"}
              </span>
            </div>
            <button class="btn-danger" onclick="eliminarPregunta(${idx})">Eliminar</button>
          </div>
          <div class="grid-2">
            <div class="field">
              <label>Enunciado</label>
              <input type="text" value="${p.enunciado}" onchange="preguntas[${idx}].enunciado = this.value" placeholder="Escribe la pregunta..." />
            </div>
            <div class="field">
              <label>Puntaje</label>
              <input type="number" step="0.5" min="0.5" value="${p.puntaje}" onchange="preguntas[${idx}].puntaje = parseFloat(this.value) || 1" />
            </div>
          </div>
          ${
            isAlt
              ? `
              <div class="field">
                <label>Alternativas (una por línea)</label>
                <textarea rows="3" onchange="actualizarOpciones(${idx}, this.value)">${p.opciones.join("\n")}</textarea>
              </div>
              <div class="field">
                <label>Respuesta correcta (debe coincidir exactamente con una alternativa)</label>
                <select onchange="preguntas[${idx}].respuesta_correcta = this.value">
                  <option value="">-- Selecciona la correcta --</option>
                  ${p.opciones
                    .filter((o) => o.trim() !== "")
                    .map(
                      (o) =>
                        `<option value="${o}" ${p.respuesta_correcta === o ? "selected" : ""}>${o}</option>`
                    )
                    .join("")}
                </select>
              </div>
            `
              : `<p style="color:#94a3b8;font-size:0.85rem;margin:0">El estudiante podrá subir una foto o documento. Quedará pendiente de revisión.</p>`
          }
        </div>
      `;
    })
    .join("");
}

window.eliminarPregunta = (idx) => {
  preguntas.splice(idx, 1);
  renderPreguntas();
};

window.actualizarOpciones = (idx, text) => {
  preguntas[idx].opciones = text.split("\n").map((s) => s.trim()).filter(Boolean);
  if (!preguntas[idx].opciones.includes(preguntas[idx].respuesta_correcta)) {
    preguntas[idx].respuesta_correcta = preguntas[idx].opciones[0] || "";
  }
  renderPreguntas();
};

document.getElementById("btnAddAlt").addEventListener("click", () => {
  preguntas.push({
    enunciado: "",
    tipo: "alternativas",
    puntaje: 2,
    opciones: ["Opción A", "Opción B", "Opción C"],
    respuesta_correcta: "Opción A",
  });
  renderPreguntas();
});

document.getElementById("btnAddFile").addEventListener("click", () => {
  preguntas.push({
    enunciado: "",
    tipo: "archivo",
    puntaje: 4,
    opciones: [],
    respuesta_correcta: "",
  });
  renderPreguntas();
});

document.getElementById("btnPublicarExamen").addEventListener("click", async () => {
  const id_curso = cursoSelect.value;
  const titulo = document.getElementById("tituloExamen").value.trim();
  const descripcion = document.getElementById("descExamen").value.trim();
  const tiempo_limite_min = parseInt(document.getElementById("tiempoLimite").value, 10) || 30;

  if (!id_curso) return showToast("Selecciona un curso", true);
  if (!titulo) return showToast("Ingresa el título del examen", true);
  if (!preguntas.length) return showToast("Agrega al menos una pregunta", true);

  for (const p of preguntas) {
    if (!p.enunciado.trim()) return showToast("Todas las preguntas deben tener enunciado", true);
    if (p.tipo === "alternativas" && (!p.opciones.length || !p.respuesta_correcta)) {
      return showToast("Las preguntas de alternativas deben tener opciones y respuesta correcta", true);
    }
  }

  try {
    const res = await fetch(`${getApi()}/api/examenes`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        id_curso,
        titulo,
        descripcion,
        tiempo_limite_min,
        publicado: true,
        preguntas,
      }),
    });
    if (!res.ok) throw new Error(await res.text());
    showToast("Examen publicado correctamente");
    document.getElementById("tituloExamen").value = "";
    document.getElementById("descExamen").value = "";
    preguntas = [];
    renderPreguntas();
  } catch (e) {
    showToast("Error al publicar examen", true);
  }
});

async function cargarExamenesDocente() {
  try {
    const res = await fetch(`${getApi()}/api/examenes/docente`);
    const data = await res.json();
    if (!data.length) {
      listaExamenesDocente.innerHTML = `<p style="color:#94a3b8">No hay exámenes creados todavía.</p>`;
      return;
    }
    listaExamenesDocente.innerHTML = data
      .map(
        (ex) => `
        <div class="exam-row">
          <div>
            <strong>${ex.titulo}</strong>
            <div style="color:#94a3b8;font-size:0.85rem">
              Curso: ${ex.nombre_curso || ex.id_curso} · ${ex.total_preguntas} preguntas · ${ex.tiempo_limite_min} min
            </div>
            <div style="margin-top:6px">
              <span class="pill pill-alt">Entregas: ${ex.total_entregas}</span>
              ${
                ex.pendientes_revision > 0
                  ? `<span class="pill pill-pending">Pendientes de revisión: ${ex.pendientes_revision}</span>`
                  : `<span class="pill pill-ok">Todo revisado</span>`
              }
            </div>
          </div>
          <button class="btn-primary" onclick="verEntregas(${ex.id}, '${ex.titulo.replace(/'/g, "\\'")}')">
            Ver Entregas
          </button>
        </div>
      `
      )
      .join("");
  } catch (e) {
    showToast("Error cargando exámenes", true);
  }
}

window.verEntregas = async (idExamen, titulo) => {
  entregasTitulo.textContent = `Entregas · ${titulo}`;
  entregasCard.classList.remove("hidden");
  try {
    const res = await fetch(`${getApi()}/api/examenes/${idExamen}/entregas`);
    const entregas = await res.json();
    if (!entregas.length) {
      listaEntregas.innerHTML = `<p style="color:#94a3b8">Aún no hay entregas de estudiantes.</p>`;
      return;
    }
    listaEntregas.innerHTML = entregas
      .map(
        (ent) => `
        <div class="delivery-row">
          <div class="questions-header">
            <div>
              <strong>${ent.nombre_estudiante || ent.id_estudiante}</strong> (ID: ${ent.id_estudiante})
              <div style="color:#94a3b8;font-size:0.85rem">
                Nota: <strong>${ent.nota_obtenida} / ${ent.nota_maxima}</strong> ·
                Aciertos: ${ent.aciertos} · Errores: ${ent.errores} · Pendientes: ${ent.pendientes} ·
                Tiempo: ${ent.tiempo_empleado_seg}s
              </div>
            </div>
            <span class="pill ${ent.estado === "calificado" ? "pill-ok" : "pill-pending"}">
              ${ent.estado === "calificado" ? "Calificado" : "Pendiente de revisión"}
            </span>
          </div>
          ${ent.respuestas
            .map((r) => {
              const isFile = r.tipo === "archivo";
              return `
                <div class="resp-box">
                  <div><strong>${r.enunciado}</strong> (${r.puntaje_maximo} pts)</div>
                  ${
                    isFile
                      ? `
                      <div style="margin:6px 0">
                        Archivo: ${
                          r.archivo_ruta
                            ? `<a href="${getApi()}/api/examenes/archivo/${r.id}" target="_blank" style="color:#60a5fa">${r.archivo_nombre}</a>`
                            : "<span style='color:#94a3b8'>No adjuntó archivo</span>"
                        }
                      </div>
                      <div style="display:flex;gap:8px;flex-wrap:wrap;align-items:center;margin-top:8px">
                        <input id="pts-${r.id}" type="number" step="0.5" min="0" max="${r.puntaje_maximo}" value="${r.puntaje_obtenido || 0}" style="width:90px" />
                        <input id="com-${r.id}" type="text" placeholder="Comentario docente..." value="${r.comentario_docente || ""}" style="flex:1;min-width:180px" />
                        <button class="btn-success" onclick="calificar(${r.id}, true, ${idExamen}, '${titulo.replace(/'/g, "\\'")}')">Aprobar</button>
                        <button class="btn-danger" onclick="calificar(${r.id}, false, ${idExamen}, '${titulo.replace(/'/g, "\\'")}')">Incorrecta</button>
                      </div>
                    `
                      : `
                      <div style="font-size:0.9rem;margin-top:4px">
                        Respuesta estudiante: <strong>${r.respuesta_estudiante || "(sin respuesta)"}</strong> ·
                        Correcta: <strong>${r.respuesta_correcta}</strong> ·
                        ${r.es_correcta === 1 ? "✅" : "❌"} (${r.puntaje_obtenido} pts)
                      </div>
                    `
                  }
                </div>
              `;
            })
            .join("")}
        </div>
      `
      )
      .join("");
  } catch (e) {
    showToast("Error cargando entregas", true);
  }
};

window.calificar = async (idRespuesta, esCorrecta, idExamen, titulo) => {
  const pts = parseFloat(document.getElementById(`pts-${idRespuesta}`).value) || 0;
  const com = document.getElementById(`com-${idRespuesta}`).value.trim();
  try {
    const res = await fetch(`${getApi()}/api/examenes/respuestas/${idRespuesta}/calificar`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        es_correcta: esCorrecta,
        puntaje_obtenido: esCorrecta ? pts : 0,
        comentario_docente: com,
      }),
    });
    if (!res.ok) throw new Error();
    showToast("Calificación guardada");
    verEntregas(idExamen, titulo);
    cargarExamenesDocente();
  } catch (e) {
    showToast("Error al calificar", true);
  }
};

document.getElementById("btnCerrarEntregas").addEventListener("click", () => {
  entregasCard.classList.add("hidden");
});
document.getElementById("btnRefrescarExamenes").addEventListener("click", cargarExamenesDocente);

const savedSession = sessionStorage.getItem("rumbo_docente_session");
if (savedSession) {
  try {
    aplicarSesion(JSON.parse(savedSession));
  } catch (_) {
    aplicarSesion(null);
  }
}
renderPreguntas();
