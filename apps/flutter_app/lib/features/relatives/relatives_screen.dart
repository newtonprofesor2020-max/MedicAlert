import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../shared/app_scaffold.dart';

class RelativesScreen extends StatefulWidget {
  const RelativesScreen({super.key, required this.client, this.initialPatientId});
  final ApiClient client;
  final String? initialPatientId;

  @override
  State<RelativesScreen> createState() => _RelativesScreenState();
}

class _RelativesScreenState extends State<RelativesScreen> {
  Future<Map<String, dynamic>>? _future;
  String? _selectedPatientId;

  @override
  void initState() {
    super.initState();
    _selectedPatientId = widget.initialPatientId;
    _future = _load();
  }

  Future<Map<String, dynamic>> _load() async {
    final patientsData = Map<String, dynamic>.from(await widget.client.get('/patients') as Map);
    final patients = List<Map<String, dynamic>>.from(patientsData['items'] as List? ?? const [])
        .where((patient) => patient['status'] != 'inactive')
        .toList();

    if (patients.isEmpty) {
      return {'patients': patients, 'relatives': <Map<String, dynamic>>[]};
    }

    _selectedPatientId ??= patients.first['id']?.toString();
    final selected = _selectedPatientId;
    if (selected == null || selected.isEmpty) {
      return {'patients': patients, 'relatives': <Map<String, dynamic>>[]};
    }

    final relativesData = Map<String, dynamic>.from(await widget.client.get('/patients/$selected/relatives') as Map);
    final relatives = List<Map<String, dynamic>>.from(relativesData['items'] as List? ?? const []);
    return {'patients': patients, 'relatives': relatives};
  }

  void _refresh() {
    setState(() => _future = _load());
  }

  Future<void> _openRelativeDialog({Map<String, dynamic>? relative}) async {
    final patientId = _selectedPatientId;
    if (patientId == null || patientId.isEmpty) return;

    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _RelativeFormDialog(
        client: widget.client,
        patientId: patientId,
        relative: relative,
      ),
    );

