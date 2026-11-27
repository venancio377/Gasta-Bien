import 'package:flutter/material.dart';

import '../app_state.dart';
import '../theme.dart';
import 'budget_screen.dart';
import 'history_screen.dart';
import 'profile_screen.dart';
import 'savings_tab.dart';
import 'summary_tab.dart';

/// Contenedor principal con la barra inferior: Inicio, Historial, Ahorro y
/// Perfil. Gastos, actividades, categorías, gastos fijos y gastos hormiga se
/// abren desde Inicio y desde Presupuesto semanal.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _indice = 0;

  static const _titulos = [
    'Inicio',
    'Historial de semanas',
    'Ahorro',
    'Perfil y ajustes',
  ];

  static const _paginas = <Widget>[
    SummaryTab(),
    HistoryScreen(conBarra: false),
    SavingsTab(),
    ProfileScreen(conBarra: false),
  ];

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: estado,
      builder: (context, _) {
        return Scaffold(
          appBar: AppBar(
            title: Text(
              _titulos[_indice],
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            backgroundColor: Paleta.azulOscuro,
            foregroundColor: Colors.white,
            actions: [
              IconButton(
                tooltip: 'Presupuesto semanal',
                icon: const Icon(Icons.account_balance_wallet_outlined),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const BudgetScreen()),
                ),
              ),
            ],
          ),
          body: IndexedStack(index: _indice, children: _paginas),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _indice,
            onDestinationSelected: (i) => setState(() => _indice = i),
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.dashboard_outlined),
                selectedIcon: Icon(Icons.dashboard),
                label: 'Inicio',
              ),
              NavigationDestination(
                icon: Icon(Icons.history),
                selectedIcon: Icon(Icons.history_toggle_off),
                label: 'Historial',
              ),
              NavigationDestination(
                icon: Icon(Icons.savings_outlined),
                selectedIcon: Icon(Icons.savings),
                label: 'Ahorro',
              ),
              NavigationDestination(
                icon: Icon(Icons.person_outline),
                selectedIcon: Icon(Icons.person),
                label: 'Perfil',
              ),
            ],
          ),
        );
      },
    );
  }
}
