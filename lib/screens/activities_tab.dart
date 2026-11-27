import 'package:flutter/material.dart';

import '../app_state.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/comunes.dart';

/// Abre el formulario para crear o editar una actividad.
Future<void> mostrarFormularioActividad(BuildContext context,
    {Actividad? actividad}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _FormularioActividad(actividad: actividad),
  );
}

Color _colorEstado(EstadoActividad e) {
  switch (e) {
    case EstadoActividad.pendiente:
      return Paleta.ambar;
    case EstadoActividad.realizada:
      return Paleta.verde;
    case EstadoActividad.omitida:
      return Colors.black45;
  }
}

/// Lista de actividades de la semana con filtros por día, categoría y estado.
class ActivitiesTab extends StatefulWidget {
  const ActivitiesTab({super.key});

  @override
  State<ActivitiesTab> createState() => _ActivitiesTabState();
}

class _ActivitiesTabState extends State<ActivitiesTab> {
  int? _dia;
  String? _categoriaId;
  EstadoActividad? _estado;

  bool _pasaFiltro(Actividad a) {
    if (_dia != null && a.dia != _dia) return false;
    if (_categoriaId != null && a.categoriaId != _categoriaId) return false;
    if (_estado != null && a.estado != _estado) return false;
    return true;
  }

