import 'package:flutter/material.dart';

import '../app_state.dart';
import '../screens/activities_tab.dart';
import '../screens/ant_expenses_screen.dart';
import '../screens/categories_screen.dart';
import '../screens/expenses_tab.dart';
import '../screens/fixed_expenses_screen.dart';
import '../theme.dart';
import 'comunes.dart';

/// Accesos a las pantallas de la semana. Aparece en Inicio y en
/// Presupuesto semanal, porque ya no están en la barra inferior.
class AccesosSemana extends StatelessWidget {
  const AccesosSemana({super.key});

  @override
  Widget build(BuildContext context) {
    final opciones = <(IconData, String, String, Widget Function())>[
      (
        Icons.receipt_long_outlined,
        'Gastos',
        '${estado.gastos.length} esta semana',
        () => const PantallaConTitulo(titulo: 'Gastos', child: ExpensesTab()),
      ),
      (
        Icons.event_note_outlined,
        'Actividades',
        '${estado.actividadesPendientes} pendientes',
        () => const PantallaConTitulo(
            titulo: 'Actividades', child: ActivitiesTab()),
      ),
      (
        Icons.category_outlined,
        'Categorías',
        '${estado.categoriasActivas.length} activas',
        () => const CategoriesScreen(),
      ),
      (
        Icons.push_pin_outlined,
        'Gastos fijos',
        '${estado.fijos.length} registrados',
        () => const FixedExpensesScreen(),
      ),
      (
        Icons.bug_report_outlined,
        'Gastos hormiga',
        pesos(estado.hormigaCent),
        () => const AntExpensesScreen(),
      ),
    ];
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final (icono, titulo, detalle, pantalla) in opciones)
          SizedBox(
            width: 150,
            child: Tarjeta(
              padding: EdgeInsets.zero,
              child: InkWell(
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => pantalla()),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(icono, color: Paleta.azulOscuro),
                      const SizedBox(height: 6),
                      Text(titulo,
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                      Text(detalle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: Colors.black54, fontSize: 12)),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
