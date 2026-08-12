import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../core/session_scope.dart';
import '../../shared/app_scaffold.dart';

class AdminScreen extends StatefulWidget {
  const AdminScreen({super.key, required this.client});
  final ApiClient client;

  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> {
  Future<Map<String, dynamic>>? _future;
  bool _loadedForPrivileged = true;

  @override
  void initState() {
    super.initState();
  }

  bool _isPrivileged(BuildContext context) {
    final role = SessionScope.of(context).role;
    return role == 'owner' || role == 'admin';
  }

  Future<Map<String, dynamic>> _loadPrivileged() async {
    final metrics = Map<String, dynamic>.from(await widget.client.get('/admin/metrics') as Map);
    final members = Map<String, dynamic>.from(await widget.client.get('/tenants/${widget.client.tenantId}/members') as Map);
    final jobs = Map<String, dynamic>.from(await widget.client.get('/admin/jobs') as Map);
    return {'metrics': metrics, 'members': members['items'] ?? [], 'jobs': jobs['items'] ?? []};
  }

  Future<Map<String, dynamic>> _loadLimited() async {
    final metrics = Map<String, dynamic>.from(await widget.client.get('/admin/metrics') as Map);
    final patients = Map<String, dynamic>.from(await widget.client.get('/patients') as Map);
    return {'metrics': metrics, 'patients': patients['items'] ?? []};
  }

  void _ensureFuture(bool privileged) {
    if (_future == null || _loadedForPrivileged != privileged) {
      _loadedForPrivileged = privileged;
      _future = privileged ? _loadPrivileged() : _loadLimited();
    }
  }

  void _refresh() {
    setState(() => _future = _loadedForPrivileged ? _loadPrivileged() : _loadLimited());
  }

  Future<void> _openCreateUserDialog() async {
    final created = await showDialog<bool>(
      context: context,
      builder: (_) => _CreateUserDialog(client: widget.client),
    );

    if (created == true) {
      _refresh();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Usuario creado. Ya puede iniciar sesión.')));
      }
    }
  }

