import 'package:flutter_test/flutter_test.dart';
import 'package:mec_chequeflow_android/main.dart';

void main() {
  testWidgets('App smoke test', (WidgetTester tester) async {
    expect(const ChequeFlowApp(), isNotNull);
  });
}
