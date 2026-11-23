import 'package:flutter_test/flutter_test.dart';
import 'package:garage_manager/theme/app_text.dart';

void main() {
  test('AppText token scale has the approved values', () {
    expect(AppText.micro, 9);
    expect(AppText.label, 11);
    expect(AppText.caption, 12);
    expect(AppText.body, 13);
    expect(AppText.subtitle, 14);
    expect(AppText.title, 15);
    expect(AppText.headline, 18);
    expect(AppText.display, 22);
  });
}
