import 'package:flutter/material.dart';

import '../app_state.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/comunes.dart';

/// Ahorro: meta opcional (monto, porcentaje o ambos), progreso y
/// movimientos de aportación y retiro.
class SavingsTab extends StatelessWidget {
  const SavingsTab({super.key});

  Future<void> _editarMeta(BuildContext context) async {
    final meta = estado.meta;
    final nombre = TextEditingController(text: meta?.nombre ?? '');
    final objetivo = TextEditingController(
      text: meta?.montoMetaCent == null
          ? ''
          : (meta!.montoMetaCent! / 100).toStringAsFixed(2),
    );
    final porcentaje = TextEditingController(
      text: meta?.porcentajeAhorro == null
          ? ''
          : meta!.porcentajeAhorro!.toString(),
    );
    final formKey = GlobalKey<FormState>();
    final guardar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(meta == null ? 'Nueva meta de ahorro' : 'Editar meta'),
        content: SingleChildScrollView(
          child: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: nombre,
                  autofocus: true,
                  textCapitalization: TextCapitalization.sentences,
                  decoration:
                      const InputDecoration(labelText: '¿Para qué ahorras?'),
                  validator: (v) => (v == null || v.trim().isEmpty)
                      ? 'Ponle un nombre'
                      : null,
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: objetivo,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: soloMonto,
                  decoration: const InputDecoration(
                      labelText: 'Monto a juntar (opcional)',
                      prefixText: '\$ '),
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) return null;
                    return validarMonto(v);
                  },
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: porcentaje,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: soloMonto,
                  decoration: const InputDecoration(
                    labelText: '% del dinero libre por semana (opcional)',
                    suffixText: '%',
                  ),
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) return null;
                    final n = parsearMonto(v);
                    if (n == null || n <= 0 || n > 100) {
                      return 'Escribe un valor entre 1 y 100';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 8),
                const Text(
                  'Puedes usar un monto, un porcentaje o ambos. El porcentaje se aparta del dinero libre cada semana.',
                  style: TextStyle(fontSize: 12, color: Colors.black54),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () {
              if (!formKey.currentState!.validate()) return;
              if (objetivo.text.trim().isEmpty &&
                  porcentaje.text.trim().isEmpty) {
                mostrarMensaje(ctx, 'Indica un monto, un porcentaje o ambos');
                return;
              }
              Navigator.pop(ctx, true);
            },
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
    if (guardar == true) {
      await estado.guardarMeta(
        nombre.text.trim(),
        montoMetaCent: parsearCentavos(objetivo.text),
        porcentaje: parsearMonto(porcentaje.text),
      );
    }
    nombre.dispose();
    objetivo.dispose();
    porcentaje.dispose();
  }

  Future<void> _quitar(BuildContext context) async {
    final ok = await confirmar(
      context,
      '¿Quitar la meta?',
      'Se borra la meta y también sus movimientos de ahorro.',
      accion: 'Quitar',
    );
    if (ok) await estado.eliminarMeta();
  }

  void _nuevoMovimiento(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const _FormularioMovimiento(),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: estado,
      builder: (context, _) {
        final meta = estado.meta;
        if (meta == null) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.savings_outlined,
                      size: 64, color: Paleta.azulClaro),
                  const SizedBox(height: 12),
                  const Text(
                    'La meta de ahorro es opcional.\nCrea una si quieres apartar dinero cada semana.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        color: Colors.black54, fontSize: 15, height: 1.4),
                  ),
                  const SizedBox(height: 18),
                  FilledButton.icon(
                    onPressed: () => _editarMeta(context),
                    icon: const Icon(Icons.add),
                    label: const Text('Crear meta'),
                  ),
                ],
              ),
            ),
          );
        }

        final ahorrado = estado.ahorradoCent;
        final objetivo = meta.montoMetaCent;
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: degradadoAzul,
                borderRadius: BorderRadius.circular(22),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(meta.nombre,
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w800)),
                  const SizedBox(height: 6),
                  Text(
                    pesos(ahorrado),
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 36,
                        fontWeight: FontWeight.w900),
                  ),
                  if (objetivo != null) ...[
                    const SizedBox(height: 12),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: LinearProgressIndicator(
                        value: estado.avanceMeta,
                        minHeight: 10,
                        backgroundColor: Colors.white.withValues(alpha: 0.3),
                        valueColor: const AlwaysStoppedAnimation(Colors.white),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${(estado.avanceMeta * 100).round()}% de ${pesos(objetivo)}',
                      style: const TextStyle(color: Colors.white),
                    ),
                  ],
                  if (meta.porcentajeAhorro != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      'Reserva semanal: ${meta.porcentajeAhorro}% del dinero libre (${pesos(estado.reservaAhorroCent)} esta semana)',
                      style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.9),
                          fontSize: 13),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => _nuevoMovimiento(context),
                    icon: const Icon(Icons.swap_vert),
                    label: const Text('Nuevo movimiento'),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.outlined(
                  tooltip: 'Editar meta',
                  onPressed: () => _editarMeta(context),
                  icon: const Icon(Icons.edit_outlined),
                ),
                const SizedBox(width: 4),
                IconButton.outlined(
                  tooltip: 'Quitar meta',
                  onPressed: () => _quitar(context),
                  icon: const Icon(Icons.delete_outline),
                ),
              ],
            ),
            const SizedBox(height: 18),
            const Text('Movimientos',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            const SizedBox(height: 10),
            if (estado.movimientos.isEmpty)
              const Tarjeta(
                child: Text(
                  'Todavía no registras aportaciones ni retiros.',
                  style: TextStyle(color: Colors.black54),
                ),
              )
            else
              for (final m in estado.movimientos)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Tarjeta(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 10),
                    child: Row(
                      children: [
                        Icon(
                          m.tipo == TipoMovimiento.aportacion
                              ? Icons.arrow_circle_up
                              : Icons.arrow_circle_down,
                          color: m.tipo == TipoMovimiento.aportacion
                              ? Paleta.verde
                              : Paleta.rojo,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(m.tipo.nombre,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w700)),
                              Text(
                                m.nota.isEmpty
                                    ? fechaCorta(m.fecha)
                                    : '${fechaCorta(m.fecha)} · ${m.nota}',
                                style: const TextStyle(
                                    color: Colors.black54, fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          '${m.tipo == TipoMovimiento.aportacion ? '+' : '-'}${pesos(m.montoCent)}',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            color: m.tipo == TipoMovimiento.aportacion
                                ? Paleta.verde
                                : Paleta.rojo,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
          ],
        );
      },
    );
  }
}

