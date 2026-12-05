import 'package:flutter_test/flutter_test.dart';

import 'package:emergency_response_app/models/models.dart';

void main() {
  test('EmergencyCategory maps cleanly to backend API values', () {
    expect(EmergencyCategory.personalSafety.apiValue, 'personal_safety');
    expect(EmergencyCategory.naturalDisaster.apiValue, 'natural_disaster');
    expect(EmergencyCategoryX.fromApi('fire'), EmergencyCategory.fire);
  });
}
