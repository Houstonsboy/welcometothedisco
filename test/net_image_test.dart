// test/net_image_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:welcometothedisco/widgets/net_image.dart';

void main() {
  group('NetImage.decodeWidthFor', () {
    test('decodes a 40 px avatar at 40 x pixel ratio, not 640', () {
      expect(NetImage.decodeWidthFor(40, 40, 3), 120);
    });

    test('uses the larger side so BoxFit.cover still fills the box', () {
      expect(NetImage.decodeWidthFor(60, 130, 2), 260);
      expect(NetImage.decodeWidthFor(null, 50, 2), 100);
    });

    test('full resolution when no size is given or the size is unbounded', () {
      expect(NetImage.decodeWidthFor(null, null, 3), isNull);
      expect(NetImage.decodeWidthFor(double.infinity, null, 3), isNull);
      expect(NetImage.decodeWidthFor(0, 0, 3), isNull);
    });
  });
}
