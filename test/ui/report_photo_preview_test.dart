import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kampus_yasam/contracts/contracts.dart';
import 'package:kampus_yasam/core/providers.dart';
import 'package:kampus_yasam/ui/sheets/report_detail_sheet.dart';
import 'package:kampus_yasam/ui/theme/winter_theme.dart';
import 'package:latlong2/latlong.dart';

import '../support/sample_campus.dart';

// 1x1 geçerli PNG görseli.
final _tinyPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
);

Report _report({String? photoUrl}) {
  final now = DateTime.now().toUtc();
  return Report(
    id: 'r-foto',
    type: ReportType.ice,
    position: const LatLng(39.901, 41.245),
    severity: 4,
    nearestEdgeId: 'e_07',
    photoUrl: photoUrl,
    createdBy: 'u1',
    createdAt: now,
    expiresAt: now.add(const Duration(hours: 12)),
    confirmCount: 2,
  );
}

Future<void> _pumpSheet(WidgetTester tester, Report report) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...sampleOverrides,
        reportsProvider.overrideWith((ref) => Stream.value([report])),
      ],
      child: MaterialApp(
        theme: winterTheme(),
        home: Scaffold(body: ReportDetailSheet(report: report)),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('fotoğrafı olan ihbarda önizleme ve tam ekran büyütme açılır', (
    tester,
  ) async {
    final dir = Directory.systemTemp.createTempSync('kampus_photo_ui_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/buz.png')..writeAsBytesSync(_tinyPng);

    await _pumpSheet(tester, _report(photoUrl: file.path));

    expect(find.byType(Image), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('ihbar fotoğrafı')), findsOneWidget);

    await tester.tap(find.byType(Image));
    await tester.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsOneWidget);

    await tester.tap(find.byTooltip('Kapat').last);
    await tester.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsNothing);
  });

  testWidgets(
    'erişilemeyen fotoğraf dosyasında çökmeden yedek mesaj gösterir',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);

      await _pumpSheet(tester, _report(photoUrl: '/olmayan/yol/foto.jpg'));
      expect(find.text('Fotoğraf şu an yüklenemedi.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('fotoğrafsız ihbarda önizleme kutusu gösterilmez', (
    tester,
  ) async {
    await _pumpSheet(tester, _report(photoUrl: null));
    expect(find.byType(Image), findsNothing);
    expect(find.text('Fotoğraf şu an yüklenemedi.'), findsNothing);
  });
}
