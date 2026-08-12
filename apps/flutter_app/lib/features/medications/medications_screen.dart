import 'package:flutter/material.dart';
import '../../core/api_client.dart';
import '../../shared/app_scaffold.dart';

class MedicationsScreen extends StatefulWidget {
  const MedicationsScreen({super.key, required this.client});
  final ApiClient client;

  @override
  State<MedicationsScreen> createState() => _MedicationsScreenState();
}

class _MedicationsScreenState extends State<MedicationsScreen> {
  Future<Map<String, dynamic>>? _future;
  String? _initialPatientId;
  bool _readRouteArguments = false;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_readRouteArguments) return;
    _readRouteArguments = true;

    final args = ModalRoute.of(context)?.settings.arguments;
    if (args is Map && args['patient_id'] != null) {
      _initialPatientId = args['patient_id'].toString();
      _refresh();
    }
  }

  Future<Map<String, dynamic>> _load() async {
    final patientsData = await widget.client.get('/patients');
    final patients = List<Map<String, dynamic>>.from(patientsData['items'] as List? ?? const [])
        .where((patient) => patient['status'] != 'inactive')
        .toList();

    if (_initialPatientId != null) {
      patients.sort((a, b) {
        if (a['id'].toString() == _initialPatientId) return -1;
        if (b['id'].toString() == _initialPatientId) return 1;
        return 0;
      });
    }

    final groups = <Map<String, dynamic>>[];
    var totalMedications = 0;

    for (final patient in patients) {
      final patientId = patient['id'].toString();
      final medicationsData = await widget.client.get('/patients/$patientId/medications');
      final medications = List<Map<String, dynamic>>.from(medicationsData['items'] as List? ?? const [])
          .where((medication) => medication['active'] != false)
          .toList();
      totalMedications += medications.length;

      final schedulesByMedication = <String, List<Map<String, dynamic>>>{};
      for (final medication in medications) {
        final medicationId = medication['id'].toString();
        try {
          final schedulesData = await widget.client.get('/medications/$medicationId/schedules');
          schedulesByMedication[medicationId] = List<Map<String, dynamic>>.from(schedulesData['items'] as List? ?? const []);
        } catch (_) {
          schedulesByMedication[medicationId] = <Map<String, dynamic>>[];
        }
      }

      groups.add({
        'patient': patient,
        'medications': medications,
        'schedulesByMedication': schedulesByMedication,
      });
    }

    return {'groups': groups, 'totalMedications': totalMedications};
  }

  void _refresh() {
    setState(() => _future = _load());
  }

  Future<void> _openMedicationDialog(
    Map<String, dynamic> patient, {
    Map<String, dynamic>? medication,
    List<Map<String, dynamic>> schedules = const [],
  }) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _MedicationFormDialog(
        client: widget.client,
        patient: patient,
        medication: medication,
        schedules: schedules,
      ),
    );

    if (saved == true) {
      _refresh();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(medication == null ? 'Medicamento y horarios registrados.' : 'Medicamento actualizado.')),
        );
      }
    }
  }

  Future<void> _deleteMedication(Map<String, dynamic> medication) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Eliminar medicamento'),
        content: Text('¿Quieres eliminar ${medication['name']}? Las próximas alarmas de este medicamento se cancelarán.'),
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
      await widget.client.delete('/medications/${medication['id']}');
      _refresh();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Medicamento eliminado.')));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('No se pudo eliminar: $error')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      title: 'Medicamentos',
      child: FutureBuilder<Map<String, dynamic>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return _ErrorState(message: snapshot.error.toString(), onRetry: _refresh);
          }

          final data = snapshot.data ?? <String, dynamic>{};
          final groups = List<Map<String, dynamic>>.from(data['groups'] as List? ?? const []);
          final totalMedications = data['totalMedications'] ?? 0;

          if (groups.isEmpty) {
            return _NoPatientsState(onGoToPatients: () => Navigator.of(context).pushReplacementNamed('/patients'));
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
                      Text('Medicamentos por paciente', style: Theme.of(context).textTheme.headlineSmall),
                      const SizedBox(height: 4),
                      Text('Pacientes visibles: ${groups.length} • Medicamentos activos: $totalMedications'),
                    ],
                  ),
                  OutlinedButton.icon(
                    onPressed: () => Navigator.of(context).pushNamed('/patients'),
                    icon: const Icon(Icons.person_add_alt_1_outlined),
                    label: const Text('Agregar persona'),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Expanded(
                child: ListView.separated(
                  itemCount: groups.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 12),
                  itemBuilder: (context, index) {
                    final group = groups[index];
                    final patient = Map<String, dynamic>.from(group['patient'] as Map);
                    final medications = List<Map<String, dynamic>>.from(group['medications'] as List? ?? const []);
                    final schedulesByMedication = Map<String, List<Map<String, dynamic>>>.from(group['schedulesByMedication'] as Map? ?? const {});
                    final patientName = '${patient['first_name']} ${patient['last_name']}'.trim();

                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                CircleAvatar(child: Text(patientName.isEmpty ? '?' : patientName.substring(0, 1).toUpperCase())),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(patientName, style: Theme.of(context).textTheme.titleLarge),
                                      Text('Zona horaria: ${patient['timezone']}'),
                                    ],
                                  ),
                                ),
                                FilledButton.icon(
                                  onPressed: () => _openMedicationDialog(patient),
                                  icon: const Icon(Icons.add_circle_outline),
                                  label: const Text('Agregar medicamento'),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            if (medications.isEmpty)
                              Padding(
                                padding: const EdgeInsets.symmetric(vertical: 12),
                                child: Text('Este paciente todavía no tiene medicamentos registrados.', style: TextStyle(color: Theme.of(context).colorScheme.secondary)),
                              )
                            else
                              for (final medication in medications) ...[
                                _MedicationCard(
                                  medication: medication,
                                  schedules: schedulesByMedication[medication['id'].toString()] ?? const <Map<String, dynamic>>[],
                                  onEdit: () => _openMedicationDialog(
                                    patient,
                                    medication: medication,
                                    schedules: schedulesByMedication[medication['id'].toString()] ?? const <Map<String, dynamic>>[],
                                  ),
                                  onDelete: () => _deleteMedication(medication),
                                ),
                                const SizedBox(height: 8),
                              ],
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

class _MedicationFormDialog extends StatefulWidget {
  const _MedicationFormDialog({required this.client, required this.patient, this.medication, required this.schedules});
  final ApiClient client;
  final Map<String, dynamic> patient;
  final Map<String, dynamic>? medication;
  final List<Map<String, dynamic>> schedules;

  @override
  State<_MedicationFormDialog> createState() => _MedicationFormDialogState();
}

class _MedicationFormDialogState extends State<_MedicationFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _strength;
  late final TextEditingController _pharmaceuticalForm;
  late final TextEditingController _instructions;
  late final TextEditingController _color;
  late final TextEditingController _shape;
  late final TextEditingController _inventoryCount;
  late final TextEditingController _inventoryUnit;
  late final TextEditingController _startDate;
  late final TextEditingController _endDate;
  late final TextEditingController _dailyTimes;
  late final TextEditingController _graceMinutes;
  late final TextEditingController _timezone;
  late final Set<int> _selectedWeekdays;

  bool _saving = false;
  String? _error;
  bool get _isEditing => widget.medication != null;

  @override
  void initState() {
    super.initState();
    final medication = widget.medication ?? const <String, dynamic>{};
    final activeSchedules = widget.schedules.where((schedule) => schedule['active'] != false).toList();
    final firstSchedule = activeSchedules.isNotEmpty ? activeSchedules.first : null;

    _name = TextEditingController(text: medication['name']?.toString() ?? '');
    _strength = TextEditingController(text: medication['strength']?.toString() ?? '');
    _pharmaceuticalForm = TextEditingController(text: medication['pharmaceutical_form']?.toString() ?? 'tableta');
    _instructions = TextEditingController(text: medication['instructions']?.toString() ?? 'Tomar con agua.');
    _color = TextEditingController(text: medication['color']?.toString() ?? '');
    _shape = TextEditingController(text: medication['shape']?.toString() ?? '');
    _inventoryCount = TextEditingController(text: medication['inventory_count']?.toString() ?? '');
    _inventoryUnit = TextEditingController(text: medication['inventory_unit']?.toString() ?? 'tabletas');
    _startDate = TextEditingController(text: medication['start_date']?.toString() ?? _todayDate());
    _endDate = TextEditingController(text: medication['end_date']?.toString() ?? '');
    _dailyTimes = TextEditingController(
      text: activeSchedules.isEmpty ? '08:00' : activeSchedules.map((schedule) => _formatLocalTime(schedule['local_time'])).join(', '),
    );
    _selectedWeekdays = _initialSelectedWeekdays(activeSchedules);
    _graceMinutes = TextEditingController(text: firstSchedule?['grace_minutes']?.toString() ?? '15');
    _timezone = TextEditingController(
      text: _normalizeTimezone(firstSchedule?['timezone']?.toString() ?? widget.patient['timezone']?.toString() ?? 'America/Lima'),
    );
  }

  @override
  void dispose() {
    _name.dispose();
    _strength.dispose();
    _pharmaceuticalForm.dispose();
    _instructions.dispose();
    _color.dispose();
    _shape.dispose();
    _inventoryCount.dispose();
    _inventoryUnit.dispose();
    _startDate.dispose();
    _endDate.dispose();
    _dailyTimes.dispose();
    _graceMinutes.dispose();
    _timezone.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    final normalizedTimes = _normalizeTimes(_dailyTimes.text);
    if (normalizedTimes.isEmpty) {
      setState(() => _error = 'Agrega al menos un horario válido, por ejemplo 08:00.');
      return;
    }
    final selectedDays = _selectedWeekdays.toList()..sort();
    if (selectedDays.isEmpty) {
      setState(() => _error = 'Selecciona al menos un día de la semana.');
      return;
    }

    final patientId = widget.patient['id'].toString();
    final graceMinutes = int.tryParse(_graceMinutes.text.trim()) ?? 15;
    final endDate = _emptyToNull(_endDate.text);
    final medicationPayload = {
      'name': _name.text.trim(),
      'strength': _emptyToNull(_strength.text),
      'pharmaceutical_form': _emptyToNull(_pharmaceuticalForm.text),
      'instructions': _emptyToNull(_instructions.text),
      'color': _emptyToNull(_color.text),
      'shape': _emptyToNull(_shape.text),
      'inventory_count': _decimalOrNull(_inventoryCount.text),
      'inventory_unit': _emptyToNull(_inventoryUnit.text),
      'start_date': _startDate.text.trim(),
      'end_date': endDate,
    };

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      late final String medicationId;
      if (_isEditing) {
        medicationId = widget.medication!['id'].toString();
        await widget.client.patch('/medications/$medicationId', medicationPayload);
        for (final schedule in widget.schedules.where((schedule) => schedule['active'] != false)) {
          await widget.client.delete('/schedules/${schedule['id']}');
        }
      } else {
        final medication = await widget.client.post('/patients/$patientId/medications', medicationPayload);
        medicationId = medication['id'].toString();
      }

      final allDaysSelected = selectedDays.length == 7;
      for (final time in normalizedTimes) {
        await widget.client.post('/medications/$medicationId/schedules', {
          'timezone': _normalizeTimezone(_timezone.text),
          'recurrence_type': allDaysSelected ? 'daily' : 'weekly',
          'recurrence_rule': allDaysSelected ? <String, dynamic>{} : <String, dynamic>{'weekdays': selectedDays},
          'local_time': time,
          'valid_from': _startDate.text.trim(),
          'valid_until': endDate,
          'grace_minutes': graceMinutes,
        });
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
    final patientName = '${widget.patient['first_name']} ${widget.patient['last_name']}';
    return AlertDialog(
      title: Text(_isEditing ? 'Modificar medicamento de $patientName' : 'Agregar medicamento para $patientName'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680),
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: _name,
                  decoration: const InputDecoration(labelText: 'Nombre del medicamento', hintText: 'Losartán'),
                  textInputAction: TextInputAction.next,
                  validator: _required,
                ),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _strength,
                        decoration: const InputDecoration(labelText: 'Concentración', hintText: '50 mg'),
                        textInputAction: TextInputAction.next,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _pharmaceuticalForm,
                        decoration: const InputDecoration(labelText: 'Presentación', hintText: 'tableta'),
                        textInputAction: TextInputAction.next,
                      ),
                    ),
                  ],
                ),
                TextFormField(
                  controller: _instructions,
                  decoration: const InputDecoration(labelText: 'Instrucciones', hintText: 'Tomar 1 tableta con agua.'),
                  textInputAction: TextInputAction.next,
                  maxLines: 2,
                ),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _color,
                        decoration: const InputDecoration(labelText: 'Color', hintText: 'blanco'),
                        textInputAction: TextInputAction.next,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _shape,
                        decoration: const InputDecoration(labelText: 'Forma', hintText: 'redonda'),
                        textInputAction: TextInputAction.next,
                      ),
                    ),
                  ],
                ),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _inventoryCount,
                        decoration: const InputDecoration(labelText: 'Cantidad disponible', hintText: '30'),
                        keyboardType: TextInputType.number,
                        textInputAction: TextInputAction.next,
                        validator: _optionalDecimal,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _inventoryUnit,
                        decoration: const InputDecoration(labelText: 'Unidad', hintText: 'tabletas'),
                        textInputAction: TextInputAction.next,
                      ),
                    ),
                  ],
                ),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _startDate,
                        decoration: const InputDecoration(labelText: 'Inicio', hintText: '2026-06-29'),
                        textInputAction: TextInputAction.next,
                        validator: _requiredDate,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _endDate,
                        decoration: const InputDecoration(labelText: 'Fin opcional', hintText: '2026-07-29'),
                        textInputAction: TextInputAction.next,
                        validator: _optionalDate,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text('Días y horarios de toma', style: Theme.of(context).textTheme.titleMedium),
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      ActionChip(
                        avatar: const Icon(Icons.event_repeat, size: 18),
                        label: const Text('Todos los días'),
                        onPressed: () => setState(() {
                          _selectedWeekdays
                            ..clear()
                            ..addAll(_allWeekdays);
                        }),
                      ),
                      ActionChip(
                        avatar: const Icon(Icons.work_outline, size: 18),
                        label: const Text('Lun a vie'),
                        onPressed: () => setState(() {
                          _selectedWeekdays
                            ..clear()
                            ..addAll(const [0, 1, 2, 3, 4]);
                        }),
                      ),
                      for (final day in _weekdayOptions)
                        FilterChip(
                          label: Text(day.label),
                          selected: _selectedWeekdays.contains(day.index),
                          onSelected: (selected) => setState(() {
                            if (selected) {
                              _selectedWeekdays.add(day.index);
                            } else {
                              _selectedWeekdays.remove(day.index);
                            }
                          }),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    _selectedWeekdays.isEmpty
                        ? 'Selecciona al menos un día.'
                        : 'Se tomará: ${_weekdaysLabel(_selectedWeekdays)}',
                    style: TextStyle(color: _selectedWeekdays.isEmpty ? Theme.of(context).colorScheme.error : null),
                  ),
                ),
                TextFormField(
                  controller: _dailyTimes,
                  decoration: const InputDecoration(
                    labelText: 'Horas de toma',
                    helperText: 'Puedes escribir una o varias horas separadas por coma: 08:00, 13:00, 21:00',
                  ),
                  textInputAction: TextInputAction.next,
                  validator: _required,
                ),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _timezone,
                        decoration: const InputDecoration(
                          labelText: 'Zona horaria',
                          helperText: 'Para Lima, Perú usa America/Lima',
                        ),
                        textInputAction: TextInputAction.next,
                        validator: _required,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _graceMinutes,
                        decoration: const InputDecoration(labelText: 'Minutos de tolerancia'),
                        keyboardType: TextInputType.number,
                        validator: _positiveInt,
                      ),
                    ),
                  ],
                ),
                if (_isEditing) ...[
                  const SizedBox(height: 12),
                  const Text('Al modificar horarios se reemplazan los horarios activos anteriores.'),
                ],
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
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancelar'),
        ),
        FilledButton.icon(
          onPressed: _saving ? null : _submit,
          icon: _saving
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.save_outlined),
          label: Text(_saving ? 'Guardando...' : (_isEditing ? 'Guardar cambios' : 'Guardar medicamento')),
        ),
      ],
    );
  }
}

