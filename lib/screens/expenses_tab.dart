import 'package:flutter/material.dart';

import '../app_state.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/comunes.dart';

/// Abre el formulario para registrar un gasto.
Future<void> mostrarFormularioGasto(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => const _FormularioGasto(),
  );
}

/// Registro de gastos de la semana.
class ExpensesTab extends StatelessWidget {
  const ExpensesTab({super.key});

  String _fecha(DateTime f) {
    String dos(int n) => n.toString().padLeft(2, '0');
    return '${diasSemana[f.weekday - 1]} ${dos(f.hour)}:${dos(f.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: estado,
      builder: (context, _) {
        final gastos = estado.gastos;
        return Scaffold(
          backgroundColor: Colors.transparent,
          floatingActionButton: FloatingActionButton.extended(
            heroTag: null,
            onPressed: () => mostrarFormularioGasto(context),
            backgroundColor: Paleta.azulOscuro,
            foregroundColor: Colors.white,
            icon: const Icon(Icons.add),
            label: const Text('Nuevo gasto'),
          ),
          body: gastos.isEmpty
              ? const EstadoVacio(
                  icono: Icons.receipt_long_outlined,
                  texto:
                      'Todavía no hay gastos esta semana.\nToca «Nuevo gasto» para anotar el primero.',
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                  itemCount: gastos.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (context, i) {
                    final g = gastos[i];
                    final cat = estado.categoriaPorId(g.categoriaId);
                    return Dismissible(
                      key: ValueKey(g.id),
                      direction: DismissDirection.endToStart,
                      // Se borra en Supabase antes de quitarlo de la lista;
                      // si falla, la fila se queda.
                      confirmDismiss: (_) async {
                        final ok = await confirmar(
                          context,
                          '¿Eliminar este gasto?',
                          'Se quita «${g.concepto}» de la semana y cambia tu saldo.',
                          accion: 'Eliminar',
                        );
                        return ok && await estado.eliminarGasto(g.id);
                      },
                      background: Container(
                        alignment: Alignment.centerRight,
                        padding: const EdgeInsets.only(right: 20),
                        decoration: BoxDecoration(
                          color: Paleta.rojo,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: const Icon(Icons.delete, color: Colors.white),
                      ),
                      onDismissed: (_) =>
                          mostrarMensaje(context, 'Gasto eliminado'),
                      child: Tarjeta(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 10),
                        child: Row(
                          children: [
                            CircleAvatar(
                              backgroundColor: cat.color.withValues(alpha: 0.2),
                              child: Icon(cat.icono, color: cat.color),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(g.concepto,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w700)),
                                  Text(
                                    '${cat.nombre} · ${_fecha(g.fecha)}${g.esHormiga ? ' · hormiga' : ''}',
                                    style: const TextStyle(
                                        color: Colors.black54, fontSize: 12),
                                  ),
                                ],
                              ),
                            ),
                            Text(
                              '-${pesos(g.montoCent)}',
                              style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  color: Paleta.rojo),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        );
      },
    );
  }
}

class _FormularioGasto extends StatefulWidget {
  const _FormularioGasto();

  @override
  State<_FormularioGasto> createState() => _FormularioGastoState();
}

class _FormularioGastoState extends State<_FormularioGasto> {
  final _formKey = GlobalKey<FormState>();
  final _concepto = TextEditingController();
  final _monto = TextEditingController();
  late String _categoriaId = estado.categoriasActivas.first.id;
  bool _hormiga = false;

  @override
  void dispose() {
    _concepto.dispose();
    _monto.dispose();
    super.dispose();
  }

  bool _guardando = false;

  Future<void> _guardar() async {
    if (_guardando || !_formKey.currentState!.validate()) return;
    setState(() => _guardando = true);
    final ok = await estado.agregarGasto(
      _concepto.text.trim(),
      parsearCentavos(_monto.text)!,
      _categoriaId,
      hormiga: _hormiga,
    );
    if (!mounted) return;
    setState(() => _guardando = false);
    if (ok) {
      Navigator.pop(context);
    } else {
      mostrarMensaje(context, estado.ultimoError ?? 'No se pudo guardar.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final categorias = estado.categoriasActivas;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Nuevo gasto',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 14),
            TextFormField(
              controller: _concepto,
              textCapitalization: TextCapitalization.sentences,
              decoration:
                  decoracionCampo('Concepto', icono: Icons.edit_outlined)
                      .copyWith(fillColor: Paleta.fondo),
              validator: (v) => (v == null || v.trim().isEmpty)
                  ? 'Escribe en qué gastaste'
                  : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _monto,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: soloMonto,
              decoration: decoracionCampo('Monto',
                      icono: Icons.attach_money, prefijo: '\$ ')
                  .copyWith(fillColor: Paleta.fondo),
              validator: validarMonto,
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final c in categorias)
                  ChoiceChip(
                    label: Text(c.nombre),
                    selected: _categoriaId == c.id,
                    onSelected: (_) => setState(() => _categoriaId = c.id),
                  ),
              ],
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _hormiga,
              onChanged: (v) => setState(() => _hormiga = v),
              title: const Text('Es un gasto hormiga'),
              subtitle: const Text(
                  'También cuenta como hormiga si su categoría lo es o si no pasa del umbral que configures.'),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: FilledButton(
                onPressed: _guardando ? null : _guardar,
                child: Text(_guardando ? 'Guardando…' : 'Guardar gasto'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