class _FormularioMovimiento extends StatefulWidget {
  const _FormularioMovimiento();

  @override
  State<_FormularioMovimiento> createState() => _FormularioMovimientoState();
}

class _FormularioMovimientoState extends State<_FormularioMovimiento> {
  final _formKey = GlobalKey<FormState>();
  final _monto = TextEditingController();
  final _nota = TextEditingController();
  TipoMovimiento _tipo = TipoMovimiento.aportacion;
  DateTime _fecha = DateTime.now();

  @override
  void dispose() {
    _monto.dispose();
    _nota.dispose();
    super.dispose();
  }

  Future<void> _elegirFecha() async {
    final f = await showDatePicker(
      context: context,
      initialDate: _fecha,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 1)),
    );
    if (f != null) setState(() => _fecha = f);
  }

  Future<void> _guardar() async {
    if (!_formKey.currentState!.validate()) return;
    final cent = parsearCentavos(_monto.text)!;
    if (_tipo == TipoMovimiento.retiro) {
      final ok = await confirmar(
        context,
        '¿Registrar el retiro?',
        'Se descuentan ${pesos(cent)} de lo que llevas ahorrado.',
      );
      if (!ok || !mounted) return;
    }
    final error = await estado.registrarMovimiento(
        _tipo, cent, _fecha, _nota.text.trim());
    if (!mounted) return;
    if (error != null) {
      mostrarMensaje(context, error);
      return;
    }
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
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
            const Text('Nuevo movimiento',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 14),
            SegmentedButton<TipoMovimiento>(
              segments: [
                for (final t in TipoMovimiento.values)
                  ButtonSegment(value: t, label: Text(t.nombre)),
              ],
              selected: {_tipo},
              onSelectionChanged: (s) => setState(() => _tipo = s.first),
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
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _elegirFecha,
              icon: const Icon(Icons.calendar_today_outlined),
              label: Text('Fecha: ${fechaCorta(_fecha)}'),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _nota,
              decoration: decoracionCampo('Nota (opcional)',
                      icono: Icons.notes_outlined)
                  .copyWith(fillColor: Paleta.fondo),
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: FilledButton(
                onPressed: _guardar,
                child: const Text('Guardar movimiento'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
