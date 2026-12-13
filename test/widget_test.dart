// This is a basic Flutter widget test.
//
// To perform an interaction with a widget in your test, use the WidgetTester
// utility in the flutter_test package. For example, you can send tap and scroll
// gestures. You can also use WidgetTester to find child widgets in the widget
// tree, read text, and verify that the values of widget properties are correct.

import 'package:flutter_test/flutter_test.dart';
import 'package:jewish_radio/main.dart';

void main() {
  test('Station list contains the configured stations', () {
    expect(stations, isNotEmpty);
    expect(stations.first.name, 'קול חי רדיו');
    final kolBarama =
        stations.singleWhere((station) => station.name == 'קול ברמה');
    expect(kolBarama.streamUrl, 'http://kb.cdnwz.net/kol_barama');
  });
}
