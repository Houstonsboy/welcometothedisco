// test/initial_routes_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:welcometothedisco/main.dart';

void main() {
  test('the app starts with only the splash route (no hidden shell beneath it)', () {
    final routes = MyApp.initialRoutes('/');
    expect(routes, hasLength(1));
    expect(routes.single.settings.name, '/splash');
  });
}
