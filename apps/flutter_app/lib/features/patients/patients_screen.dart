import 'package:flutter/material.dart';
import '../../core/api_client.dart';
import '../../shared/app_scaffold.dart';
import '../relatives/relatives_screen.dart';

class PatientsScreen extends StatefulWidget {
  const PatientsScreen({super.key, required this.client});
  final ApiClient client;

  @override
  State<PatientsScreen> createState() => _PatientsScreenState();
}

class _PatientsScreenState extends State<PatientsScreen> {
  late Future<dynamic> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<dynamic> _load() => widget.client.get('/patients');

  void _refresh() {
    setState(() {
      _future = _load();
    });
  }

  Future<void> _openPatientDialog({Map<String, dynamic>? patient}) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _PatientFormDialog(client: widget.client, patient: patient),
    );

    if (saved == true) {
      _refresh();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(patient == null ? 'Paciente creado correctamente.' : 'Paciente actualizado.')),
        );
      }
    }
  }

  Future<void> _deactivatePatient(Map<String, dynamic> patient) async {
    final fullName = _patientName(patient);
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Desactivar paciente'),
        content: Text('¿Quieres desactivar a $fullName? También se cancelarán sus próximas alarmas activas.'),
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
    return AppScaffold(
      title: 'Pacientes',
      child: FutureBuilder<dynamic>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return _ErrorState(message: snapshot.error.toString(), onRetry: _refresh);
          }

          final data = snapshot.data as Map<String, dynamic>;
          final items = List<Map<String, dynamic>>.from(data['items'] as List? ?? const []);

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                runSpacing: 12,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Personas bajo cuidado', style: Theme.of(context).textTheme.headlineSmall),
                      const SizedBox(height: 4),
                      const Text('Registra al paciente y luego agrega sus medicamentos y horarios.'),
                    ],
                  ),
                  FilledButton.icon(
                    onPressed: () => _openPatientDialog(),
                    icon: const Icon(Icons.person_add_alt_1_outlined),
                    label: const Text('Agregar persona'),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Expanded(
                child: items.isEmpty
                    ? _EmptyPatientsState(onCreate: () => _openPatientDialog())
                    : ListView.separated(
                        itemCount: items.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final patient = items[index];
                          final fullName = _patientName(patient);
                          return Card(
                            child: ListTile(
                              leading: const CircleAvatar(child: Icon(Icons.person_outline)),
                              title: Text(fullName),
                              subtitle: Text(
                                'Teléfono: ${patient['phone'] ?? 'No registrado'}\nZona horaria: ${patient['timezone']} • Estado: ${patient['status']}',
                              ),
                              isThreeLine: true,
                              trailing: Wrap(
                                spacing: 4,
                                children: [
                                  FilledButton.icon(
                                    onPressed: () => Navigator.of(context).pushNamed(
                                      '/medications',
                                      arguments: {
                                        'patient_id': patient['id'],
                                        'patient_name': fullName,
                                      },
                                    ),
                                    icon: const Icon(Icons.medication_outlined),
                                    label: const Text('Medicamentos'),
                                  ),
                                  FilledButton.icon(
                                    onPressed: () => Navigator.of(context).push(
                                      MaterialPageRoute(
                                        builder: (_) => RelativesScreen(
                                          client: widget.client,
                                          initialPatientId: patient['id']?.toString(),
                                        ),
                                      ),
                                    ),
                                    icon: const Icon(Icons.family_restroom_outlined),
                                    label: const Text('Parientes'),
                                  ),
                                  IconButton(
                                    tooltip: 'Editar paciente',
                                    onPressed: () => _openPatientDialog(patient: patient),
                                    icon: const Icon(Icons.edit_outlined),
                                  ),
                                  IconButton(
                                    tooltip: 'Desactivar paciente',
                                    onPressed: () => _deactivatePatient(patient),
                                    icon: const Icon(Icons.block),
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

class _PatientFormDialog extends StatefulWidget {
  const _PatientFormDialog({required this.client, this.patient});
  final ApiClient client;
  final Map<String, dynamic>? patient;

  @override
  State<_PatientFormDialog> createState() => _PatientFormDialogState();
}

class _PatientFormDialogState extends State<_PatientFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _firstName;
  late final TextEditingController _lastName;
  late final TextEditingController _birthDate;
  late final TextEditingController _phone;
  late final TextEditingController _timezone;
  late final TextEditingController _locale;

  late bool _largeText;
  late bool _voice;
  late bool _highContrast;
  bool _saving = false;
  String? _error;
  bool get _isEditing => widget.patient != null;

  @override
  void initState() {
    super.initState();
    final patient = widget.patient ?? const <String, dynamic>{};
    final accessibility = Map<String, dynamic>.from(patient['accessibility_settings'] as Map? ?? const {});
    _firstName = TextEditingController(text: patient['first_name']?.toString() ?? '');
    _lastName = TextEditingController(text: patient['last_name']?.toString() ?? '');
    _birthDate = TextEditingController(text: patient['birth_date']?.toString() ?? '');
    _phone = TextEditingController(text: patient['phone']?.toString() ?? '');
    _timezone = TextEditingController(text: _normalizeTimezone(patient['timezone']?.toString() ?? 'America/Lima'));
    _locale = TextEditingController(text: patient['locale']?.toString() ?? 'es');
    _largeText = accessibility['large_text'] != false;
    _voice = accessibility['voice'] != false;
    _highContrast = accessibility['high_contrast'] != false;
  }

  @override
  void dispose() {
    _firstName.dispose();
    _lastName.dispose();
    _birthDate.dispose();
    _phone.dispose();
    _timezone.dispose();
    _locale.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _saving = true;
      _error = null;
    });

    final payload = {
      'first_name': _firstName.text.trim(),
      'last_name': _lastName.text.trim(),
      'birth_date': _emptyToNull(_birthDate.text),
      'timezone': _normalizeTimezone(_timezone.text),
      'locale': _locale.text.trim().isEmpty ? 'es' : _locale.text.trim(),
      'phone': _emptyToNull(_phone.text),
      'accessibility_settings': {
        'large_text': _largeText,
        'voice': _voice,
        'high_contrast': _highContrast,
      },
    };

    try {
      if (_isEditing) {
        await widget.client.patch('/patients/${widget.patient!['id']}', payload);
      } else {
        await widget.client.post('/patients', payload);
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
      title: Text(_isEditing ? 'Editar persona' : 'Agregar persona'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: _firstName,
                  decoration: const InputDecoration(labelText: 'Nombre'),
                  textInputAction: TextInputAction.next,
                  validator: _required,
                ),
                TextFormField(
                  controller: _lastName,
                  decoration: const InputDecoration(labelText: 'Apellido'),
                  textInputAction: TextInputAction.next,
                  validator: _required,
                ),
                TextFormField(
                  controller: _birthDate,
                  decoration: const InputDecoration(labelText: 'Fecha de nacimiento opcional', hintText: '1952-05-16'),
                  textInputAction: TextInputAction.next,
                  validator: _optionalDate,
                ),
                TextFormField(
                  controller: _phone,
                  decoration: const InputDecoration(labelText: 'Teléfono opcional', hintText: '+51999999999'),
                  textInputAction: TextInputAction.next,
                ),
                TextFormField(
                  controller: _timezone,
                  decoration: const InputDecoration(labelText: 'Zona horaria', helperText: 'Para Lima, Perú usa America/Lima'),
                  textInputAction: TextInputAction.next,
                  validator: _required,
                ),
                TextFormField(
                  controller: _locale,
                  decoration: const InputDecoration(labelText: 'Idioma', hintText: 'es'),
                  textInputAction: TextInputAction.next,
                ),
                const SizedBox(height: 12),
                SwitchListTile(
                  value: _largeText,
                  onChanged: (value) => setState(() => _largeText = value),
                  title: const Text('Texto grande'),
                ),
                SwitchListTile(
                  value: _voice,
                  onChanged: (value) => setState(() => _voice = value),
                  title: const Text('Avisos por voz'),
                ),
                SwitchListTile(
                  value: _highContrast,
                  onChanged: (value) => setState(() => _highContrast = value),
                  title: const Text('Alto contraste'),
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
          label: Text(_saving ? 'Guardando...' : (_isEditing ? 'Guardar cambios' : 'Guardar persona')),
        ),
      ],
    );
  }
}

class _EmptyPatientsState extends StatelessWidget {
  const _EmptyPatientsState({required this.onCreate});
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
                const Icon(Icons.people_alt_outlined, size: 64),
                const SizedBox(height: 16),
                Text('Aún no tienes pacientes.', style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 8),
                const Text('Agrega una persona para controlar sus medicamentos desde tu cuenta.'),
                const SizedBox(height: 20),
                FilledButton.icon(
                  onPressed: onCreate,
                  icon: const Icon(Icons.person_add_alt_1_outlined),
                  label: const Text('Agregar persona'),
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

String? _required(String? value) {
  if (value == null || value.trim().isEmpty) return 'Campo requerido';
  return null;
}

String? _optionalDate(String? value) {
  final text = value?.trim() ?? '';
  if (text.isEmpty) return null;
  final ok = RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(text);
  return ok ? null : 'Usa el formato AAAA-MM-DD';
}

String? _emptyToNull(String value) {
  final text = value.trim();
  return text.isEmpty ? null : text;
}

String _normalizeTimezone(String value) {
  final raw = value.trim();
  if (raw.isEmpty) return 'America/Lima';
  final key = raw.toLowerCase().replaceAll(' ', '_');
  switch (key) {
    case 'lima':
    case 'peru':
    case 'perú':
    case 'america/lima':
      return 'America/Lima';
    case 'bolivia':
    case 'america/la_paz':
      return 'America/La_Paz';
    default:
      return raw;
  }
}
