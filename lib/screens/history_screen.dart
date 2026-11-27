import 'package:flutter/material.dart';

import '../app_state.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/comunes.dart';

/// Historial de semanas cerradas, con comparación entre semanas.
class HistoryScreen extends StatelessWidget {
  const HistoryScreen({super.key, this.conBarra = true});

  /// False cuando se muestra como pestaña de Inicio (ya hay barra arriba).
  final bool conBarra;

  Widget _comparativo(SemanaCerrada actual, SemanaCerrada anterior) {
    final dif = actual.gastadoCent - anterior.gastadoCent;
    final texto = dif == 0
        ? 'Gastaste lo mismo que la semana anterior.'
        : dif > 0
            ? 'Gastaste ${pesos(dif)} más que la semana anterior.'
            : 'Gastaste ${pesos(-dif)} menos que la semana anterior.';
    return Tarjeta(
      child: Row(
        children: [
          Icon(
            dif > 0
                ? Icons.trending_up
                : (dif < 0 ? Icons.trending_down : Icons.trending_flat),
            color: dif > 0 ? Paleta.rojo : Paleta.verde,
            size: 30,
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(texto, style: const TextStyle(height: 1.35))),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cuerpo = ListenableBuilder(
      listenable: estado,
      builder: (context, _) {
        final semanas = estado.historial;
        if (semanas.isEmpty) {
          return const EstadoVacio(
            icono: Icons.history,
            texto:
                'Aún no has cerrado ninguna semana.\nCuando cierres una, aparece aquí para consultarla.',
          );
        }
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (semanas.length >= 2) ...[
              _comparativo(semanas[0], semanas[1]),
              const SizedBox(height: 12),
            ],
            for (final s in semanas)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                        builder: (_) => WeekDetailScreen(semana: s)),
                  ),
                  child: Tarjeta(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(rangoSemana(s.inicio, s.fin),
                                style: const TextStyle(
                                    fontWeight: FontWeight.w800, fontSize: 16)),
                            const Icon(Icons.chevron_right),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text('Presupuesto ${pesos(s.ingresoCent)}'),
                        Text('Gastado ${pesos(s.gastadoCent)}'),
                        Text('Ahorro ${pesos(s.ahorroLogradoCent)}'),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
    if (!conBarra) return cuerpo;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Historial de semanas',
            style: TextStyle(fontWeight: FontWeight.w800)),
        backgroundColor: Paleta.azulOscuro,
        foregroundColor: Colors.white,
      ),
      body: cuerpo,
    );
  }
}

/// Resumen de una semana: sirve tanto para el historial como para la
/// vista previa del cierre. Es solo de consulta.
class WeekSummaryView extends StatelessWidget {
  const WeekSummaryView({super.key, required this.semana});

  final SemanaCerrada semana;

  Widget _fila(String a, String b, {bool fuerte = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(a),
            Text(b,
                style: TextStyle(
                    fontWeight: fuerte ? FontWeight.w900 : FontWeight.w600)),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final s = semana;
    final categorias = s.porCategoriaCent.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Tarjeta(
          child: Column(
            children: [
              _fila('Dinero para la semana', pesos(s.ingresoCent)),
              _fila('Gastos fijos', pesos(s.fijosCent)),
              _fila('Ahorro reservado', pesos(s.reservaAhorroCent)),
              const Divider(),
              _fila('Planeado en actividades', pesos(s.planeadoCent)),
              _fila('Gastado de verdad', pesos(s.gastadoCent), fuerte: true),
              _fila('Ahorro logrado', pesos(s.ahorroLogradoCent), fuerte: true),
              _fila('Gastos hormiga', pesos(s.hormigaCent)),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Tarjeta(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _contador('Pendientes', s.pendientes),
              _contador('Realizadas', s.realizadas),
              _contador('Omitidas', s.omitidas),
            ],
          ),
        ),
        const SizedBox(height: 16),
        const Text('Por categoría',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        if (categorias.isEmpty)
          const Tarjeta(
            child: Text('Sin gastos registrados.',
                style: TextStyle(color: Colors.black54)),
          )
        else
          Tarjeta(
            child: Column(
              children: [
                for (final e in categorias)
                  _fila(
                      s.nombresCategoria[e.key] ?? 'Categoría', pesos(e.value)),
              ],
            ),
          ),
      ],
    );
  }

  Widget _contador(String texto, int n) => Column(
        children: [
          Text('$n',
              style:
                  const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
          Text(texto, style: const TextStyle(color: Colors.black54)),
        ],
      );
}

/// Detalle de una semana cerrada: solo consulta.
class WeekDetailScreen extends StatelessWidget {
  const WeekDetailScreen({super.key, required this.semana});

  final SemanaCerrada semana;

  @override
  Widget build(BuildContext context) {
    final s = semana;
    return Scaffold(
      appBar: AppBar(
        title: Text(rangoSemana(s.inicio, s.fin),
            style: const TextStyle(fontWeight: FontWeight.w800)),
        backgroundColor: Paleta.azulOscuro,
        foregroundColor: Colors.white,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Tarjeta(
            child: Row(
              children: [
                Icon(Icons.lock_outline, color: Paleta.azulOscuro),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Semana cerrada: es solo de consulta y no se modifica.',
                    style: TextStyle(height: 1.35),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          WeekSummaryView(semana: s),
          const SizedBox(height: 16),
          const Text('Actividades',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          if (s.actividades.isEmpty)
            const Tarjeta(
              child: Text('Sin actividades.',
                  style: TextStyle(color: Colors.black54)),
            )
          else
            for (final a in s.actividades)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Tarjeta(
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(a.nombre,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700)),
                            Text(
                              '${diasSemana[a.dia - 1]} · ${a.estado.nombre} · planeado ${pesos(a.planeadoCent)}',
                              style: const TextStyle(
                                  color: Colors.black54, fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                      if (a.realCent != null)
                        Text(pesos(a.realCent!),
                            style:
                                const TextStyle(fontWeight: FontWeight.w800)),
                    ],
                  ),
                ),
              ),
          const SizedBox(height: 16),
          const Text('Gastos',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          if (s.gastos.isEmpty)
            const Tarjeta(
              child: Text('Sin gastos sueltos.',
                  style: TextStyle(color: Colors.black54)),
            )
          else
            for (final g in s.gastos)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Tarjeta(
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(g.concepto,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700)),
                            Text(
                              '${s.nombresCategoria[g.categoriaId] ?? 'Categoría'} · ${fechaCorta(g.fecha)}',
                              style: const TextStyle(
                                  color: Colors.black54, fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                      Text(pesos(g.montoCent),
                          style: const TextStyle(fontWeight: FontWeight.w800)),
                    ],
                  ),
                ),
              ),
        ],
      ),
    );
  }
}
