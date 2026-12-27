import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kampus_yasam/app.dart';

void main() {
  testWidgets('uygulama açılır ve mekânları gösterir', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: KampusYasamApp()));
    await tester.pump();
    expect(find.text('Örnek Kütüphane'), findsOneWidget);
  });
}