class _MedicationCard extends StatelessWidget {
  const _MedicationCard({required this.medication, required this.schedules, required this.onEdit, required this.onDelete});
  final Map<String, dynamic> medication;
  final List<Map<String, dynamic>> schedules;
  final VoidCallback? onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final activeSchedules = schedules.where((schedule) => schedule['active'] != false).toList();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: ListTile(
          leading: const CircleAvatar(child: Icon(Icons.medication_liquid_outlined)),
          title: Text('${medication['name']} ${medication['strength'] ?? ''}'.trim()),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (medication['instructions'] != null) Text(medication['instructions'].toString()),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (medication['pharmaceutical_form'] != null) Chip(label: Text(medication['pharmaceutical_form'].toString())),
                  if (medication['color'] != null) Chip(label: Text('Color: ${medication['color']}')),
                  if (medication['shape'] != null) Chip(label: Text('Forma: ${medication['shape']}')),
                  if (medication['inventory_count'] != null) Chip(label: Text('Stock: ${medication['inventory_count']} ${medication['inventory_unit'] ?? ''}'.trim())),
                ],
              ),
              const SizedBox(height: 8),
              if (activeSchedules.isEmpty)
                Text('Sin horarios registrados.', style: TextStyle(color: Theme.of(context).colorScheme.error))
              else
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final schedule in activeSchedules)
                      Chip(
                        avatar: const Icon(Icons.schedule, size: 18),
                        label: Text('${_formatLocalTime(schedule['local_time'])} • ${_scheduleDaysLabel(schedule)}'),
                      ),
                  ],
                ),
            ],
          ),
          trailing: Wrap(
            spacing: 4,
            children: [
              IconButton(
                tooltip: 'Modificar medicamento',
                onPressed: onEdit,
                icon: const Icon(Icons.edit_outlined),
              ),
              IconButton(
                tooltip: 'Eliminar medicamento',
                onPressed: onDelete,
                icon: const Icon(Icons.delete_outline),
              ),
            ],
          ),
          isThreeLine: true,
        ),
      ),
    );
  }
}

