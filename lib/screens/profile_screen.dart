import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_state.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/comunes.dart';
import 'checklist_tab.dart';
import 'welcome_screen.dart';

/// Pide confirmación, cierra la sesión y vuelve a Bienvenida.
Future<void> confirmarSalida(BuildContext context) async {
  final ok = await confirmar(
    context,
    '¿Cerrar sesión?',
    'Tus datos quedan guardados en tu cuenta.',
    accion: 'Cerrar sesión',
  );
  if (!ok || !context.mounted) return;
  await estado.cerrarSesion();
  if (!context.mounted) return;
  Navigator.of(context).pushAndRemoveUntil(
    MaterialPageRoute(builder: (_) => const WelcomeScreen()),
    (ruta) => false,
  );
}

/// Perfil y ajustes: cuenta, recordatorios, lista de control, exportar,
/// eliminar y cerrar sesión.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key, this.conBarra = true});

  /// False cuando se muestra como pestaña de Inicio (ya hay barra arriba).
  final bool conBarra;

  Future<void> _hora(BuildContext context) async {
    final h = await showTimePicker(
      context: context,
      initialTime: estado.horaRecordatorio,
    );
    if (h != null) await estado.definirHoraRecordatorio(h);
  }

  Future<void> _exportar(BuildContext context) async {
    final texto = await estado.exportarDatos();
    if (texto == null || !context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Tus datos'),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: SelectableText(
              texto,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cerrar'),
          ),
          FilledButton(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: texto));
              if (ctx.mounted) {
                Navigator.pop(ctx);
                mostrarMensaje(context, 'Datos copiados al portapapeles');
              }
            },
            child: const Text('Copiar'),
          ),
        ],
      ),
    );
  }

  Future<void> _eliminar(BuildContext context) async {
    final ok = await confirmar(
      context,
      '¿Eliminar tu cuenta y tus datos?',
      'Se borran tu cuenta, tus gastos, tus semanas cerradas y tu ahorro. No se puede deshacer.',
      accion: 'Eliminar todo',
    );
    if (!ok || !context.mounted) return;
    final listo = await estado.eliminarCuenta();
    if (!listo || !context.mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const WelcomeScreen()),
      (ruta) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final cuerpo = ListenableBuilder(
      listenable: estado,
      builder: (context, _) {
        final u = estado.usuario;
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (u != null)
              Tarjeta(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(u.nombre,
                        style: const TextStyle(
                            fontSize: 20, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 4),
                    Text(u.correo,
                        style: const TextStyle(color: Colors.black54)),
                    const SizedBox(height: 4),
                    Text(u.municipio,
                        style: const TextStyle(color: Colors.black54)),
                    const SizedBox(height: 4),
                    Text('Moneda: ${u.moneda} (todos los importes)',
                        style: const TextStyle(color: Colors.black54)),
                  ],
                ),
              ),
            const SizedBox(height: 12),
            Tarjeta(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              child: ListTile(
                leading: const Icon(Icons.checklist, color: Paleta.azulOscuro),
                title: const Text('Lista de control',
                    style: TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text('${estado.pendientesLista} pendientes'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const PantallaConTitulo(
                        titulo: 'Lista de control', child: ChecklistTab()),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 18),
            const Text('Recordatorios',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            const Text(
              'Aquí eliges qué avisos quieres y a qué hora. Por ahora quedan guardados como preferencia; la app todavía no envía notificaciones al teléfono.',
              style: TextStyle(color: Colors.black54, fontSize: 12),
            ),
            const SizedBox(height: 8),
            Tarjeta(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(
                children: [
                  for (final t in TipoRecordatorio.values)
                    SwitchListTile(
                      value: estado.recordatorios[t] ?? false,
                      onChanged: (v) => estado.alternarRecordatorio(t, v),
                      title: Text(t.nombre),
                    ),
                  ListTile(
                    leading: const Icon(Icons.schedule),
                    title: const Text('Hora del aviso'),
                    subtitle: Text(estado.horaRecordatorio.format(context)),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => _hora(context),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            const Text('Tus datos',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            const Text(
              'La app no guarda datos bancarios ni tu contraseña: el acceso lo maneja Supabase Auth. Tus datos se guardan en tu cuenta y solo tú puedes verlos.',
              style: TextStyle(color: Colors.black54, fontSize: 12),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => _exportar(context),
              icon: const Icon(Icons.download_outlined),
              label: const Text('Exportar mis datos'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => _eliminar(context),
              style: OutlinedButton.styleFrom(foregroundColor: Paleta.rojo),
              icon: const Icon(Icons.delete_forever_outlined),
              label: const Text('Eliminar mi cuenta y mis datos'),
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: () => confirmarSalida(context),
              icon: const Icon(Icons.logout),
              label: const Text('Cerrar sesión'),
            ),
          ],
        );
      },
    );
    if (!conBarra) return cuerpo;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Perfil y ajustes',
            style: TextStyle(fontWeight: FontWeight.w800)),
        backgroundColor: Paleta.azulOscuro,
        foregroundColor: Colors.white,
      ),
      body: cuerpo,
    );
  }
}
