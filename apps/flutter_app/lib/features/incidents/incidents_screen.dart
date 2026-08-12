import 'package:flutter/material.dart';
import '../../core/api_client.dart';
import '../../shared/app_scaffold.dart';

class IncidentsScreen extends StatelessWidget {
  const IncidentsScreen({super.key, required this.client});
  final ApiClient client;

  Future<void> _ack(BuildContext context, String id) async {
    await client.post('/incidents/$id/acknowledge', {'note': 'Atendido desde panel'});
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Incidente reconocido.')));
  }

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      title: 'Incidentes',
      child: AsyncPanel(
        loader: () => client.get('/incidents'),
        builder: (context, data) {
          final items = List<Map<String, dynamic>>.from(data['items'] as List);
          if (items.isEmpty) return const Center(child: Text('No hay incidentes abiertos.'));
          return ListView.separated(
            itemCount: items.length,
            separatorBuilder: (_, __) => const Divider(),
            itemBuilder: (context, index) {
              final incident = items[index];
              return ListTile(
                leading: const Icon(Icons.warning_amber_outlined),
                title: Text('Incidente ${incident['status']}'),
                subtitle: Text('Abierto: ${incident['opened_at']}'),
                trailing: FilledButton(onPressed: () => _ack(context, incident['id'].toString()), child: const Text('Reconocer')),
              );
            },
          );
        },
      ),
    );
  }
}
