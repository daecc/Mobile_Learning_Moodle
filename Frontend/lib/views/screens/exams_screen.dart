import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../viewmodels/auth_viewmodel.dart';
import '../../viewmodels/exams_viewmodel.dart';
import 'exam_review_screen.dart';
import 'exam_take_screen.dart';

class ExamsScreen extends StatefulWidget {
  const ExamsScreen({super.key});

  @override
  State<ExamsScreen> createState() => _ExamsScreenState();
}

class _ExamsScreenState extends State<ExamsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
  }

  Future<void> _refresh() async {
    final studentId = context.read<AuthViewModel>().student?.idEstudiante ?? '';
    if (studentId.isNotEmpty) {
      await context.read<ExamsViewModel>().loadExamsAndHistory(studentId);
    }
  }

  @override
  Widget build(BuildContext context) {
    final studentId = context.watch<AuthViewModel>().student?.idEstudiante ?? '';
    final vm = context.watch<ExamsViewModel>();

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Exámenes'),
          actions: [
            IconButton(
              icon: const Icon(Icons.refresh),
              tooltip: 'Actualizar exámenes',
              onPressed: _refresh,
            ),
          ],
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Disponibles'),
              Tab(text: 'Historial'),
            ],
          ),
        ),
        body: vm.isLoading && vm.exams.isEmpty && vm.history.isEmpty
            ? const Center(child: CircularProgressIndicator())
            : TabBarView(
                children: [
                  RefreshIndicator(
                    onRefresh: _refresh,
                    child: vm.exams.isEmpty
                        ? ListView(
                            children: const [
                              SizedBox(height: 120),
                              Center(
                                child: Text(
                                  'No hay exámenes disponibles en tus cursos.',
                                ),
                              ),
                            ],
                          )
                        : ListView.builder(
                            padding: const EdgeInsets.all(16),
                            itemCount: vm.exams.length,
                            itemBuilder: (_, idx) {
                              final ex = vm.exams[idx];
                              return Card(
                                margin: const EdgeInsets.only(bottom: 12),
                                child: ListTile(
                                  title: Text(
                                    ex.titulo,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  subtitle: Text(
                                    '${ex.nombreCurso}\n'
                                    '${ex.totalPreguntas} preguntas · ${ex.tiempoLimiteMin} min · Nota máx: ${ex.notaMaxima}',
                                  ),
                                  isThreeLine: true,
                                  trailing: ElevatedButton(
                                    onPressed: () {
                                      Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (_) => ExamTakeScreen(
                                            examId: ex.id,
                                            studentId: studentId,
                                          ),
                                        ),
                                      );
                                    },
                                    child: Text(
                                      ex.ultimoIntentoId != null
                                          ? 'Reintentar'
                                          : 'Rendir',
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
                  RefreshIndicator(
                    onRefresh: _refresh,
                    child: vm.history.isEmpty
                        ? ListView(
                            children: const [
                              SizedBox(height: 120),
                              Center(
                                child: Text('Aún no has rendido exámenes.'),
                              ),
                            ],
                          )
                        : ListView.builder(
                            padding: const EdgeInsets.all(16),
                            itemCount: vm.history.length,
                            itemBuilder: (_, idx) {
                              final item = vm.history[idx];
                              final isCalificado = item.estado == 'calificado';
                              return Card(
                                margin: const EdgeInsets.only(bottom: 12),
                                child: ListTile(
                                  title: Text(
                                    item.tituloExamen,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  subtitle: Text(
                                    '${item.nombreCurso}\n'
                                    'Nota: ${item.notaObtenida} / ${item.notaMaxima} · '
                                    '${isCalificado ? "Calificado" : "Pendiente de revisión"}',
                                  ),
                                  isThreeLine: true,
                                  trailing: const Icon(Icons.chevron_right),
                                  onTap: () {
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) =>
                                            ExamReviewScreen(attempt: item),
                                      ),
                                    );
                                  },
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
      ),
    );
  }
}
