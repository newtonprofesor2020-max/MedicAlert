import 'package:flutter/material.dart';
import '../../core/api_client.dart';
import '../../core/download_helper.dart';
import '../../shared/app_scaffold.dart';

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key, required this.client});
  final ApiClient client;

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  bool _downloading = false;

  Future<dynamic> _load() => widget.client.get('/dashboard/compliance?days=30');

  Future<void> _downloadCsv(BuildContext context) async {
    setState(() => _downloading = true);

    try {
      final report = await widget.client.post('/reports', {
        'report_type': 'compliance',
        'parameters': {'days': 30},
      });

      final reportId = report['id'].toString();
      final file = await widget.client.getDownload('/reports/$reportId/download');

      await downloadBytes(
        filename: file.filename ?? 'medguardian-reporte-$reportId.csv',
        bytes: file.bytes,
        mimeType: file.contentType,
      );

      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Reporte descargado: $reportId')),
      );
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo descargar el reporte: $error')),
      );
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      title: 'Reportes',
      child: AsyncPanel(
        loader: _load,
        builder: (context, data) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Cumplimiento últimos 30 días', style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 12),
            Text('Total programado: ${data['total']}'),
            Text('Confirmadas: ${data['confirmed']}'),
            Text('Tasa: ${((data['compliance_rate'] as num) * 100).toStringAsFixed(1)}%'),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: _downloading ? null : () => _downloadCsv(context),
              icon: _downloading
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.file_download_outlined),
              label: Text(_downloading ? 'Generando...' : 'Descargar CSV'),
            ),
          ],
        ),
      ),
    );
  }
}
