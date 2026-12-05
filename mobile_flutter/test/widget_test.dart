import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:emergency_response_app/app.dart';
import 'package:emergency_response_app/core/theme/theme_controller.dart';
import 'package:emergency_response_app/state/auth_provider.dart';
import 'package:emergency_response_app/state/sos_provider.dart';

void main() {
  testWidgets('EmergencyResponseApp renders initial route with ThemeController', (WidgetTester tester) async {
    final theme = ThemeController();
    final auth = AuthProvider();
    final sos = SosProvider(apiClient: auth.apiClient);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: theme),
          ChangeNotifierProvider.value(value: auth),
          ChangeNotifierProvider.value(value: sos),
        ],
        child: const EmergencyResponseApp(),
      ),
    );

    expect(find.text('AI Emergency Response'), findsOneWidget);
  });
}
