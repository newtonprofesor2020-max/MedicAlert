import 'package:flutter/material.dart';
import '../core/auth_session.dart';
import '../core/session_scope.dart';
import '../features/admin/admin_screen.dart';
import '../features/auth/login_screen.dart';
import '../features/doses/patient_alarm_screen.dart';
import '../features/incidents/incidents_screen.dart';
import '../features/medications/medications_screen.dart';
import '../features/patients/patients_screen.dart';
import '../features/reports/reports_screen.dart';
import '../features/settings/settings_screen.dart';
import '../features/tenants/dashboard_screen.dart';

class MedGuardianApp extends StatefulWidget {
  const MedGuardianApp({super.key, required this.session});

  final AuthSession session;

  @override
  State<MedGuardianApp> createState() => _MedGuardianAppState();
}

class _MedGuardianAppState extends State<MedGuardianApp> {
  @override
  void initState() {
    super.initState();
    widget.session.addListener(_onSessionChanged);
  }

  @override
  void dispose() {
    widget.session.removeListener(_onSessionChanged);
    super.dispose();
  }

  void _onSessionChanged() => setState(() {});

  @override
  Widget build(BuildContext context) {
    final theme = ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal),
      useMaterial3: true,
      textTheme: const TextTheme(bodyLarge: TextStyle(fontSize: 18), bodyMedium: TextStyle(fontSize: 16)),
    );

    if (!widget.session.isAuthenticated) {
      return MaterialApp(
        title: 'MedGuardian',
        debugShowCheckedModeBanner: false,
        theme: theme,
        darkTheme: ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal, brightness: Brightness.dark), useMaterial3: true),
        home: LoginScreen(session: widget.session),
      );
    }

    final client = widget.session.client;
    return SessionScope(
      session: widget.session,
      child: MaterialApp(
        title: 'MedGuardian',
        debugShowCheckedModeBanner: false,
        theme: theme,
        darkTheme: ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal, brightness: Brightness.dark), useMaterial3: true),
        routes: {
          '/': (_) => DashboardScreen(client: client),
          '/patients': (_) => PatientsScreen(client: client),
          '/medications': (_) => MedicationsScreen(client: client),
          '/alarm': (_) => PatientAlarmScreen(client: client),
          '/incidents': (_) => IncidentsScreen(client: client),
          '/reports': (_) => ReportsScreen(client: client),
          '/settings': (_) => SettingsScreen(client: client),
          '/admin': (_) => AdminScreen(client: client),
        },
      ),
    );
  }
}
