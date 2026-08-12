import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../core/offline_queue.dart';
import '../../core/services/alarm_service.dart';
import '../../shared/app_scaffold.dart';

class PatientAlarmScreen extends StatefulWidget {
  const PatientAlarmScreen({super.key, required this.client});
  final ApiClient client;

  @override
  State<PatientAlarmScreen> createState() => _PatientAlarmScreenState();
}

class _PatientAlarmScreenState extends State<PatientAlarmScreen> {
  late Future<Map<String, dynamic>?> _nextOccurrenceFuture;
  final Set<String> _completedLocally = <String>{};
  bool _confirming = false;
  bool _checkingAlarm = false;
  bool _alarmDialogOpen = false;
  bool _soundReady = false;
  Timer? _alarmTimer;
  Timer? _repeatAlarmTimer;
  Map<String, dynamic>? _activeAlarmOccurrence;
  String? _activeAlarmOccurrenceId;

  static const Duration _alarmRepeatEvery = Duration(minutes: 1);

  @override
  void initState() {
    super.initState();
    AlarmService.initialize();
    _nextOccurrenceFuture = _nextOccurrence();
    _startAlarmWatcher();
  }

  @override
  void dispose() {
    _alarmTimer?.cancel();
    _stopRepeatingAlarm();
    super.dispose();
  }

  void _reloadNextOccurrence() {
    _nextOccurrenceFuture = _nextOccurrence();
  }

