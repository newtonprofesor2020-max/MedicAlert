import 'package:flutter/material.dart';

import '../core/session_scope.dart';

class AppScaffold extends StatelessWidget {
  const AppScaffold({super.key, required this.title, required this.child});
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final destinations = <({String label, String route, IconData icon})>[
      (label: 'Dashboard', route: '/', icon: Icons.dashboard_outlined),
      (label: 'Pacientes', route: '/patients', icon: Icons.people_alt_outlined),
      (label: 'Medicamentos', route: '/medications', icon: Icons.medication_outlined),
      (label: 'Alarma', route: '/alarm', icon: Icons.alarm_outlined),
      (label: 'Incidentes', route: '/incidents', icon: Icons.warning_amber_outlined),
      (label: 'Reportes', route: '/reports', icon: Icons.insert_chart_outlined),
      (label: 'Config', route: '/settings', icon: Icons.settings_outlined),
      (label: 'Admin', route: '/admin', icon: Icons.admin_panel_settings_outlined),
    ];
    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Tooltip(
              message: 'Cerrar sesión',
              child: IconButton(
                icon: const Icon(Icons.logout),
                onPressed: () => _confirmLogout(context),
              ),
            ),
          ),
        ],
      ),
      drawer: Drawer(
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 18, 16, 10),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 24,
                      backgroundColor: Theme.of(context).colorScheme.primaryContainer,
                      foregroundColor: Theme.of(context).colorScheme.onPrimaryContainer,
                      child: const Icon(Icons.health_and_safety_outlined),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('MedGuardian', style: Theme.of(context).textTheme.titleMedium),
                          const Text('Cuidado coordinado'),
                          if (session.userName.isNotEmpty)
                            Text(
                              '${session.userName}${session.role.isNotEmpty ? ' • ${session.role}' : ''}',
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(),
              Expanded(
                child: ListView(
                  children: [
                    for (final item in destinations)
                      ListTile(
                        leading: Icon(item.icon),
                        title: Text(item.label),
                        onTap: () => Navigator.of(context).pushReplacementNamed(item.route),
                      ),
                  ],
                ),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.logout),
                title: const Text('Cerrar sesión'),
                onTap: () => _confirmLogout(context),
              ),
            ],
          ),
        ),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: child,
        ),
      ),
    );
  }

  Future<void> _confirmLogout(BuildContext context) async {
    final session = SessionScope.of(context);
    final close = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Cerrar sesión'),
        content: const Text('¿Quieres salir de MedGuardian?'),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancelar')),
          FilledButton.icon(
            onPressed: () => Navigator.of(context).pop(true),
            icon: const Icon(Icons.logout),
            label: const Text('Cerrar sesión'),
          ),
        ],
      ),
    );

    if (close == true) {
      await session.logout();
    }
  }
}

class AsyncPanel extends StatelessWidget {
  const AsyncPanel({super.key, required this.loader, required this.builder});
  final Future<dynamic> Function() loader;
  final Widget Function(BuildContext context, dynamic data) builder;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<dynamic>(
      future: loader(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.cloud_off, size: 48),
                const SizedBox(height: 12),
                Text('No se pudo cargar la información: ${snapshot.error}', textAlign: TextAlign.center),
                const SizedBox(height: 12),
                FilledButton(onPressed: () => (context as Element).markNeedsBuild(), child: const Text('Reintentar')),
              ],
            ),
          );
        }
        return builder(context, snapshot.data);
      },
    );
  }
}