class _EmptyMedicationsState extends StatelessWidget {
  const _EmptyMedicationsState({required this.onCreate});
  final VoidCallback? onCreate;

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
                const Icon(Icons.medication_outlined, size: 64),
                const SizedBox(height: 16),
                Text('No hay medicamentos registrados.', style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 8),
                const Text('Agrega un medicamento, los días de la semana y las horas de toma para crear las dosis programadas.'),
                const SizedBox(height: 20),
                FilledButton.icon(
                  onPressed: onCreate,
                  icon: const Icon(Icons.add_circle_outline),
                  label: const Text('Agregar medicamento'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NoPatientsState extends StatelessWidget {
  const _NoPatientsState({required this.onGoToPatients});
  final VoidCallback onGoToPatients;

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
                const Icon(Icons.person_add_alt_1_outlined, size: 64),
                const SizedBox(height: 16),
                Text('Primero registra una persona.', style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 8),
                const Text('Después podrás agregar sus medicamentos y horarios.'),
                const SizedBox(height: 20),
                FilledButton.icon(
                  onPressed: onGoToPatients,
                  icon: const Icon(Icons.person_add_alt_1_outlined),
                  label: const Text('Ir a pacientes'),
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


class _WeekdayOption {
  const _WeekdayOption(this.index, this.label, this.shortLabel);
  final int index;
  final String label;
  final String shortLabel;
}

const _weekdayOptions = <_WeekdayOption>[
  _WeekdayOption(0, 'Lun', 'Lun'),
  _WeekdayOption(1, 'Mar', 'Mar'),
  _WeekdayOption(2, 'Mié', 'Mié'),
  _WeekdayOption(3, 'Jue', 'Jue'),
  _WeekdayOption(4, 'Vie', 'Vie'),
  _WeekdayOption(5, 'Sáb', 'Sáb'),
  _WeekdayOption(6, 'Dom', 'Dom'),
];

const _allWeekdays = <int>[0, 1, 2, 3, 4, 5, 6];

Set<int> _initialSelectedWeekdays(List<Map<String, dynamic>> activeSchedules) {
  if (activeSchedules.isEmpty) return {..._allWeekdays};

  final selected = <int>{};
  for (final schedule in activeSchedules) {
    final recurrenceType = schedule['recurrence_type']?.toString() ?? 'daily';
    final days = _weekdaysFromRule(schedule['recurrence_rule']);
    if (recurrenceType == 'daily' || days.isEmpty) return {..._allWeekdays};
    selected.addAll(days);
  }

  return selected.isEmpty ? {..._allWeekdays} : selected;
}

Set<int> _weekdaysFromRule(dynamic recurrenceRule) {
  if (recurrenceRule is! Map) return <int>{};
  final rawDays = recurrenceRule['weekdays'];
  if (rawDays is! List) return <int>{};

  final days = <int>{};
  for (final rawDay in rawDays) {
    final day = rawDay is int ? rawDay : int.tryParse(rawDay.toString());
    if (day != null && day >= 0 && day <= 6) days.add(day);
  }
  return days;
}

String _weekdaysLabel(Set<int> selectedDays) {
  if (selectedDays.length == 7) return 'Todos los días';
  if (_sameDays(selectedDays, const {0, 1, 2, 3, 4})) return 'Lunes a viernes';
  if (_sameDays(selectedDays, const {5, 6})) return 'Sábado y domingo';

  final labels = <String>[];
  for (final option in _weekdayOptions) {
    if (selectedDays.contains(option.index)) labels.add(option.shortLabel);
  }
  return labels.join(', ');
}

String _scheduleDaysLabel(Map<String, dynamic> schedule) {
  final recurrenceType = schedule['recurrence_type']?.toString() ?? 'daily';
  final days = _weekdaysFromRule(schedule['recurrence_rule']);
  if (recurrenceType == 'daily' || days.length == 7 || days.isEmpty) return 'Todos los días';
  return _weekdaysLabel(days);
}

bool _sameDays(Set<int> a, Set<int> b) => a.length == b.length && a.containsAll(b);

Map<String, dynamic>? _findPatient(List<Map<String, dynamic>> patients, String? id) {
  for (final patient in patients) {
    if (patient['id'].toString() == id) return patient;
  }
  return null;
}

String? _required(String? value) {
  if (value == null || value.trim().isEmpty) return 'Campo requerido';
  return null;
}

String? _requiredDate(String? value) {
  final requiredError = _required(value);
  if (requiredError != null) return requiredError;
  return _optionalDate(value);
}

String? _optionalDate(String? value) {
  final text = value?.trim() ?? '';
  if (text.isEmpty) return null;
  final ok = RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(text);
  return ok ? null : 'Usa el formato AAAA-MM-DD';
}

String? _optionalDecimal(String? value) {
  final text = value?.trim() ?? '';
  if (text.isEmpty) return null;
  return double.tryParse(text.replaceAll(',', '.')) == null ? 'Número inválido' : null;
}

String? _positiveInt(String? value) {
  final text = value?.trim() ?? '';
  final number = int.tryParse(text);
  if (number == null || number < 0) return 'Número inválido';
  return null;
}

String? _emptyToNull(String value) {
  final text = value.trim();
  return text.isEmpty ? null : text;
}

num? _decimalOrNull(String value) {
  final text = value.trim().replaceAll(',', '.');
  if (text.isEmpty) return null;
  return double.tryParse(text);
}

List<String> _normalizeTimes(String value) {
  final matches = RegExp(r'\d{1,2}:\d{2}').allMatches(value);
  final times = <String>[];
  for (final match in matches) {
    final raw = match.group(0)!;
    final parts = raw.split(':');
    final hour = int.tryParse(parts[0]);
    final minute = int.tryParse(parts[1]);
    if (hour == null || minute == null || hour < 0 || hour > 23 || minute < 0 || minute > 59) continue;
    final normalized = '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}:00';
    if (!times.contains(normalized)) times.add(normalized);
  }
  return times;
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

String _formatLocalTime(dynamic value) {
  final text = value?.toString() ?? '';
  if (text.length >= 5) return text.substring(0, 5);
  return text;
}

String _todayDate() => DateTime.now().toIso8601String().split('T').first;