  Future<void> _prepareSound() async {
    await AlarmService.testAlarm(
      title: '🔊 Prueba de sonido',
      body: 'Sonido de alarma activado.',
    );
    if (!mounted) return;

    setState(() => _soundReady = true);

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Sonido de alarma activado. La próxima alarma ya podrá sonar.'),
        duration: Duration(seconds: 4),
      ),
    );
  }

  void _startAlarmWatcher() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkAndTriggerAlarm();
    });

    _alarmTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      _checkAndTriggerAlarm();
    });
  }

  Future<void> _checkAndTriggerAlarm() async {
    if (_checkingAlarm || !mounted) return;

    // Si ya hay una alarma activa, la repetición queda en un temporizador local.
    // Esto evita que deje de sonar cuando el backend cambia la dosis a missed.
    final activeId = _activeAlarmOccurrenceId;
    if (activeId != null && !_completedLocally.contains(activeId)) {
      return;
    }

    _checkingAlarm = true;

    try {
      final occurrence = await _nextOccurrence();
      if (!mounted || occurrence == null) return;

      final occurrenceId = occurrence['id']?.toString();
      final scheduledUtcText = occurrence['scheduled_at_utc']?.toString();
      final status = occurrence['status']?.toString();

      if (occurrenceId == null ||
          occurrenceId.isEmpty ||
          scheduledUtcText == null ||
          scheduledUtcText.isEmpty ||
          _completedLocally.contains(occurrenceId)) {
        return;
      }

      final scheduledUtc = DateTime.tryParse(scheduledUtcText)?.toUtc();
      if (scheduledUtc == null) return;

      final nowUtc = DateTime.now().toUtc();
      final isDue = status == 'overdue' ||
          nowUtc.isAfter(scheduledUtc) ||
          nowUtc.isAtSameMomentAs(scheduledUtc);

      if (!isDue) return;

      _startRepeatingAlarm(occurrence);

      if (!mounted) return;

      setState(() {
        _reloadNextOccurrence();
      });
    } catch (error) {
      debugPrint('No se pudo verificar la alarma: $error');
    } finally {
      _checkingAlarm = false;
    }
  }

  void _startRepeatingAlarm(Map<String, dynamic> occurrence) {
    final occurrenceId = occurrence['id']?.toString();
    if (occurrenceId == null || occurrenceId.isEmpty || !mounted) return;

    if (_activeAlarmOccurrenceId == occurrenceId) return;

    _stopRepeatingAlarm();

    _activeAlarmOccurrenceId = occurrenceId;
    _activeAlarmOccurrence = Map<String, dynamic>.from(occurrence);

    _playAndDisplayActiveAlarm(isRepeat: false);

    _repeatAlarmTimer = Timer.periodic(_alarmRepeatEvery, (_) {
      _playAndDisplayActiveAlarm(isRepeat: true);
    });
  }

  void _stopRepeatingAlarm([String? occurrenceId]) {
    if (occurrenceId != null &&
        _activeAlarmOccurrenceId != null &&
        _activeAlarmOccurrenceId != occurrenceId) {
      return;
    }

    _repeatAlarmTimer?.cancel();
    _repeatAlarmTimer = null;
    _activeAlarmOccurrence = null;
    _activeAlarmOccurrenceId = null;
  }

  void _playAndDisplayActiveAlarm({required bool isRepeat}) {
    final occurrence = _activeAlarmOccurrence;
    final occurrenceId = _activeAlarmOccurrenceId;

    if (!mounted || occurrence == null || occurrenceId == null) return;

    if (_completedLocally.contains(occurrenceId)) {
      _stopRepeatingAlarm(occurrenceId);
      return;
    }

    _playAlarmForOccurrence(occurrence, isRepeat: isRepeat);

    if (!_alarmDialogOpen) {
      _showAlarmDialog(occurrence);
    }
  }

  Future<void> _playAlarmForOccurrence(
    Map<String, dynamic> occurrence, {
    required bool isRepeat,
  }) async {
    final medicationName = _text(occurrence, 'medication_name', fallback: 'tu medicamento');
    final strength = _text(occurrence, 'medication_strength');
    final form = _text(occurrence, 'medication_form');
    final presentation = [strength, form].where((item) => item != '—').join(' · ');
    final body = presentation.isEmpty
        ? 'Es hora de tomar $medicationName.'
        : 'Es hora de tomar $medicationName ($presentation).';

    await AlarmService.testAlarm(
      title: isRepeat ? '💊 Recordatorio de medicamento' : '💊 Es hora de tomar',
      body: body,
    );

    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(isRepeat ? 'Recordatorio: $body' : body),
        duration: const Duration(seconds: 8),
      ),
    );
  }

  void _showAlarmDialog(Map<String, dynamic> occurrence) {
    if (_alarmDialogOpen || !mounted) return;

    _alarmDialogOpen = true;

    final medicationName = _text(occurrence, 'medication_name', fallback: 'Medicamento sin nombre');
    final strength = _text(occurrence, 'medication_strength');
    final form = _text(occurrence, 'medication_form');
    final instructions = _text(occurrence, 'medication_instructions', fallback: 'Sin instrucciones registradas.');
    final presentation = [strength, form].where((item) => item != '—').join(' · ');

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('💊 Es hora de tomar'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                medicationName.toUpperCase(),
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
              ),
              if (presentation.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(presentation, style: const TextStyle(fontSize: 18)),
              ],
              const SizedBox(height: 8),
              Text(instructions),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () async {
                await AlarmService.testAlarm(
                  title: '🔊 Prueba de sonido',
                  body: 'Sonido de alarma activado.',
                );
                if (mounted) setState(() => _soundReady = true);
              },
              child: const Text('Probar sonido'),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cerrar'),
            ),
            FilledButton(
              onPressed: _confirming
                  ? null
                  : () {
                      Navigator.of(dialogContext).pop();
                      _confirm(context, occurrence);
                    },
              child: const Text('Ya la tomé'),
            ),
          ],
        );
      },
    ).whenComplete(() {
      _alarmDialogOpen = false;
    });
  }

  Future<Map<String, dynamic>?> _nextOccurrence() async {
    final patients = await widget.client.get('/patients');
    final patientItems = List<Map<String, dynamic>>.from((patients['items'] as List?) ?? const []);
    if (patientItems.isEmpty) return null;

    final nowUtc = DateTime.now().toUtc();
    // La alarma consulta 24 horas hacia adelante, pero deja una ventana corta
    // hacia atras para no perder dosis que acaban de vencer por segundos/minutos.
    final fromAt = Uri.encodeComponent(nowUtc.subtract(const Duration(hours: 2)).toIso8601String());
    final toAt = Uri.encodeComponent(nowUtc.add(const Duration(hours: 24)).toIso8601String());
    final allOccurrences = <Map<String, dynamic>>[];

    for (final patient in patientItems) {
      final patientId = patient['id'];
      if (patientId == null) continue;
      final response = await widget.client.get('/patients/$patientId/dose-occurrences?from_at=$fromAt&to_at=$toAt');
      final items = List<Map<String, dynamic>>.from((response['items'] as List?) ?? const []);
      allOccurrences.addAll(items.where((item) {
        final status = item['status']?.toString();
        final occurrenceId = item['id']?.toString();
        final pending = status == 'scheduled' || status == 'overdue' || status == 'missed';
        final alreadyCompletedHere = occurrenceId != null && _completedLocally.contains(occurrenceId);
        return pending && !alreadyCompletedHere;
      }));
    }

    if (allOccurrences.isEmpty) return null;
    allOccurrences.sort((a, b) {
      final aDate = DateTime.tryParse(a['scheduled_at_utc']?.toString() ?? '') ?? DateTime.fromMillisecondsSinceEpoch(0);
      final bDate = DateTime.tryParse(b['scheduled_at_utc']?.toString() ?? '') ?? DateTime.fromMillisecondsSinceEpoch(0);
      return aDate.compareTo(bDate);
    });

    return allOccurrences.first;
  }

  Future<void> _confirm(BuildContext context, Map<String, dynamic> occurrence) async {
    if (_confirming) return;

    final occurrenceId = occurrence['id']?.toString();
    if (occurrenceId == null || occurrenceId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No se pudo identificar la dosis.')));
      return;
    }

    setState(() => _confirming = true);

    final payload = {
      'confirmed_at_client': DateTime.now().toUtc().toIso8601String(),
      'method': 'manual',
      'battery_percent': null,
      'location': null,
      'note': 'Confirmado desde Flutter demo'
    };

    try {
      await widget.client.post(
        '/dose-occurrences/$occurrenceId/confirm',
        payload,
        idempotencyKey: 'flutter-$occurrenceId-${DateTime.now().millisecondsSinceEpoch}',
      );
      _completedLocally.add(occurrenceId);
      _stopRepeatingAlarm(occurrenceId);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Dosis confirmada. Cargando la siguiente dosis.')));
      }
    } catch (_) {
      await OfflineQueue().enqueueConfirmation({
        'occurrence_id': occurrenceId,
        'payload': payload,
        'idempotency_key': 'offline-$occurrenceId-${DateTime.now().millisecondsSinceEpoch}'
      });
      _completedLocally.add(occurrenceId);
      _stopRepeatingAlarm(occurrenceId);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Sin conexión. Confirmación guardada y se muestra la siguiente dosis.')),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _confirming = false;
          _reloadNextOccurrence();
        });
      }
    }
  }

  String _text(Map<String, dynamic> occurrence, String key, {String fallback = '—'}) {
    final value = occurrence[key];
    if (value == null) return fallback;
    final text = value.toString().trim();
    return text.isEmpty ? fallback : text;
  }

  String _localTime(Map<String, dynamic> occurrence) {
    final value = _text(occurrence, 'schedule_local_time');
    if (value == '—') return _fallbackTime(occurrence);
    return value.length >= 5 ? value.substring(0, 5) : value;
  }

  String _fallbackTime(Map<String, dynamic> occurrence) {
    final parsed = DateTime.tryParse(_text(occurrence, 'scheduled_at_utc', fallback: ''));
    if (parsed == null) return '—';
    final local = parsed.toLocal();
    return '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
  }

  String _dateLabel(String? isoDate) {
    if (isoDate == null || isoDate.trim().isEmpty) return '—';
    final date = DateTime.tryParse(isoDate.trim());
    if (date == null) return isoDate;
    const days = ['lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo'];
    final dayName = days[date.weekday - 1];
    final day = date.day.toString().padLeft(2, '0');
    final month = date.month.toString().padLeft(2, '0');
    return '$dayName $day/$month/${date.year}';
  }

  String _shortDate(String? isoDate) {
    if (isoDate == null || isoDate.trim().isEmpty) return '—';
    final date = DateTime.tryParse(isoDate.trim());
    if (date == null) return isoDate;
    final day = date.day.toString().padLeft(2, '0');
    final month = date.month.toString().padLeft(2, '0');
    return '$day/$month/${date.year}';
  }

  Widget _detail(IconData icon, String label, String value) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        border: Border.all(color: Colors.black12),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(value, style: const TextStyle(fontSize: 16)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      title: 'Próxima dosis',
      child: FutureBuilder<Map<String, dynamic>?>(
        future: _nextOccurrenceFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(child: Text('No se pudo cargar la próxima dosis: ${snapshot.error}'));
          }

          final occurrence = snapshot.data;
          if (occurrence == null) return const Center(child: Text('No hay dosis próximas.'));

          final medicationName = _text(occurrence, 'medication_name', fallback: 'Medicamento sin nombre');
          final strength = _text(occurrence, 'medication_strength');
          final form = _text(occurrence, 'medication_form');
          final instructions = _text(occurrence, 'medication_instructions', fallback: 'Sin instrucciones registradas.');
          final patientName = '${_text(occurrence, 'patient_first_name', fallback: '')} ${_text(occurrence, 'patient_last_name', fallback: '')}'.trim();
          final scheduledDate = _dateLabel(occurrence['scheduled_local_date']?.toString());
          final scheduledTime = _localTime(occurrence);
          final timezone = _text(occurrence, 'schedule_timezone');
          final medicationStart = _shortDate(occurrence['medication_start_date']?.toString());
          final scheduleStart = _shortDate(occurrence['schedule_valid_from']?.toString());
          final grace = _text(occurrence, 'schedule_grace_minutes', fallback: '0');
          final color = _text(occurrence, 'medication_color');
          final shape = _text(occurrence, 'medication_shape');
          final presentation = [strength, form].where((item) => item != '—').join(' · ');
          final appearance = [color, shape].where((item) => item != '—').join(' · ');

          return Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 620),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(28),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Colors.teal.withOpacity(0.08),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Text(
                            'Alarma activa · consulta próximas 24 horas',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                        const SizedBox(height: 16),
                        const Icon(Icons.alarm, size: 76),
                        const SizedBox(height: 16),
                        Text('ES HORA DE TOMAR', style: Theme.of(context).textTheme.titleMedium),
                        const SizedBox(height: 6),
                        Text(
                          medicationName.toUpperCase(),
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        if (presentation.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text(presentation, textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleLarge),
                        ],
                        const SizedBox(height: 8),
                        Text(instructions, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyLarge),
                        const SizedBox(height: 18),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: _soundReady ? null : _prepareSound,
                            icon: Icon(_soundReady ? Icons.volume_up : Icons.volume_up_outlined),
                            label: Text(_soundReady ? 'Sonido de alarma activado' : 'Activar sonido de alarma'),
                          ),
                        ),
                        const SizedBox(height: 18),
                        _detail(Icons.person_outline, 'Paciente', patientName.isEmpty ? '—' : patientName),
                        const SizedBox(height: 10),
                        _detail(Icons.event, 'Día programado', scheduledDate),
                        const SizedBox(height: 10),
                        _detail(Icons.schedule, 'Hora programada', '$scheduledTime  ·  $timezone'),
                        const SizedBox(height: 10),
                        _detail(Icons.medication_outlined, 'Inicio del medicamento', medicationStart),
                        const SizedBox(height: 10),
                        _detail(Icons.calendar_month_outlined, 'Inicio del horario', scheduleStart),
                        const SizedBox(height: 10),
                        _detail(Icons.timer_outlined, 'Tolerancia de confirmación', '$grace minutos'),
                        if (appearance.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          _detail(Icons.color_lens_outlined, 'Color / forma', appearance),
                        ],
                        const SizedBox(height: 24),
                        SizedBox(
                          width: double.infinity,
                          height: 56,
                          child: FilledButton(
                            onPressed: _confirming ? null : () => _confirm(context, occurrence),
                            child: Text(_confirming ? 'Confirmando...' : 'Ya la tomé'),
                          ),
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          height: 56,
                          child: OutlinedButton(
                            onPressed: () => ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Posponer todavía no está implementado.')),
                            ),
                            child: const Text('Posponer'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
