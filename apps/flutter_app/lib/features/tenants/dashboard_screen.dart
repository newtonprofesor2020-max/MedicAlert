import 'package:flutter/material.dart';
import '../../core/api_client.dart';
import '../../shared/app_scaffold.dart';

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key, required this.client});
  final ApiClient client;

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      title: 'Resumen de hoy',
      child: AsyncPanel(
        loader: () => client.get('/dashboard/today'),
        builder: (context, data) {
          final summary = Map<String, dynamic>.from(data['summary'] as Map);
          return GridView.count(
            crossAxisCount: MediaQuery.of(context).size.width > 700 ? 3 : 1,
            mainAxisSpacing: 16,
            crossAxisSpacing: 16,
            childAspectRatio: 2.5,
            children: [
              _MetricCard(label: 'Programadas', value: summary['scheduled'].toString(), icon: Icons.event_available),
              _MetricCard(label: 'Confirmadas', value: summary['confirmed'].toString(), icon: Icons.check_circle_outline),
              _MetricCard(label: 'Omitidas', value: summary['missed'].toString(), icon: Icons.warning_amber_outlined),
            ],
          );
        },
      ),
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({required this.label, required this.value, required this.icon});
  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Row(
          children: [Icon(icon, size: 40), const SizedBox(width: 18), Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [Text(label), Text(value, style: Theme.of(context).textTheme.headlineMedium)]),],
        ),
      ),
    );
  }
}
