import 'package:flutter_test/flutter_test.dart';

import 'package:emergency_response_app/core/maps/osrm_routing_service.dart';
import 'package:emergency_response_app/core/maps/overpass_service.dart';

void main() {
  test('OverpassService parses hospital, clinic, police, fire_station and pharmacy nodes/ways', () {
    const sampleJson = '''
    {
      "elements": [
        {
          "type": "node",
          "id": 101,
          "lat": 28.6315,
          "lon": 77.2167,
          "tags": {"amenity": "hospital", "name": "City Care Hospital", "phone": "+9111223344"}
        },
        {
          "type": "way",
          "id": 202,
          "center": {"lat": 28.6350, "lon": 77.2200},
          "tags": {"amenity": "fire_station", "name": "Central Fire Station"}
        },
        {
          "type": "node",
          "id": 303,
          "lat": 28.6290,
          "lon": 77.2110,
          "tags": {"amenity": "police"}
        }
      ]
    }
    ''';

    final facilities = OverpassService.parseOverpassJson(sampleJson);
    expect(facilities.length, 3);
    expect(facilities[0].type, FacilityType.hospital);
    expect(facilities[0].name, 'City Care Hospital');
    expect(facilities[1].type, FacilityType.fireStation);
    expect(facilities[1].location.latitude, 28.6350);
    expect(facilities[2].type, FacilityType.police);
    expect(facilities[2].name, 'Police Station');
  });

  test('OsrmRoutingService parses GeoJSON polyline, distance and duration', () {
    const sampleOsrm = '''
    {
      "code": "Ok",
      "routes": [
        {
          "distance": 2450.5,
          "duration": 310.2,
          "geometry": {
            "type": "LineString",
            "coordinates": [
              [77.2167, 28.6315],
              [77.2190, 28.6340],
              [77.2210, 28.6360]
            ]
          }
        }
      ]
    }
    ''';

    final route = OsrmRoutingService.parseOsrmResponse(sampleOsrm);
    expect(route.distanceMeters, 2450.5);
    expect(route.durationSeconds, 310.2);
    expect(route.polylinePoints.length, 3);
    expect(route.polylinePoints.first.latitude, 28.6315);
    expect(route.polylinePoints.first.longitude, 77.2167);
  });
}