    if (saved == true) {
      _refresh();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(relative == null ? 'Pariente registrado.' : 'Pariente actualizado.')),
      );
    }
  }

  Future<void> _deleteRelative(Map<String, dynamic> relative) async {
    final patientId = _selectedPatientId;
    final relativeId = relative['id']?.toString();
    if (patientId == null || relativeId == null || relativeId.isEmpty) return;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Eliminar pariente'),
        content: Text('¿Quieres eliminar a ${relative['name'] ?? 'este pariente'} de las alertas por WhatsApp?'),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancelar')),
          FilledButton.icon(
            onPressed: () => Navigator.of(context).pop(true),
            icon: const Icon(Icons.delete_outline),
            label: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    try {
      await widget.client.delete('/patients/$patientId/relatives/$relativeId');
      _refresh();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Pariente eliminado.')));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('No se pudo eliminar: $error')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      title: 'Parientes',
      child: FutureBuilder<Map<String, dynamic>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return _ErrorState(message: snapshot.error.toString(), onRetry: _refresh);
          }

          final data = snapshot.data ?? const <String, dynamic>{};
          final patients = List<Map<String, dynamic>>.from(data['patients'] as List? ?? const []);
          final relatives = List<Map<String, dynamic>>.from(data['relatives'] as List? ?? const []);

          if (patients.isEmpty) {
            return const Center(child: Text('Primero registra un paciente.'));
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 16,
                runSpacing: 12,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Parientes con alerta WhatsApp', style: Theme.of(context).textTheme.headlineSmall),
                      const SizedBox(height: 4),
                      const Text('Registra familiares que recibirán el WhatsApp cuando el paciente no confirme una dosis.'),
                    ],
                  ),
                  DropdownButton<String>(
                    value: _selectedPatientId,
                    items: [
                      for (final patient in patients)
                        DropdownMenuItem(
                          value: patient['id']?.toString(),
                          child: Text(_patientName(patient)),
                        ),
                    ],
                    onChanged: (value) {
                      setState(() {
                        _selectedPatientId = value;
                        _future = _load();
                      });
                    },
                  ),
                  FilledButton.icon(
                    onPressed: () => _openRelativeDialog(),
                    icon: const Icon(Icons.person_add_alt_1_outlined),
                    label: const Text('Agregar pariente'),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.info_outline),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'El sonido o vibración depende del celular del pariente: WhatsApp debe tener notificaciones activas y el chat no debe estar silenciado.',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: relatives.isEmpty
                    ? _EmptyRelativesState(onCreate: () => _openRelativeDialog())
                    : ListView.separated(
                        itemCount: relatives.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final relative = relatives[index];
                          final receives = relative['receives_alerts'] != false;
                          return Card(
                            child: ListTile(
                              leading: CircleAvatar(child: Text(_initial(relative['name']))),
                              title: Text(relative['name']?.toString() ?? 'Pariente'),
                              subtitle: Text(
                                '${relative['relationship'] ?? 'Pariente'}\nWhatsApp: ${relative['whatsapp'] ?? 'No registrado'} · Prioridad: ${relative['priority'] ?? 1}',
                              ),
                              isThreeLine: true,
                              trailing: Wrap(
                                spacing: 4,
                                children: [
                                  Chip(
                                    avatar: Icon(receives ? Icons.notifications_active_outlined : Icons.notifications_off_outlined, size: 18),
                                    label: Text(receives ? 'Recibe alertas' : 'Sin alertas'),
                                  ),
                                  IconButton(
                                    tooltip: 'Editar pariente',
                                    onPressed: () => _openRelativeDialog(relative: relative),
                                    icon: const Icon(Icons.edit_outlined),
                                  ),
                                  IconButton(
                                    tooltip: 'Eliminar pariente',
                                    onPressed: () => _deleteRelative(relative),
                                    icon: const Icon(Icons.delete_outline),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _RelativeFormDialog extends StatefulWidget {
  const _RelativeFormDialog({required this.client, required this.patientId, this.relative});
  final ApiClient client;
  final String patientId;
  final Map<String, dynamic>? relative;

  @override
  State<_RelativeFormDialog> createState() => _RelativeFormDialogState();
}

class _RelativeFormDialogState extends State<_RelativeFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _relationship;
  late final TextEditingController _whatsapp;
  late final TextEditingController _priority;
  late bool _receivesAlerts;
  bool _saving = false;
  String? _error;
  bool get _isEditing => widget.relative != null;

  @override
  void initState() {
    super.initState();
    final relative = widget.relative ?? const <String, dynamic>{};
    _name = TextEditingController(text: relative['name']?.toString() ?? '');
    _relationship = TextEditingController(text: relative['relationship']?.toString() ?? '');
    _whatsapp = TextEditingController(text: relative['whatsapp']?.toString() ?? '');
    _priority = TextEditingController(text: relative['priority']?.toString() ?? '1');
    _receivesAlerts = relative['receives_alerts'] != false;
  }

  @override
  void dispose() {
    _name.dispose();
    _relationship.dispose();
    _whatsapp.dispose();
    _priority.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _saving = true;
      _error = null;
    });

    final payload = {
      'name': _name.text.trim(),
      'relationship': _relationship.text.trim().isEmpty ? 'Pariente' : _relationship.text.trim(),
      'whatsapp': _normalizeWhatsapp(_whatsapp.text),
      'priority': int.tryParse(_priority.text.trim()) ?? 1,
      'receives_alerts': _receivesAlerts,
    };

    try {
      if (_isEditing) {
        await widget.client.patch('/patients/${widget.patientId}/relatives/${widget.relative!['id']}', payload);
      } else {
        await widget.client.post('/patients/${widget.patientId}/relatives', payload);
      }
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
      title: Text(_isEditing ? 'Modificar pariente' : 'Agregar pariente'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: _name,
                  decoration: const InputDecoration(labelText: 'Nombre', hintText: 'María Pérez'),
                  textInputAction: TextInputAction.next,
                  validator: _required,
                ),
                TextFormField(
                  controller: _relationship,
                  decoration: const InputDecoration(labelText: 'Parentesco', hintText: 'Hija, hijo, esposa, hermano'),
                  textInputAction: TextInputAction.next,
                ),
                TextFormField(
                  controller: _whatsapp,
                  decoration: const InputDecoration(
                    labelText: 'WhatsApp con código de país',
                    hintText: '51997051720',
                    helperText: 'Para Perú usa 51 + número. No hace falta colocar +.',
                  ),
                  keyboardType: TextInputType.phone,
                  textInputAction: TextInputAction.next,
                  validator: _requiredWhatsapp,
                ),
                TextFormField(
                  controller: _priority,
                  decoration: const InputDecoration(labelText: 'Prioridad', hintText: '1'),
                  keyboardType: TextInputType.number,
                  validator: _positiveInt,
                ),
                SwitchListTile(
                  value: _receivesAlerts,
                  onChanged: (value) => setState(() => _receivesAlerts = value),
                  title: const Text('Recibe alertas por WhatsApp'),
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
          label: Text(_saving ? 'Guardando...' : (_isEditing ? 'Guardar cambios' : 'Guardar pariente')),
        ),
      ],
    );
  }
}

class _EmptyRelativesState extends StatelessWidget {
  const _EmptyRelativesState({required this.onCreate});
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.family_restroom_outlined, size: 64),
                const SizedBox(height: 16),
                Text('No hay parientes registrados.', style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 8),
                const Text('Agrega familiares para recibir alertas por WhatsApp cuando el paciente no confirme su medicamento.'),
                const SizedBox(height: 20),
                FilledButton.icon(
                  onPressed: onCreate,
                  icon: const Icon(Icons.person_add_alt_1_outlined),
                  label: const Text('Agregar pariente'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.cloud_off, size: 48),
          const SizedBox(height: 12),
          Text('No se pudo cargar la información: $message', textAlign: TextAlign.center),
          const SizedBox(height: 12),
          FilledButton(onPressed: onRetry, child: const Text('Reintentar')),
        ],
      ),
    );
  }
}

String _patientName(Map<String, dynamic> patient) => '${patient['first_name'] ?? ''} ${patient['last_name'] ?? ''}'.trim();

String _initial(dynamic value) {
  final text = value?.toString().trim() ?? '';
  return text.isEmpty ? '?' : text.substring(0, 1).toUpperCase();
}

String _normalizeWhatsapp(String value) {
  var digits = value.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.startsWith('00')) digits = digits.substring(2);
  return digits;
}

String? _required(String? value) {
  if (value == null || value.trim().isEmpty) return 'Campo requerido';
  return null;
}

String? _requiredWhatsapp(String? value) {
  final required = _required(value);
  if (required != null) return required;
  final normalized = _normalizeWhatsapp(value ?? '');
  if (normalized.length < 8) return 'Número inválido. Usa código de país, ejemplo 51997051720.';
  return null;
}

String? _positiveInt(String? value) {
  final number = int.tryParse(value?.trim() ?? '');
  if (number == null || number < 1) return 'Número inválido';
  return null;
}
