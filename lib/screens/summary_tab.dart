import 'package:flutter/material.dart';

import '../app_state.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/comunes.dart';
import 'activities_tab.dart';
import '../widgets/accesos.dart';
import 'ant_expenses_screen.dart';
import 'budget_screen.dart';
import 'close_week_screen.dart';
import 'expenses_tab.dart';

/// Inicio (dashboard) de la semana: saldo, días restantes, avance y
/// actividades. Todo se calcula; nada de esto se edita directamente.
class SummaryTab extends StatelessWidget {
  const SummaryTab({super.key});

  void _explicarCalculo(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Cómo se calcula?'),
        content: Text(
          'Dinero libre = presupuesto semanal (${pesos(estado.ingresoCent)}) menos gastos fijos de la semana (${pesos(estado.fijosCent)}).\n\n'
          'Se puede gastar = dinero libre menos el ahorro reservado (${pesos(estado.reservaAhorroCent)}).\n\n'
          'Saldo disponible = se puede gastar menos lo gastado de verdad (${pesos(estado.gastadoCent)}).\n\n'
          'La barra muestra el gasto real respecto de lo que se puede gastar.\n\n'
          'Gasto hormiga: ${criterioHormiga()}',
          style: const TextStyle(height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Entendido'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: estado,
      builder: (context, _) {
        final disponible = estado.disponibleCent;
        final excedido = disponible < 0;
        final avance = estado.avancePresupuesto;
        final colorBarra = excedido
            ? Paleta.rojo
            : (avance > 0.8 ? Paleta.ambar : Paleta.verde);
        final porCategoria = estado.gastoPorCategoriaCent.entries.toList()
          ..sort((a, b) => b.value.compareTo(a.value));
        final comprometido = estado.pendienteCent;
        final proximas = estado.actividades
            .where((a) => a.estado == EstadoActividad.pendiente)
            .take(3)
            .toList();
        final gastado = estado.gastadoCent;

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // ---- Tarjeta principal ----
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: degradadoAzul,
                borderRadius: BorderRadius.circular(22),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        excedido ? 'Te pasaste por' : 'Saldo disponible',
                        style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.85)),
                      ),
                      InkWell(
                        onTap: () => _explicarCalculo(context),
                        child: const Icon(Icons.info_outline,
                            color: Colors.white, size: 20),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    pesos(disponible.abs()),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 38,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 14),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(
                      value: avance,
                      minHeight: 10,
                      backgroundColor: Colors.white.withValues(alpha: 0.3),
                      valueColor: AlwaysStoppedAnimation(
                        excedido ? Paleta.rojo : Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Gastado ${pesos(gastado)}',
                          style: const TextStyle(color: Colors.white)),
                      Text('de ${pesos(estado.presupuestoGastableCent)}',
                          style: const TextStyle(color: Colors.white)),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Semana ${rangoSemana(estado.inicioSemana, estado.finSemana)}',
                    style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.85),
                        fontSize: 12),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // ---- Accesos rápidos ----
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => mostrarFormularioGasto(context),
                    icon: const Icon(Icons.add),
                    label: const Text('Nuevo gasto'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => mostrarFormularioActividad(context),
                    icon: const Icon(Icons.event_outlined),
                    label: const Text('Nueva actividad'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            const AccesosSemana(),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextButton.icon(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const BudgetScreen()),
                    ),
                    icon: const Icon(Icons.account_balance_wallet_outlined),
                    label: const Text('Presupuesto semanal'),
                  ),
                ),
                Expanded(
                  child: TextButton.icon(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(
                          builder: (_) => const CloseWeekScreen()),
                    ),
                    icon: const Icon(Icons.lock_outline),
                    label: const Text('Cerrar semana'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),

            // ---- Días restantes y margen por día ----
            Tarjeta(
              child: Row(
                children: [
                  Icon(Icons.today, color: colorBarra, size: 30),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          excedido || estado.diasRestantes == 0
                              ? 'Sin margen para los próximos días'
                              : '${pesos(estado.disponiblePorDiaCent)} por día',
                          style: const TextStyle(
                              fontSize: 17, fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          estado.diasRestantes == 0
                              ? 'La semana ya terminó. Puedes cerrarla.'
                              : estado.diasRestantes == 1
                                  ? 'Hoy es el último día de la semana'
                                  : 'Quedan ${estado.diasRestantes} días contando hoy',
                          style: const TextStyle(color: Colors.black54),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // ---- Aviso de actividades ----
            if (comprometido > 0) ...[
              const SizedBox(height: 14),
              Tarjeta(
                child: Row(
                  children: [
                    Icon(
                      comprometido > disponible
                          ? Icons.warning_amber_rounded
                          : Icons.event_available,
                      color: comprometido > disponible
                          ? Paleta.ambar
                          : Paleta.azulOscuro,
                      size: 30,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(
                        comprometido > disponible
                            ? 'Tus actividades pendientes cuestan ${pesos(comprometido)} y no te alcanza.'
                            : 'Tus actividades pendientes cuestan ${pesos(comprometido)}. Te alcanza.',
                        style: const TextStyle(fontSize: 14, height: 1.35),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            // ---- Actividades de la semana ----
            const SizedBox(height: 18),
            const Text('Actividades por hacer',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            const SizedBox(height: 10),
            if (proximas.isEmpty)
              const Tarjeta(
                child: Text(
                  'No hay actividades pendientes. Crea una con «Nueva actividad».',
                  style: TextStyle(color: Colors.black54),
                ),
              )
            else
              Tarjeta(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                child: Column(
                  children: [
                    for (final a in proximas)
                      ListTile(
                        title: Text(a.nombre,
                            style:
                                const TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: Text(
                            '${diasSemana[a.dia - 1]} · ${pesos(a.planeadoCent)}'),
                        trailing: IconButton(
                          tooltip: 'Marcar como realizada',
                          icon: const Icon(Icons.check_circle_outline,
                              color: Paleta.verde),
                          onPressed: () async {
                            final ok = await estado.marcarActividad(
                                a.id, EstadoActividad.realizada);
                            if (ok && context.mounted) {
                              mostrarMensaje(context,
                                  'Marcada como realizada con el monto planeado');
                            }
                          },
                        ),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                              builder: (_) => ActividadDetalle(id: a.id)),
                        ),
                      ),
                  ],
                ),
              ),

            // ---- Gasto por categoría ----
            const SizedBox(height: 18),
            const Text('Gasto por categoría',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            const SizedBox(height: 10),
            if (porCategoria.isEmpty)
              const Tarjeta(
                child: Text(
                  'Aún no registras gastos. Toca «Nuevo gasto» para anotar el primero.',
                  style: TextStyle(color: Colors.black54),
                ),
              )
            else
              Tarjeta(
                child: Column(
                  children: [
                    for (final e in porCategoria)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Column(
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(estado.categoriaPorId(e.key).nombre),
                                Text(pesos(e.value),
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w700)),
                              ],
                            ),
                            const SizedBox(height: 4),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: LinearProgressIndicator(
                                value: gastado <= 0 ? 0 : e.value / gastado,
                                minHeight: 7,
                                backgroundColor: Paleta.fondo,
                                valueColor: AlwaysStoppedAnimation(
                                    estado.categoriaPorId(e.key).color),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),

            // ---- Gastos hormiga ----
            if (estado.hormigaCent > 0) ...[
              const SizedBox(height: 14),
              Tarjeta(
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.bug_report_outlined,
                      color: Paleta.ambar, size: 30),
                  title: Text('Gastos hormiga: ${pesos(estado.hormigaCent)}',
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: const Text('Toca para ver el detalle'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                        builder: (_) => const AntExpensesScreen()),
                  ),
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}
