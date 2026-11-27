import 'package:flutter/material.dart';

import '../app_state.dart';
import '../theme.dart';
import '../widgets/comunes.dart';
import 'fixed_expenses_screen.dart';
import 'home_screen.dart';

/// Cómo se define la meta de ahorro.
enum TipoMeta {
  monto('Monto'),
  porcentaje('Porcentaje'),
  ambos('Ambos');

  const TipoMeta(this.nombre);
  final String nombre;

  bool get conMonto => this != TipoMeta.porcentaje;
  bool get conPorcentaje => this != TipoMeta.monto;
}

/// Configuración inicial: presupuesto de la semana, fechas, gastos fijos,
/// dinero libre y meta de ahorro opcional.
class SetupScreen extends StatefulWidget {
  const SetupScreen({super.key});

  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> {
  final _formKey = GlobalKey<FormState>();
  final _presupuesto = TextEditingController();
  final _metaNombre = TextEditingController();
  final _metaMonto = TextEditingController();
  final _metaPorcentaje = TextEditingController();
  bool _conMeta = false;
  TipoMeta _tipoMeta = TipoMeta.monto;
  bool _guardando = false;

  @override
  void dispose() {
    _presupuesto.dispose();
    _metaNombre.dispose();
    _metaMonto.dispose();
    _metaPorcentaje.dispose();
    super.dispose();
  }

  /// Dinero libre con lo que el usuario lleva escrito.
  int get _libreCent =>
      (parsearCentavos(_presupuesto.text) ?? 0) - estado.fijosCent;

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

  Future<void> _continuar() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _guardando = true);
    final error = await estado.configurarSemana(
      ingresoCent: parsearCentavos(_presupuesto.text)!,
      metaNombre: _conMeta ? _metaNombre.text.trim() : null,
      montoMetaCent: _conMeta && _tipoMeta.conMonto
          ? parsearCentavos(_metaMonto.text)
          : null,
      porcentaje: _conMeta && _tipoMeta.conPorcentaje
          ? parsearMonto(_metaPorcentaje.text)
          : null,
    );
    if (!mounted) return;
    setState(() => _guardando = false);
    if (error != null) {
      mostrarMensaje(context, error);
      return;
    }
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const HomeScreen()),
      (ruta) => false,
    );
  }

  String? _validarPorcentaje(String? v) {
    final p = parsearMonto(v);
    if (p == null) return 'Escribe un porcentaje';
    if (p <= 0 || p > 100) return 'Debe ser mayor a 0 y hasta 100';
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final nombre = estado.usuario?.nombre.split(' ').first ?? '';
    const blanco = TextStyle(color: Colors.white);
    final blancoSuave = TextStyle(color: Colors.white.withValues(alpha: 0.85));
    return ListenableBuilder(
      listenable: estado,
      builder: (context, _) {
        final libre = _libreCent;
        final porcentaje = parsearMonto(_metaPorcentaje.text);
        final reserva = (porcentaje == null || libre <= 0)
            ? 0
            : (libre * porcentaje / 100).round();
        return FondoDegradado(
          conAtras: false,
          titulo: nombre.isEmpty ? 'Tu semana' : 'Hola, $nombre',
          subtitulo:
              '¿Con cuánto dinero cuentas esta semana para todos tus gastos?',
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: _presupuesto,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: soloMonto,
                  onChanged: (_) => setState(() {}),
                  decoration: decoracionCampo('Presupuesto semanal',
                      icono: Icons.attach_money, prefijo: '\$ '),
                  validator: validarMonto,
                ),
                const SizedBox(height: 14),
                _Caja(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Expanded(
                            child: Text('Semana',
                                style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w700)),
                          ),
                          TextButton(
                            onPressed: _elegirInicio,
                            style: TextButton.styleFrom(
                                foregroundColor: Colors.white),
                            child: const Text('Cambiar'),
                          ),
                        ],
                      ),
                      Text(rangoSemana(estado.inicioSemana, estado.finSemana),
                          style: blanco),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Gastos fijos de la semana: ${pesos(estado.fijosCent)}',
                              style: blancoSuave,
                            ),
                          ),
                        ],
                      ),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute(
                                builder: (_) => const FixedExpensesScreen()),
                          ),
                          style: TextButton.styleFrom(
                              foregroundColor: Colors.white,
                              padding: EdgeInsets.zero),
                          icon: const Icon(Icons.push_pin_outlined, size: 18),
                          label: const Text('Ver gastos fijos'),
                        ),
                      ),
                      const Divider(color: Colors.white54),
                      Text(
                        'Dinero libre: ${pesos(libre)}',
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.w900),
                      ),
                      Text('Presupuesto menos gastos fijos.',
                          style: blancoSuave.copyWith(fontSize: 12)),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                _Caja(
                  padding: EdgeInsets.zero,
                  child: Material(
                    type: MaterialType.transparency,
                    child: SwitchListTile(
                      value: _conMeta,
                      onChanged: (v) => setState(() => _conMeta = v),
                      activeThumbColor: Colors.white,
                      title: const Text(
                        'Quiero una meta de ahorro',
                        style: TextStyle(
                            color: Colors.white, fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(
                        'Opcional. Puedes crearla o quitarla después.',
                        style: blancoSuave,
                      ),
                    ),
                  ),
                ),
                if (_conMeta) ...[
                  const SizedBox(height: 14),
                  SegmentedButton<TipoMeta>(
                    segments: [
                      for (final t in TipoMeta.values)
                        ButtonSegment(value: t, label: Text(t.nombre)),
                    ],
                    selected: {_tipoMeta},
                    onSelectionChanged: (s) =>
                        setState(() => _tipoMeta = s.first),
                    style: SegmentedButton.styleFrom(
                      backgroundColor: Colors.white.withValues(alpha: 0.18),
                      foregroundColor: Colors.white,
                      selectedBackgroundColor: Colors.white,
                      selectedForegroundColor: Paleta.azulTexto,
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _metaNombre,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: decoracionCampo('¿Para qué quieres ahorrar?',
                        icono: Icons.savings_outlined),
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? 'Ponle un nombre a tu meta'
                        : null,
                  ),
                  if (_tipoMeta.conMonto) ...[
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _metaMonto,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: soloMonto,
                      decoration: decoracionCampo('Monto a juntar',
                          icono: Icons.flag_outlined, prefijo: '\$ '),
                      validator: validarMonto,
                    ),
                  ],
                  if (_tipoMeta.conPorcentaje) ...[
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _metaPorcentaje,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: soloMonto,
                      onChanged: (_) => setState(() {}),
                      decoration: decoracionCampo('Porcentaje del dinero libre',
                              icono: Icons.percent)
                          .copyWith(suffixText: '%'),
                      validator: _validarPorcentaje,
                    ),
                    const SizedBox(height: 6),
                    Text('Se reservan ${pesos(reserva)} cada semana',
                        style: blanco),
                  ],
                ],
                const SizedBox(height: 26),
                _guardando
                    ? const Center(
                        child: CircularProgressIndicator(color: Colors.white))
                    : BotonBlanco(texto: 'Empezar', onPressed: _continuar),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Recuadro translúcido sobre el fondo azul.
class _Caja extends StatelessWidget {
  const _Caja({required this.child, this.padding = const EdgeInsets.all(14)});

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(14),
      ),
      child: child,
    );
  }
}
