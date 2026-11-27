import 'package:flutter/material.dart';

import '../app_state.dart';
import '../theme.dart';
import '../widgets/comunes.dart';

/// Texto que explica cómo se decide si un gasto es hormiga.
String criterioHormiga() {
  final umbral = estado.umbralHormigaCent;
  final partes = <String>[
    'se marca a mano al registrarlo',
    'su categoría es hormiga por defecto',
    if (umbral > 0) 'su monto es de ${pesos(umbral)} o menos',
  ];
  return 'un gasto cuenta como hormiga cuando ${partes.join(', o ')}.';
}

enum _Periodo {
  hoy('Hoy'),
  semana('Esta semana'),
  todo('Con historial');

  const _Periodo(this.nombre);
  final String nombre;
}

/// Gastos hormiga y su acumulado. El umbral es opcional.
class AntExpensesScreen extends StatefulWidget {
  const AntExpensesScreen({super.key});

  @override
  State<AntExpensesScreen> createState() => _AntExpensesScreenState();
}

class _AntExpensesScreenState extends State<AntExpensesScreen> {
  _Periodo _periodo = _Periodo.semana;
  String? _categoriaId;

  List<GastoReal> _datos() {
    final lista = <GastoReal>[...estado.gastosHormiga];
    if (_periodo == _Periodo.hoy) {
      final hoy = soloFecha(DateTime.now());
      lista.removeWhere((g) => soloFecha(g.fecha) != hoy);
    }
    if (_periodo == _Periodo.todo) {
      for (final s in estado.historial) {
        for (final g in s.gastos.where((g) => g.esHormiga)) {
          lista.add(GastoReal(
            nombre: g.concepto,
            categoriaId: g.categoriaId,
            montoCent: g.montoCent,
            fecha: g.fecha,
            esHormiga: true,
            deActividad: false,
          ));
        }
        for (final a
            in s.actividades.where((a) => a.realizada && a.esHormiga)) {
          lista.add(GastoReal(
            nombre: a.nombre,
            categoriaId: a.categoriaId,
            montoCent: a.realCent ?? a.planeadoCent,
            fecha: a.fechaRealizada ?? s.fin,
            esHormiga: true,
            deActividad: true,
          ));
        }
      }
    }
    if (_categoriaId != null) {
      lista.removeWhere((g) => g.categoriaId != _categoriaId);
    }
    lista.sort((a, b) => b.fecha.compareTo(a.fecha));
    return lista;
  }

  Future<void> _configurarUmbral() async {
    final controlador = TextEditingController(
      text: estado.umbralHormigaCent == 0
          ? ''
          : (estado.umbralHormigaCent / 100).toStringAsFixed(2),
    );
    final formKey = GlobalKey<FormState>();
    final guardar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Umbral de gasto hormiga'),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Los gastos nuevos de este monto o menos se marcan como hormiga. Déjalo vacío para no usar umbral. No cambia los gastos ya registrados.',
                style: TextStyle(height: 1.4),
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: controlador,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: soloMonto,
                decoration: const InputDecoration(prefixText: '\$ '),
                validator: (v) {
                  if (v == null || v.trim().isEmpty) return null;
                  return validarMonto(v);
                },
              ),
            ],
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
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
    if (guardar == true) {
      estado.definirUmbralHormiga(parsearCentavos(controlador.text) ?? 0);
    }
    controlador.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Gastos hormiga',
            style: TextStyle(fontWeight: FontWeight.w800)),
        backgroundColor: Paleta.azulOscuro,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            tooltip: 'Configurar umbral',
            icon: const Icon(Icons.tune),
            onPressed: _configurarUmbral,
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: estado,
        builder: (context, _) {
          final datos = _datos();
          final total = datos.fold(0, (s, g) => s + g.montoCent);
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Tarjeta(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Acumulado (${_periodo.nombre.toLowerCase()})',
                        style: const TextStyle(color: Colors.black54)),
                    const SizedBox(height: 4),
                    Text(pesos(total),
                        style: const TextStyle(
                            fontSize: 30, fontWeight: FontWeight.w900)),
                    const SizedBox(height: 8),
                    Text('Criterio: ${criterioHormiga()}',
                        style: const TextStyle(
                            color: Colors.black54, fontSize: 13, height: 1.4)),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<_Periodo>(
                      initialValue: _periodo,
                      isExpanded: true,
                      decoration: decoracionCampo('Periodo'),
                      items: [
                        for (final p in _Periodo.values)
                          DropdownMenuItem(value: p, child: Text(p.nombre)),
                      ],
                      onChanged: (v) =>
                          setState(() => _periodo = v ?? _periodo),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: DropdownButtonFormField<String?>(
                      initialValue: _categoriaId,
                      isExpanded: true,
                      decoration: decoracionCampo('Categoría'),
                      items: [
                        const DropdownMenuItem<String?>(
                            value: null, child: Text('Todas')),
                        for (final c in estado.categorias)
                          DropdownMenuItem<String?>(
                              value: c.id, child: Text(c.nombre)),
                      ],
                      onChanged: (v) => setState(() => _categoriaId = v),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              if (datos.isEmpty)
                const Tarjeta(
                  child: Text(
                    'No hay gastos hormiga con estos filtros.',
                    style: TextStyle(color: Colors.black54),
                  ),
                )
              else
                for (final g in datos)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Tarjeta(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 10),
                      child: Row(
                        children: [
                          CircleAvatar(
                            backgroundColor: estado
                                .categoriaPorId(g.categoriaId)
                                .color
                                .withValues(alpha: 0.2),
                            child: Icon(
                              estado.categoriaPorId(g.categoriaId).icono,
                              color: estado.categoriaPorId(g.categoriaId).color,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(g.nombre,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w700)),
                                Text(
                                  '${estado.categoriaPorId(g.categoriaId).nombre} · ${fechaCorta(g.fecha)}',
                                  style: const TextStyle(
                                      color: Colors.black54, fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                          Text(pesos(g.montoCent),
                              style:
                                  const TextStyle(fontWeight: FontWeight.w800)),
                        ],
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
