import 'package:flutter/material.dart';

import 'app/app.dart';
import 'core/auth_session.dart';
import 'core/services/alarm_service.dart';

const apiBaseUrl =
    String.fromEnvironment('API_BASE_URL', defaultValue: '/api/v1');

const tenantId =
    String.fromEnvironment(
      'TENANT_ID',
      defaultValue: '11111111-1111-1111-1111-111111111111',
    );

const authToken =
    String.fromEnvironment(
      'AUTH_TOKEN',
      defaultValue: 'dev-owner',
    );

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await AlarmService.initialize();

  final session = await AuthSession.load(
    baseUrl: apiBaseUrl,
    defaultTenantId: tenantId,
    defaultToken: authToken,
  );

  runApp(
    MedGuardianApp(session: session),
  );
}