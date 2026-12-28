import 'package:flutter_test/flutter_test.dart';
import 'package:smart_exam_grader/main.dart';

void main() {
  testWidgets('App renders landing screen with brand and entry button',
      (WidgetTester tester) async {
    await tester.pumpWidget(const SmartExamGraderApp());
    expect(find.text('N.Z.remark'), findsOneWidget);
    expect(find.text('دخول التطبيق'), findsOneWidget);
  });
}
