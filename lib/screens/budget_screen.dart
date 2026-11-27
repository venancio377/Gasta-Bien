import 'package:flutter/material.dart';

import '../app_state.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/accesos.dart';
import '../widgets/comunes.dart';
import 'fixed_expenses_screen.dart';

/// Presupuesto semanal: dinero de la semana, fechas y gastos fijos que cuentan.
class BudgetScreen extends StatefulWidget {
  const BudgetScreen({super.key});

  @override
  State<BudgetScreen> createState() => _BudgetScreenState();
}

class _BudgetScreenState extends State<BudgetScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _ingreso = TextEditingController(
    text: estado.ingresoCent == 0
        ? ''
        : (estado.ingresoCent / 100).toStringAsFixed(2),
  );

  @override
  void dispose() {
    _ingreso.dispose();
    super.dispose();
  }

  Future<void> _elegirInicio() async {
    final f = await showDatePicker(
      context: context,
      initialDate: estado.inicioSemana,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      helpText: 'Primer día de la semana',
    );
    if (f != null) await estado.definirInicioSemana(f);
  }

  Future<void> _guardar() async {
    if (!_formKey.currentState!.validate()) return;
    final nuevo = parsearCentavos(_ingreso.text)!;
    if (estado.gastadoCent > 0 && nuevo != estado.ingresoCent) {
      final ok = await confirmar(
        context,
        '¿Cambiar el presupuesto?',
        'Ya hay gastos registrados esta semana. Tu saldo se recalcula con el nuevo monto.',
      );
      if (!ok || !mounted) return;
    }
    final ok = await estado.definirPresupuestoCent(nuevo);
    if (!mounted) return;
    mostrarMensaje(
        context,
        ok
            ? 'Presupuesto guardado'
            : estado.ultimoError ?? 'No se pudo guardar.');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Presupuesto semanal',
            style: TextStyle(fontWeight: FontWeight.w800)),
        backgroundColor: Paleta.azulOscuro,
        foregroundColor: Colors.white,
      ),
      body: ListenableBuilder(
        listenable: estado,
        builder: (context, _) {
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Form(
                key: _formKey,
                child: TextFormField(
                  controller: _ingreso,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: soloMonto,
                  decoration: decoracionCampo('Dinero para la semana',
                      icono: Icons.attach_money, prefijo: '\$ '),
                  validator: validarMonto,
                ),
              ),
              const SizedBox(height: 12),
              Tarjeta(
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading:
                      const Icon(Icons.date_range, color: Paleta.azulOscuro),
                  title: Text(
                      rangoSemana(estado.inicioSemana, estado.finSemana),
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(
                      'Empieza el ${diasSemana[estado.inicioSemana.weekday - 1].toLowerCase()} · ${estado.estadoSemana.nombre}'),
                  trailing: TextButton(
                    onPressed: _elegirInicio,
                    child: const Text('Cambiar'),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Tarjeta(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Gastos fijos de la semana',
                            style: TextStyle(fontWeight: FontWeight.w800)),
                        TextButton(
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute(
                                builder: (_) => const FixedExpensesScreen()),
                          ),
                          child: const Text('Administrar'),
                        ),
                      ],
                    ),
                    if (estado.fijosAplicables.isEmpty)
                      const Text('Ningún gasto fijo aplica esta semana.',
                          style: TextStyle(color: Colors.black54))
                    else
                      for (final f in estado.fijosAplicables)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 3),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(f.nombre),
                              Text(pesos(f.montoCent),
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w700)),
                            ],
                          ),
                        ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Tarjeta(
                child: Column(
                  children: [
                    _fila('Dinero para la semana', pesos(estado.ingresoCent)),
                    _fila('Gastos fijos', '-${pesos(estado.fijosCent)}'),
                    const Divider(),
                    _fila('Dinero libre', pesos(estado.dineroLibreCent),
                        fuerte: true),
                    if (estado.reservaAhorroCent > 0)
                      _fila('Ahorro reservado',
                          '-${pesos(estado.reservaAhorroCent)}'),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              SizedBox(
                height: 50,
                child: FilledButton(
                  onPressed: _guardar,
                  child: const Text('Guardar presupuesto'),
                ),
              ),
              const SizedBox(height: 18),
              const Text('Tu semana',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              const AccesosSemana(),
            ],
          );
        },
      ),
    );
  }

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
}
