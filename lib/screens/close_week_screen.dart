import 'package:flutter/material.dart';

import '../app_state.dart';
import '../theme.dart';
import '../widgets/comunes.dart';
import 'history_screen.dart';

/// Cierre y reinicio del presupuesto: se revisa la semana, se confirma y
/// arranca la siguiente sin borrar lo anterior.
class CloseWeekScreen extends StatefulWidget {
  const CloseWeekScreen({super.key});

  @override
  State<CloseWeekScreen> createState() => _CloseWeekScreenState();
}

class _CloseWeekScreenState extends State<CloseWeekScreen> {
  late final TextEditingController _nuevo = TextEditingController(
    text: (estado.ingresoCent / 100).toStringAsFixed(2),
  );
  final _formKey = GlobalKey<FormState>();

  @override
  void dispose() {
    _nuevo.dispose();
    super.dispose();
  }

  Future<void> _cerrar() async {
    if (!_formKey.currentState!.validate()) return;
    final pendientes = estado.actividadesPendientes;
    final ok = await confirmar(
      context,
      '¿Cerrar la semana?',
      pendientes > 0
          ? 'Tienes $pendientes actividad(es) pendiente(s); quedan en el historial como pendientes y no pasan a la siguiente semana. La semana cerrada ya no se puede editar.'
          : 'La semana se guarda en el historial y ya no se puede editar. Empieza una nueva.',
      accion: 'Cerrar semana',
    );
    if (!ok || !mounted) return;
    final cerrada = await estado.cerrarSemana(
        nuevoIngresoCent: parsearCentavos(_nuevo.text));
    if (!mounted) return;
    if (!cerrada) {
      mostrarMensaje(
          context, estado.ultimoError ?? 'No se pudo cerrar la semana.');
      return;
    }
    Navigator.pop(context);
    mostrarMensaje(context, 'Semana cerrada. Ya empezó la siguiente.');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Cerrar semana',
            style: TextStyle(fontWeight: FontWeight.w800)),
        backgroundColor: Paleta.azulOscuro,
        foregroundColor: Colors.white,
      ),
      body: ListenableBuilder(
        listenable: estado,
        builder: (context, _) {
          final resumen = estado.resumenActual();
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                'Semana ${rangoSemana(resumen.inicio, resumen.fin)}',
                style:
                    const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              const Text('Revisa los totales antes de cerrar.',
                  style: TextStyle(color: Colors.black54)),
              const SizedBox(height: 12),
              WeekSummaryView(semana: resumen),
              const SizedBox(height: 18),
              const Text('Siguiente semana',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              Form(
                key: _formKey,
                child: TextFormField(
                  controller: _nuevo,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: soloMonto,
                  decoration: decoracionCampo('Dinero para la nueva semana',
                      icono: Icons.attach_money, prefijo: '\$ '),
                  validator: validarMonto,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Los gastos fijos y la meta de ahorro se conservan. Las actividades y los gastos sueltos empiezan en blanco.',
                style: TextStyle(color: Colors.black54, fontSize: 12),
              ),
              const SizedBox(height: 18),
              SizedBox(
                height: 50,
                child: FilledButton.icon(
                  onPressed: _cerrar,
                  icon: const Icon(Icons.lock_outline),
                  label: const Text('Cerrar y empezar nueva semana'),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