  Future<void> _deactivateMember(Map<String, dynamic> member) async {
    final name = member['full_name']?.toString() ?? 'este usuario';
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Desactivar usuario'),
        content: Text('¿Quieres desactivar a $name?'),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancelar')),
          FilledButton.icon(
            onPressed: () => Navigator.of(context).pop(true),
            icon: const Icon(Icons.block),
            label: const Text('Desactivar'),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    try {
      await widget.client.delete('/tenants/${widget.client.tenantId}/members/${member['id']}');
      _refresh();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('No se pudo desactivar: $error')));
    }
  }

  Future<void> _resetMemberLogin(Map<String, dynamic> member) async {
    final updated = await showDialog<bool>(
      context: context,
      builder: (_) => _ResetUserLoginDialog(client: widget.client, member: member),
    );

    if (updated == true) {
      _refresh();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Acceso actualizado. El usuario ya puede iniciar sesión.')),
        );
      }
    }
  }

  Future<void> _deactivatePatient(Map<String, dynamic> patient) async {
    final name = '${patient['first_name']} ${patient['last_name']}'.trim();
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Desactivar paciente'),
        content: Text('¿Quieres desactivar a $name?'),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancelar')),
          FilledButton.icon(
            onPressed: () => Navigator.of(context).pop(true),
            icon: const Icon(Icons.block),
            label: const Text('Desactivar'),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    try {
      await widget.client.delete('/patients/${patient['id']}');
      _refresh();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Paciente desactivado.')));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('No se pudo desactivar: $error')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final privileged = _isPrivileged(context);
    _ensureFuture(privileged);

    return AppScaffold(
      title: privileged ? 'Administración' : 'Administración de mis pacientes',
      child: FutureBuilder<Map<String, dynamic>>(
        future: _future,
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
                  Text('No se pudo cargar administración: ${snapshot.error}', textAlign: TextAlign.center),
                  const SizedBox(height: 12),
                  FilledButton(onPressed: _refresh, child: const Text('Reintentar')),
                ],
              ),
            );
          }

          final data = snapshot.data ?? <String, dynamic>{};
          final metrics = Map<String, dynamic>.from(data['metrics'] as Map? ?? const {});

          return RefreshIndicator(
            onRefresh: () async => _refresh(),
            child: ListView(
              children: [
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    _MetricCard(icon: Icons.people_alt_outlined, label: 'Pacientes', value: '${metrics['patients'] ?? 0}'),
                    _MetricCard(icon: Icons.medication_outlined, label: 'Medicamentos', value: '${metrics['medications'] ?? 0}'),
                    _MetricCard(icon: Icons.warning_amber_outlined, label: 'Incidentes abiertos', value: '${metrics['open_incidents'] ?? 0}'),
                    _MetricCard(icon: Icons.info_outline, label: 'Versión', value: '${metrics['version'] ?? '-'}'),
                  ],
                ),
                const SizedBox(height: 24),
                if (privileged) _PrivilegedAdminBody(
                  members: List<Map<String, dynamic>>.from(data['members'] as List? ?? const []),
                  jobs: List<Map<String, dynamic>>.from(data['jobs'] as List? ?? const []),
                  onCreateUser: _openCreateUserDialog,
                  onDeactivateMember: _deactivateMember,
                  onResetMemberLogin: _resetMemberLogin,
                ) else _LimitedAdminBody(
                  patients: List<Map<String, dynamic>>.from(data['patients'] as List? ?? const []),
                  onDeactivatePatient: _deactivatePatient,
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _PrivilegedAdminBody extends StatelessWidget {
  const _PrivilegedAdminBody({
    required this.members,
    required this.jobs,
    required this.onCreateUser,
    required this.onDeactivateMember,
    required this.onResetMemberLogin,
  });

  final List<Map<String, dynamic>> members;
  final List<Map<String, dynamic>> jobs;
  final VoidCallback onCreateUser;
  final void Function(Map<String, dynamic>) onDeactivateMember;
  final void Function(Map<String, dynamic>) onResetMemberLogin;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text('Usuarios del sistema', style: Theme.of(context).textTheme.headlineSmall)),
            FilledButton.icon(
              onPressed: onCreateUser,
              icon: const Icon(Icons.person_add_alt_1),
              label: const Text('Agregar usuario'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Card(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              columns: const [
                DataColumn(label: Text('Nombre')),
                DataColumn(label: Text('Usuario/correo')),
                DataColumn(label: Text('Teléfono')),
                DataColumn(label: Text('Rol')),
                DataColumn(label: Text('Estado')),
                DataColumn(label: Text('Acciones')),
              ],
              rows: [
                for (final member in members)
                  DataRow(
                    cells: [
                      DataCell(Text(member['full_name']?.toString() ?? 'Sin nombre')),
                      DataCell(Text(member['login_username']?.toString() ?? 'Sin acceso local')),
                      DataCell(Text(member['phone']?.toString() ?? '-')),
                      DataCell(Text(member['role']?.toString() ?? '-')),
                      DataCell(Text(member['status']?.toString() ?? '-')),
                      DataCell(
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: 'Crear/restablecer usuario y contraseña',
                              onPressed: () => onResetMemberLogin(member),
                              icon: const Icon(Icons.key_outlined),
                            ),
                            IconButton(
                              tooltip: 'Desactivar usuario',
                              onPressed: member['status'] == 'inactive' ? null : () => onDeactivateMember(member),
                              icon: const Icon(Icons.block),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 24),
        Text('Trabajos pendientes', style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 12),
        if (jobs.isEmpty)
          const Card(child: ListTile(leading: Icon(Icons.check_circle_outline), title: Text('No hay trabajos pendientes.')))
        else
          for (final job in jobs.take(10))
            Card(
              child: ListTile(
                leading: const Icon(Icons.pending_actions_outlined),
                title: Text('${job['event_type']}'),
                subtitle: Text('Estado: ${job['status']} • Intentos: ${job['attempts']}'),
              ),
            ),
      ],
    );
  }
}

class _LimitedAdminBody extends StatelessWidget {
  const _LimitedAdminBody({required this.patients, required this.onDeactivatePatient});
  final List<Map<String, dynamic>> patients;
  final void Function(Map<String, dynamic>) onDeactivatePatient;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Mis pacientes', style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 4),
        const Text('Con este usuario solo puedes desactivar pacientes bajo tu cuidado. No puedes administrar usuarios del sistema.'),
        const SizedBox(height: 12),
        if (patients.isEmpty)
          const Card(child: ListTile(leading: Icon(Icons.info_outline), title: Text('No tienes pacientes asignados.')))
        else
          for (final patient in patients)
            Card(
              child: ListTile(
                leading: const CircleAvatar(child: Icon(Icons.person_outline)),
                title: Text('${patient['first_name']} ${patient['last_name']}'.trim()),
                subtitle: Text('Teléfono: ${patient['phone'] ?? '-'} • Estado: ${patient['status'] ?? '-'}'),
                trailing: IconButton(
                  tooltip: 'Desactivar paciente',
                  onPressed: () => onDeactivatePatient(patient),
                  icon: const Icon(Icons.block),
                ),
              ),
            ),
      ],
    );
  }
}


class _ResetUserLoginDialog extends StatefulWidget {
  const _ResetUserLoginDialog({required this.client, required this.member});

  final ApiClient client;
  final Map<String, dynamic> member;

  @override
  State<_ResetUserLoginDialog> createState() => _ResetUserLoginDialogState();
}

class _ResetUserLoginDialogState extends State<_ResetUserLoginDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _email;
  final _password = TextEditingController(text: '123456');
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _email = TextEditingController(text: _initialEmail());
  }

  String _initialEmail() {
    final existing = widget.member['login_username']?.toString();
    if (existing != null && existing.isNotEmpty) return existing;
    final fullName = widget.member['full_name']?.toString().trim().toLowerCase() ?? '';
    final prefix = fullName
        .replaceAll(RegExp(r'[^a-z0-9ñáéíóúü]+'), '.')
        .replaceAll(RegExp(r'^\.+|\.+$'), '');
    if (prefix.isEmpty) return '';
    return '$prefix@mifamilia.com';
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      await widget.client.post('/admin/users/${widget.member['user_id']}/login', {
        'email': _email.text.trim(),
        'password': _password.text.trim(),
      });
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _saving = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final name = widget.member['full_name']?.toString() ?? 'usuario';
    return AlertDialog(
      title: Text('Acceso de $name'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Usa esta opción para crear o restablecer el usuario y la contraseña de acceso.'),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _email,
                  decoration: const InputDecoration(labelText: 'Usuario o correo', hintText: 'jhony@mifamilia.com'),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) return 'Campo obligatorio';
                    if (!value.contains('@')) return 'Escribe un correo válido';
                    return null;
                  },
                  textInputAction: TextInputAction.next,
                ),
                TextFormField(
                  controller: _password,
                  decoration: const InputDecoration(labelText: 'Nueva contraseña'),
                  obscureText: true,
                  validator: (value) {
                    if (value == null || value.trim().length < 6) return 'Mínimo 6 caracteres';
                    return null;
                  },
                  onFieldSubmitted: (_) => _saving ? null : _submit(),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: _saving ? null : () => Navigator.of(context).pop(false), child: const Text('Cancelar')),
        FilledButton.icon(
          onPressed: _saving ? null : _submit,
          icon: _saving
              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.save_outlined),
          label: const Text('Guardar acceso'),
        ),
      ],
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({required this.icon, required this.label, required this.value});
  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 240,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Row(
            children: [
              CircleAvatar(child: Icon(icon)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label),
                    Text(value, style: Theme.of(context).textTheme.headlineSmall),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CreateUserDialog extends StatefulWidget {
  const _CreateUserDialog({required this.client});
  final ApiClient client;

  @override
  State<_CreateUserDialog> createState() => _CreateUserDialogState();
}

class _CreateUserDialogState extends State<_CreateUserDialog> {
  final _formKey = GlobalKey<FormState>();
  final _fullName = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _password = TextEditingController();
  String _role = 'family_member';
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _fullName.dispose();
    _email.dispose();
    _phone.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      await widget.client.post('/admin/users', {
        'full_name': _fullName.text.trim(),
        'email': _email.text.trim(),
        'phone': _emptyToNull(_phone.text),
        'password': _password.text,
        'role': _role,
      });
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _saving = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Agregar usuario'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: _fullName,
                  decoration: const InputDecoration(labelText: 'Nombre completo'),
                  validator: _required,
                  textInputAction: TextInputAction.next,
                ),
                TextFormField(
                  controller: _email,
                  decoration: const InputDecoration(labelText: 'Usuario o correo', hintText: 'hijo@familia.com'),
                  validator: _required,
                  textInputAction: TextInputAction.next,
                ),
                TextFormField(
                  controller: _phone,
                  decoration: const InputDecoration(labelText: 'Teléfono opcional'),
                  textInputAction: TextInputAction.next,
                ),
                TextFormField(
                  controller: _password,
                  decoration: const InputDecoration(labelText: 'Contraseña'),
                  obscureText: true,
                  validator: (value) {
                    if (value == null || value.length < 6) return 'Mínimo 6 caracteres';
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: _role,
                  decoration: const InputDecoration(labelText: 'Rol', border: OutlineInputBorder()),
                  items: const [
                    DropdownMenuItem(value: 'admin', child: Text('Admin')),
                    DropdownMenuItem(value: 'caregiver', child: Text('Cuidador')),
                    DropdownMenuItem(value: 'family_member', child: Text('Familiar')),
                    DropdownMenuItem(value: 'viewer', child: Text('Solo lectura')),
                  ],
                  onChanged: (value) => setState(() => _role = value ?? 'family_member'),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: _saving ? null : () => Navigator.of(context).pop(false), child: const Text('Cancelar')),
        FilledButton.icon(
          onPressed: _saving ? null : _submit,
          icon: _saving
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.save_outlined),
          label: Text(_saving ? 'Guardando...' : 'Crear usuario'),
        ),
      ],
    );
  }
}

String? _required(String? value) {
  if (value == null || value.trim().isEmpty) return 'Campo requerido';
  return null;
}

String? _emptyToNull(String value) {
  final text = value.trim();
  return text.isEmpty ? null : text;
}