  Widget _filtros() {
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: DropdownButtonFormField<int?>(
                initialValue: _dia,
                isExpanded: true,
                decoration: decoracionCampo('Día'),
                items: [
                  const DropdownMenuItem<int?>(
                      value: null, child: Text('Todos')),
                  for (var i = 1; i <= 7; i++)
                    DropdownMenuItem<int?>(
                        value: i, child: Text(diasSemana[i - 1])),
                ],
                onChanged: (v) => setState(() => _dia = v),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: DropdownButtonFormField<EstadoActividad?>(
                initialValue: _estado,
                isExpanded: true,
                decoration: decoracionCampo('Estado'),
                items: [
                  const DropdownMenuItem<EstadoActividad?>(
                      value: null, child: Text('Todos')),
                  for (final e in EstadoActividad.values)
                    DropdownMenuItem<EstadoActividad?>(
                        value: e, child: Text(e.nombre)),
                ],
                onChanged: (v) => setState(() => _estado = v),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        DropdownButtonFormField<String?>(
          initialValue: _categoriaId,
          isExpanded: true,
          decoration: decoracionCampo('Categoría'),
          items: [
            const DropdownMenuItem<String?>(value: null, child: Text('Todas')),
            for (final c in estado.categorias)
              DropdownMenuItem<String?>(value: c.id, child: Text(c.nombre)),
          ],
          onChanged: (v) => setState(() => _categoriaId = v),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: estado,
      builder: (context, _) {
        final visibles = estado.actividades.where(_pasaFiltro).toList();
        final pendiente = estado.pendienteCent;
        final alcanza = pendiente <= estado.disponibleCent;

        return Scaffold(
          backgroundColor: Colors.transparent,
          floatingActionButton: FloatingActionButton.extended(
            heroTag: null,
            onPressed: () => mostrarFormularioActividad(context),
            backgroundColor: Paleta.azulOscuro,
            foregroundColor: Colors.white,
            icon: const Icon(Icons.add),
            label: const Text('Nueva actividad'),
          ),
          body: estado.actividades.isEmpty
              ? const EstadoVacio(
                  icono: Icons.event_note_outlined,
                  texto:
                      'Planea tus salidas, comidas fuera o pasajes de la semana y mira si te alcanza.',
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                  children: [
                    Tarjeta(
                      child: Row(
                        children: [
                          Icon(
                            alcanza
                                ? Icons.check_circle_outline
                                : Icons.warning_amber_rounded,
                            color: alcanza ? Paleta.verde : Paleta.ambar,
                            size: 30,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              alcanza
                                  ? 'Pendiente por gastar: ${pesos(pendiente)}. Tu saldo es ${pesos(estado.disponibleCent)}.'
                                  : 'Pendiente por gastar: ${pesos(pendiente)}. Te faltan ${pesos(pendiente - estado.disponibleCent)}.',
                              style: const TextStyle(height: 1.35),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    _filtros(),
                    const SizedBox(height: 14),
                    if (visibles.isEmpty)
                      const Tarjeta(
                        child: Text('Ninguna actividad cumple con los filtros.',
                            style: TextStyle(color: Colors.black54)),
                      ),
                    for (final a in visibles)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: _TarjetaActividad(actividad: a),
                      ),
                  ],
                ),
        );
      },
    );
  }
}

class _TarjetaActividad extends StatelessWidget {
  const _TarjetaActividad({required this.actividad});

  final Actividad actividad;

  @override
  Widget build(BuildContext context) {
    final a = actividad;
    final cat = estado.categoriaPorId(a.categoriaId);
    final tachado = a.estado != EstadoActividad.pendiente;
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => ActividadDetalle(id: a.id)),
      ),
      child: Tarjeta(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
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
                  Text(
                    a.nombre,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      decoration: tachado ? TextDecoration.lineThrough : null,
                      color: tachado ? Colors.black45 : null,
                    ),
                  ),
                  Text(
                    '${diasSemana[a.dia - 1]} · ${cat.nombre} · ${pesos(a.planeadoCent)}',
                    style: const TextStyle(color: Colors.black54, fontSize: 12),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: _colorEstado(a.estado).withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                a.estado.nombre,
                style: TextStyle(
                  color: _colorEstado(a.estado),
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Detalle de una actividad y registro del monto realmente gastado.
class ActividadDetalle extends StatelessWidget {
  const ActividadDetalle({super.key, required this.id});

  final String id;

  Future<void> _marcarRealizada(BuildContext context, Actividad a) async {
    final controlador = TextEditingController(
      text: ((a.realCent ?? a.planeadoCent) / 100).toStringAsFixed(2),
    );
    final formKey = GlobalKey<FormState>();
    final guardar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Cuánto gastaste en realidad?'),
        content: Form(
          key: formKey,
          child: TextFormField(
            controller: controlador,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: soloMonto,
            decoration: InputDecoration(
              prefixText: '\$ ',
              helperText: 'Planeado: ${pesos(a.planeadoCent)}',
            ),
            validator: validarMonto,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () {
              if (formKey.currentState!.validate()) Navigator.pop(ctx, true);
            },
            child: const Text('Marcar realizada'),
          ),
        ],
      ),
    );
    if (guardar == true) {
      await estado.marcarActividad(a.id, EstadoActividad.realizada,
          realCent: parsearCentavos(controlador.text));
    }
    controlador.dispose();
  }

  Future<void> _cambiarEstado(
      BuildContext context, Actividad a, EstadoActividad nuevo) async {
    // Quitar un gasto real ya registrado cambia el saldo: se confirma.
    if (a.realizada) {
      final ok = await confirmar(
        context,
        '¿Cambiar el estado?',
        'Se descarta el gasto real de ${pesos(a.realCent ?? 0)} y cambia tu saldo.',
      );
      if (!ok) return;
    }
    await estado.marcarActividad(a.id, nuevo);
  }

  Future<void> _eliminar(BuildContext context, Actividad a) async {
    final ok = await confirmar(
      context,
      '¿Eliminar la actividad?',
      a.realizada
          ? 'Tiene un gasto real de ${pesos(a.realCent ?? 0)} que también se quita de tu saldo.'
          : 'Se quita «${a.nombre}» de la semana.',
      accion: 'Eliminar',
    );
    if (!ok || !context.mounted) return;
    if (await estado.eliminarActividad(a.id) && context.mounted) {
      Navigator.pop(context);
    }
  }

  Widget _fila(String etiqueta, String valor) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(etiqueta, style: const TextStyle(color: Colors.black54)),
            Text(valor, style: const TextStyle(fontWeight: FontWeight.w700)),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: estado,
      builder: (context, _) {
        final lista = estado.actividades.where((x) => x.id == id).toList();
        if (lista.isEmpty) {
          return Scaffold(
            appBar: AppBar(title: const Text('Actividad')),
            body: const EstadoVacio(
              icono: Icons.event_busy,
              texto: 'Esta actividad ya no existe.',
            ),
          );
        }
        final a = lista.first;
        final cat = estado.categoriaPorId(a.categoriaId);
        return Scaffold(
          appBar: AppBar(
            title: const Text('Detalle de actividad',
                style: TextStyle(fontWeight: FontWeight.w800)),
            backgroundColor: Paleta.azulOscuro,
            foregroundColor: Colors.white,
            actions: [
              IconButton(
                tooltip: 'Editar',
                icon: const Icon(Icons.edit_outlined),
                onPressed: () =>
                    mostrarFormularioActividad(context, actividad: a),
              ),
              IconButton(
                tooltip: 'Eliminar',
                icon: const Icon(Icons.delete_outline),
                onPressed: () => _eliminar(context, a),
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Tarjeta(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(a.nombre,
                        style: const TextStyle(
                            fontSize: 20, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 8),
                    _fila('Día', diasSemana[a.dia - 1]),
                    _fila('Categoría', cat.nombre),
                    _fila('Estado', a.estado.nombre),
                    _fila('Monto planeado', pesos(a.planeadoCent)),
                    _fila(
                      'Monto real',
                      a.realCent == null ? 'Sin registrar' : pesos(a.realCent!),
                    ),
                    if (a.realCent != null)
                      _fila(
                        'Diferencia',
                        pesos(a.realCent! - a.planeadoCent),
                      ),
                    if (a.esHormiga) _fila('Gasto hormiga', 'Sí'),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: () => _marcarRealizada(context, a),
                icon: const Icon(Icons.check),
                label: Text(a.realizada
                    ? 'Corregir monto real'
                    : 'Marcar como realizada y registrar gasto'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: a.estado == EstadoActividad.pendiente
                    ? null
                    : () =>
                        _cambiarEstado(context, a, EstadoActividad.pendiente),
                icon: const Icon(Icons.schedule),
                label: const Text('Dejar pendiente'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: a.estado == EstadoActividad.omitida
                    ? null
                    : () => _cambiarEstado(context, a, EstadoActividad.omitida),
                icon: const Icon(Icons.not_interested),
                label: const Text('Omitir'),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _FormularioActividad extends StatefulWidget {
  const _FormularioActividad({this.actividad});

  final Actividad? actividad;

  @override
  State<_FormularioActividad> createState() => _FormularioActividadState();
}

class _FormularioActividadState extends State<_FormularioActividad> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nombre;
  late final TextEditingController _costo;
  late int _dia;
  late String _categoriaId;
  late bool _hormiga;

  bool get _edita => widget.actividad != null;

  @override
  void initState() {
    super.initState();
    final a = widget.actividad;
    _nombre = TextEditingController(text: a?.nombre ?? '');
    _costo = TextEditingController(
      text: a == null ? '' : (a.planeadoCent / 100).toStringAsFixed(2),
    );
    _dia = a?.dia ?? DateTime.now().weekday;
    _categoriaId = a?.categoriaId ?? estado.categoriasActivas.first.id;
    _hormiga = a?.esHormiga ?? false;
  }

  /// Solo una actividad realizada tiene monto real que corregir.
  late final TextEditingController _real = TextEditingController(
    text: widget.actividad?.realCent == null
        ? ''
        : (widget.actividad!.realCent! / 100).toStringAsFixed(2),
  );

  bool get _realizada => widget.actividad?.realizada ?? false;

  @override
  void dispose() {
    _nombre.dispose();
    _costo.dispose();
    _real.dispose();
    super.dispose();
  }

  Future<void> _guardar() async {
    if (!_formKey.currentState!.validate()) return;
    final cent = parsearCentavos(_costo.text)!;
    final a = widget.actividad;
    final bool ok;
    if (a == null) {
      ok = await estado.agregarActividad(
          _nombre.text.trim(), _dia, cent, _categoriaId,
          hormiga: _hormiga);
    } else {
      final real = _realizada ? parsearCentavos(_real.text) : null;
      // Si ya se gastó, cambiar monto real, categoría o marca de hormiga
      // mueve el saldo y los totales: se pide confirmación.
      if (estado.cambioAfectaGastoReal(a.id,
          categoriaId: _categoriaId, hormiga: _hormiga, realCent: real)) {
        final ok = await confirmar(
          context,
          '¿Cambiar una actividad ya realizada?',
          'Este cambio modifica el gasto real registrado '
              '(${pesos(a.realCent ?? 0)}${real != null && real != a.realCent ? ' → ${pesos(real)}' : ''}) '
              'y se recalculan tu saldo y tus totales.',
          accion: 'Guardar cambios',
        );
        if (!ok || !mounted) return;
      }
      ok = await estado.editarActividad(
          a.id, _nombre.text.trim(), _dia, cent, _categoriaId, _hormiga,
          realCent: real);
    }
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context);
    } else {
      mostrarMensaje(context, estado.ultimoError ?? 'No se pudo guardar.');
    }
  }

  @override
  Widget build(BuildContext context) {
    // Al editar se conserva la categoría aunque ya esté desactivada.
    final categorias = [
      for (final c in estado.categorias)
        if (c.activa || c.id == _categoriaId) c,
    ];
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
            Text(_edita ? 'Editar actividad' : 'Nueva actividad',
                style:
                    const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 14),
            TextFormField(
              controller: _nombre,
              textCapitalization: TextCapitalization.sentences,
              decoration:
                  decoracionCampo('Actividad', icono: Icons.event_outlined)
                      .copyWith(fillColor: Paleta.fondo),
              validator: (v) => (v == null || v.trim().isEmpty)
                  ? 'Escribe la actividad'
                  : null,
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<int>(
              initialValue: _dia,
              decoration:
                  decoracionCampo('Día', icono: Icons.calendar_today_outlined)
                      .copyWith(fillColor: Paleta.fondo),
              items: [
                for (var i = 1; i <= 7; i++)
                  DropdownMenuItem(value: i, child: Text(diasSemana[i - 1])),
              ],
              onChanged: (v) => setState(() => _dia = v ?? _dia),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _categoriaId,
              decoration:
                  decoracionCampo('Categoría', icono: Icons.category_outlined)
                      .copyWith(fillColor: Paleta.fondo),
              items: [
                for (final c in categorias)
                  DropdownMenuItem(value: c.id, child: Text(c.nombre)),
              ],
              onChanged: (v) =>
                  setState(() => _categoriaId = v ?? _categoriaId),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _costo,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: soloMonto,
              decoration: decoracionCampo('Monto planeado',
                      icono: Icons.attach_money, prefijo: '\$ ')
                  .copyWith(fillColor: Paleta.fondo),
              validator: validarMonto,
            ),
            if (_realizada) ...[
              const SizedBox(height: 12),
              TextFormField(
                controller: _real,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: soloMonto,
                decoration: decoracionCampo('Monto real (ya realizada)',
                        icono: Icons.receipt_long_outlined, prefijo: '\$ ')
                    .copyWith(fillColor: Paleta.fondo),
                validator: validarMonto,
              ),
            ],
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _hormiga,
              onChanged: (v) => setState(() => _hormiga = v),
              title: const Text('Es un gasto hormiga'),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: FilledButton(
                onPressed: _guardar,
                child: Text(_edita ? 'Guardar cambios' : 'Guardar actividad'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
