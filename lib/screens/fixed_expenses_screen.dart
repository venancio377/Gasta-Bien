import 'package:flutter/material.dart';

import '../app_state.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/comunes.dart';

/// Gastos fijos: crear, editar, activar o desactivar.
class FixedExpensesScreen extends StatelessWidget {
  const FixedExpensesScreen({super.key});

  void _formulario(BuildContext context, {GastoFijo? fijo}) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _FormularioFijo(fijo: fijo),
    );
  }

  String _detalle(GastoFijo f) {
    switch (f.periodicidad) {
      case Periodicidad.semanal:
        return 'Semanal · ${diasSemana[f.diaCobro - 1]}';
      case Periodicidad.quincenal:
        return 'Quincenal · días ${f.diaCobro} y ${f.diaCobro + 15}';
      case Periodicidad.mensual:
        return 'Mensual · día ${f.diaCobro}';
      case Periodicidad.otra:
        return 'Otra periodicidad · se cuenta cada semana mientras esté activo';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Gastos fijos',
            style: TextStyle(fontWeight: FontWeight.w800)),
        backgroundColor: Paleta.azulOscuro,
        foregroundColor: Colors.white,
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: null,
        onPressed: () => _formulario(context),
        backgroundColor: Paleta.azulOscuro,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Nuevo gasto fijo'),
      ),
      body: ListenableBuilder(
        listenable: estado,
        builder: (context, _) {
          if (estado.fijos.isEmpty) {
            return const EstadoVacio(
              icono: Icons.push_pin_outlined,
              texto:
                  'Aquí van la renta, el internet o cualquier pago que se repite.\nSe restan del presupuesto solo en las semanas que les tocan.',
            );
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
            children: [
              Tarjeta(
                child: Text(
                  'Esta semana (${rangoSemana(estado.inicioSemana, estado.finSemana)}) se descuentan ${pesos(estado.fijosCent)} de gastos fijos.',
                  style: const TextStyle(height: 1.4),
                ),
              ),
              const SizedBox(height: 12),
              for (final f in estado.fijos)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Tarjeta(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    child: ListTile(
                      title: Text(
                        f.nombre,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: f.activo ? null : Colors.black38,
                        ),
                      ),
                      subtitle: Text(
                          '${pesos(f.montoCent)} · ${_detalle(f)}${f.activo ? '' : ' · Desactivado'}'),
                      onTap: () => _formulario(context, fijo: f),
                      trailing: Switch(
                        value: f.activo,
                        onChanged: (_) => estado.alternarFijo(f.id),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _FormularioFijo extends StatefulWidget {
  const _FormularioFijo({this.fijo});

  final GastoFijo? fijo;

  @override
  State<_FormularioFijo> createState() => _FormularioFijoState();
}

class _FormularioFijoState extends State<_FormularioFijo> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nombre;
  late final TextEditingController _monto;
  late Periodicidad _periodicidad;
  late int _dia;

  @override
  void initState() {
    super.initState();
    final f = widget.fijo;
    _nombre = TextEditingController(text: f?.nombre ?? '');
    _monto = TextEditingController(
        text: f == null ? '' : (f.montoCent / 100).toStringAsFixed(2));
    _periodicidad = f?.periodicidad ?? Periodicidad.semanal;
    _dia = f?.diaCobro ?? 1;
  }

  @override
  void dispose() {
    _nombre.dispose();
    _monto.dispose();
    super.dispose();
  }

  Future<void> _guardar() async {
    if (!_formKey.currentState!.validate()) return;
    final cent = parsearCentavos(_monto.text)!;
    final f = widget.fijo;
    final ok = f == null
        ? await estado.agregarFijo(
            _nombre.text.trim(), cent, _periodicidad, _dia)
        : await estado.editarFijo(
            f.id, _nombre.text.trim(), cent, _periodicidad, _dia);
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context);
    } else {
      mostrarMensaje(context, estado.ultimoError ?? 'No se pudo guardar.');
    }
  }

  Future<void> _eliminar() async {
    final f = widget.fijo;
    if (f == null) return;
    final ok = await confirmar(
      context,
      '¿Eliminar el gasto fijo?',
      'Se quita «${f.nombre}» y deja de restarse del presupuesto. Si solo lo quieres pausar, desactívalo.',
      accion: 'Eliminar',
    );
    if (!ok || !mounted) return;
    if (await estado.eliminarFijo(f.id) && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final esSemanal = _periodicidad == Periodicidad.semanal;
    final esOtra = _periodicidad == Periodicidad.otra;
    final maxDia = esSemanal ? 7 : 15;
    if (_dia > maxDia) _dia = 1;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
          20, 0, 20, MediaQuery.of(context).viewInsets.bottom + 20),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.fijo == null ? 'Nuevo gasto fijo' : 'Editar gasto fijo',
                style:
                    const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 14),
            TextFormField(
              controller: _nombre,
              textCapitalization: TextCapitalization.sentences,
              decoration:
                  decoracionCampo('Nombre', icono: Icons.push_pin_outlined)
                      .copyWith(fillColor: Paleta.fondo),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Escribe el nombre' : null,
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
            DropdownButtonFormField<Periodicidad>(
              initialValue: _periodicidad,
              decoration: decoracionCampo('Periodicidad', icono: Icons.repeat)
                  .copyWith(fillColor: Paleta.fondo),
              items: [
                for (final p in Periodicidad.values)
                  DropdownMenuItem(value: p, child: Text(p.nombre)),
              ],
              onChanged: (v) =>
                  setState(() => _periodicidad = v ?? _periodicidad),
            ),
            if (!esOtra) ...[
              const SizedBox(height: 12),
              DropdownButtonFormField<int>(
                initialValue: _dia,
                decoration: decoracionCampo(
                        esSemanal ? 'Día de la semana' : 'Día del mes',
                        icono: Icons.calendar_today_outlined)
                    .copyWith(fillColor: Paleta.fondo),
                items: [
                  for (var i = 1; i <= maxDia; i++)
                    DropdownMenuItem(
                      value: i,
                      child: Text(esSemanal ? diasSemana[i - 1] : 'Día $i'),
                    ),
                ],
                onChanged: (v) => setState(() => _dia = v ?? _dia),
              ),
            ],
            const SizedBox(height: 10),
            Text(
              switch (_periodicidad) {
                Periodicidad.semanal => 'Se descuenta todas las semanas.',
                Periodicidad.quincenal =>
                  'Se descuenta en las semanas que incluyen el día $_dia o el ${_dia + 15} del mes.',
                Periodicidad.mensual =>
                  'Se descuenta solo en la semana que incluye el día $_dia del mes.',
                Periodicidad.otra =>
                  'Sin regla automática: se descuenta cada semana mientras esté activo. Desactívalo cuando no toque.',
              },
              style: const TextStyle(color: Colors.black54, fontSize: 12),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: FilledButton(
                onPressed: _guardar,
                child: const Text('Guardar'),
              ),
            ),
            if (widget.fijo != null)
              Center(
                child: TextButton(
                  onPressed: _eliminar,
                  child: const Text('Eliminar gasto fijo'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
