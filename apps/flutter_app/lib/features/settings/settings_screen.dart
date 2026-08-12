import 'package:flutter/material.dart';
import '../../core/api_client.dart';
import '../../shared/app_scaffold.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.client});
  final ApiClient client;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  Future<Map<String, dynamic>>? _future;
  Map<String, dynamic> _settings = <String, dynamic>{};
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<Map<String, dynamic>> _load() async {
    final data = Map<String, dynamic>.from(await widget.client.get('/settings') as Map);
    final settings = Map<String, dynamic>.from(data['settings'] as Map? ?? const {});
    settings.putIfAbsent('alarm_voice', () => false);
    settings.putIfAbsent('large_text', () => false);
    settings.putIfAbsent('language', () => 'es');
    settings.putIfAbsent('theme', () => 'system');
    _settings = settings;
    return settings;
  }

  Future<void> _updateSetting(String key, dynamic value) async {
    final previous = Map<String, dynamic>.from(_settings);
    setState(() {
      _settings[key] = value;
      _saving = true;
    });

    try {
      final response = Map<String, dynamic>.from(await widget.client.patch('/settings', {'settings': _settings}) as Map);
      setState(() {
        _settings = Map<String, dynamic>.from(response['settings'] as Map? ?? _settings);
        _saving = false;
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Configuración guardada.')));
    } catch (error) {
      setState(() {
        _settings = previous;
        _saving = false;
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('No se pudo guardar: $error')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      title: 'Configuración',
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
                  Text('No se pudo cargar configuración: ${snapshot.error}', textAlign: TextAlign.center),
                  const SizedBox(height: 12),
                  FilledButton(onPressed: () => setState(() => _future = _load()), child: const Text('Reintentar')),
                ],
              ),
            );
          }

          return ListView(
            children: [
              if (_saving) const LinearProgressIndicator(),
              Card(
                child: SwitchListTile(
                  value: _settings['alarm_voice'] == true,
                  onChanged: _saving ? null : (value) => _updateSetting('alarm_voice', value),
                  secondary: const Icon(Icons.record_voice_over_outlined),
                  title: const Text('Voz en alarmas'),
                  subtitle: const Text('La alarma podrá leer en voz alta el nombre del medicamento.'),
                ),
              ),
              Card(
                child: SwitchListTile(
                  value: _settings['large_text'] == true,
                  onChanged: _saving ? null : (value) => _updateSetting('large_text', value),
                  secondary: const Icon(Icons.text_increase_outlined),
                  title: const Text('Texto grande'),
                  subtitle: const Text('Activa textos más grandes para adultos mayores.'),
                ),
              ),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.language_outlined),
                  title: const Text('Idioma'),
                  subtitle: Text(_settings['language']?.toString() ?? 'es'),
                ),
              ),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.palette_outlined),
                  title: const Text('Tema'),
                  subtitle: Text(_settings['theme']?.toString() ?? 'system'),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
