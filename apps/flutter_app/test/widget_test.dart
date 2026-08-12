import 'package:flutter_test/flutter_test.dart';
import 'package:medguardian_app/app/app.dart';
import 'package:medguardian_app/core/api_client.dart';

void main() {
  testWidgets('app renders', (tester) async {
    await tester.pumpWidget(MedGuardianApp(client: ApiClient(baseUrl: 'http://localhost:8000/api/v1', tenantId: '11111111-1111-1111-1111-111111111111', token: 'dev-owner')));
    expect(find.text('Resumen de hoy'), findsOneWidget);
  });
}
