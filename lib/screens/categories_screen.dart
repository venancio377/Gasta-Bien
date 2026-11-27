import 'package:flutter/material.dart';

import '../app_state.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/comunes.dart';

/// Lista de categorías. Las que tienen gastos no se eliminan: se desactivan.
class CategoriesScreen extends StatelessWidget {
  const CategoriesScreen({super.key});

  void _formulario(BuildContext context, {Categoria? categoria}) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _FormularioCategoria(categoria: categoria),
    );
  }

  Future<void> _eliminar(BuildContext context, Categoria c) async {
    if (estado.categoriaTieneGastos(c.id)) {
      mostrarMensaje(context,
          'Tiene gastos registrados, no se puede eliminar. Mejor desactívala.');
      return;
    }
    final ok = await confirmar(
      context,
      '¿Eliminar la categoría?',
      'Se quita «${c.nombre}». Esta acción no se puede deshacer.',
      accion: 'Eliminar',
    );
    if (ok) await estado.eliminarCategoria(c.id);
  }

  /// Antes de desactivar, ofrece pasar los gastos de esta semana a otra
  /// categoría. Las semanas cerradas no cambian.
  Future<void> _desactivar(BuildContext context, Categoria c) async {
    final usos = estado.usosEnSemanaActual(c.id);
    if (usos == 0) {
      await estado.desactivarCategoria(c.id);
      return;
    }
    final otras = estado.categoriasActivas.where((x) => x.id != c.id).toList();
    String? destino = otras.isEmpty ? null : otras.first.id;
    final opcion = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setStateDialogo) => AlertDialog(
          title: Text('Desactivar «${c.nombre}»'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                  'Esta semana tiene $usos gasto(s) o actividad(es) en esta categoría. '
                  'Puedes pasarlos a otra antes de desactivarla. '
                  'Las semanas cerradas no cambian.'),
              const SizedBox(height: 12),
              if (otras.isNotEmpty)
                DropdownButtonFormField<String>(
                  initialValue: destino,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Pasar a'),
                  items: [
                    for (final o in otras)
                      DropdownMenuItem(value: o.id, child: Text(o.nombre)),
                  ],
                  onChanged: (v) => setStateDialogo(() => destino = v),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancelar'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'dejar'),
              child: const Text('Solo desactivar'),
            ),
            if (otras.isNotEmpty)
              FilledButton(
                onPressed: () => Navigator.pop(ctx, 'reasignar'),
                child: const Text('Pasar y desactivar'),
              ),
          ],
        ),
      ),
    );
    if (opcion == null) return;
    await estado.desactivarCategoria(c.id,
        reasignarA: opcion == 'reasignar' ? destino : null);
    if (context.mounted && opcion == 'reasignar') {
      mostrarMensaje(context, 'Gastos reasignados y categoría desactivada');
    }
  }

  void _verGastos(BuildContext context, Categoria c) {
    final todos = estado.gastosDeCategoria(c.id);
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (_) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Gastos de ${c.nombre}',
                style:
                    const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 10),
            if (todos.isEmpty)
              const Text('Sin gastos registrados.',
                  style: TextStyle(color: Colors.black54))
            else
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final g in todos)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(g.nombre),
                        subtitle: Text(g.semanaCerrada
                            ? '${fechaCorta(g.fecha)} · semana cerrada'
                            : '${fechaCorta(g.fecha)} · semana actual'),
                        trailing: Text(pesos(g.montoCent),
                            style:
                                const TextStyle(fontWeight: FontWeight.w700)),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Categorías',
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
        label: const Text('Nueva categoría'),
      ),
      body: ListenableBuilder(
        listenable: estado,
        builder: (context, _) {
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
            children: [
              for (final c in estado.categorias)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Tarjeta(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: c.color.withValues(alpha: 0.2),
                        child: Icon(c.icono, color: c.color),
                      ),
                      title: Text(
                        c.nombre,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: c.activa ? null : Colors.black38,
                        ),
                      ),
                      subtitle: Text([
                        if (!c.activa) 'Desactivada',
                        if (c.esHormigaPorDefecto) 'Hormiga por defecto',
                      ].join(' · ')),
                      onTap: () => _verGastos(context, c),
                      trailing: PopupMenuButton<String>(
                        onSelected: (v) {
                          if (v == 'editar') _formulario(context, categoria: c);
                          if (v == 'activar') {
                            c.activa
                                ? _desactivar(context, c)
                                : estado.alternarCategoria(c.id);
                          }
                          if (v == 'eliminar') _eliminar(context, c);
                        },
                        itemBuilder: (_) => [
                          const PopupMenuItem(
                              value: 'editar', child: Text('Editar')),
                          PopupMenuItem(
                              value: 'activar',
                              child: Text(c.activa ? 'Desactivar' : 'Activar')),
                          const PopupMenuItem(
                              value: 'eliminar', child: Text('Eliminar')),
                        ],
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

class _FormularioCategoria extends StatefulWidget {
  const _FormularioCategoria({this.categoria});

  final Categoria? categoria;

  @override
  State<_FormularioCategoria> createState() => _FormularioCategoriaState();
}

class _FormularioCategoriaState extends State<_FormularioCategoria> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nombre;
  late IconData _icono;
  late Color _color;
  late bool _hormiga;

  @override
  void initState() {
    super.initState();
    final c = widget.categoria;
    _nombre = TextEditingController(text: c?.nombre ?? '');
    _icono = c?.icono ?? iconosCategoria.first;
    _color = c?.color ?? coloresCategoria.first;
    _hormiga = c?.esHormigaPorDefecto ?? false;
  }

  @override
  void dispose() {
    _nombre.dispose();
    super.dispose();
  }

  Future<void> _guardar() async {
    if (!_formKey.currentState!.validate()) return;
    final c = widget.categoria;
    final ok = c == null
        ? await estado.agregarCategoria(_nombre.text.trim(), _icono, _color,
            hormiga: _hormiga)
        : await estado.editarCategoria(
            c.id, _nombre.text.trim(), _icono, _color, _hormiga);
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context);
    } else {
      mostrarMensaje(context, estado.ultimoError ?? 'No se pudo guardar.');
    }
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
          20, 0, 20, MediaQuery.of(context).viewInsets.bottom + 20),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
                widget.categoria == null
                    ? 'Nueva categoría'
                    : 'Editar categoría',
                style:
                    const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 14),
            TextFormField(
              controller: _nombre,
              textCapitalization: TextCapitalization.sentences,
              decoration: decoracionCampo('Nombre', icono: Icons.label_outline)
                  .copyWith(fillColor: Paleta.fondo),
              validator: (v) {
                final t = v?.trim() ?? '';
                if (t.isEmpty) return 'Escribe el nombre';
                final repetida = estado.categorias.any((c) =>
                    c.id != widget.categoria?.id &&
                    c.nombre.toLowerCase() == t.toLowerCase());
                return repetida
                    ? 'Ya existe una categoría con ese nombre'
                    : null;
              },
            ),
            const SizedBox(height: 14),
            const Text('Icono', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final i in iconosCategoria)
                  ChoiceChip(
                    label: Icon(i, size: 20),
                    selected: _icono == i,
                    onSelected: (_) => setState(() => _icono = i),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            const Text('Color', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 10,
              children: [
                for (final c in coloresCategoria)
                  GestureDetector(
                    onTap: () => setState(() => _color = c),
                    child: CircleAvatar(
                      backgroundColor: c,
                      radius: 16,
                      child: _color == c
                          ? const Icon(Icons.check,
                              color: Colors.white, size: 18)
                          : null,
                    ),
                  ),
              ],
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _hormiga,
              onChanged: (v) => setState(() => _hormiga = v),
              title: const Text('Gastos hormiga por defecto'),
              subtitle: const Text(
                  'Los gastos nuevos de esta categoría se marcan como hormiga.'),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: FilledButton(
                onPressed: _guardar,
                child: const Text('Guardar'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
