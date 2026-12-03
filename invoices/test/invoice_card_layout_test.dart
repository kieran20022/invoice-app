import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:invoices/models/invoice.dart';
import 'package:invoices/screens/invoices/invoice_history_screen.dart';
import 'package:invoices/utils/price.dart';

/// A quote estimated as a wide range used to push its badge past the edge of
/// the card's header row: still painted, but no longer hit-tested, so tapping
/// it opened the preview instead of "Omzetten naar factuur". The number and
/// badge must also never be cut short to make room.
void main() {
  Invoice document({
    required String number,
    bool quote = false,
    double price = 1000,
  }) => Invoice(
    id: number,
    invoiceNumber: number,
    issueDate: DateTime(2026, 11, 20),
    clientNaam: 'Jan de Vries',
    clientKenteken: 'AB-12-CD',
    businessName: 'Werkplaats',
    createdAt: DateTime(2026, 11, 20),
    isQuote: quote,
    items: [
      InvoiceItem(
        id: 'a',
        omschrijving: 'Arbeid',
        aantal: 10,
        aantalTot: quote ? 40 : null,
        prijsExBtw: price,
      ),
    ],
  );

  Future<void> pumpCard(
    WidgetTester tester,
    Invoice invoice, {
    double width = 360,
    VoidCallback? onTap,
  }) async {
    tester.view.physicalSize = Size(width, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Padding(
            // The list's own padding around each card.
            padding: const EdgeInsets.all(16),
            child: InvoiceCard(invoice: invoice, onTap: onTap ?? () {}),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
  }

  /// Laid out at least as wide as the text needs: nothing clipped or elided.
  void expectWhole(WidgetTester tester, String text) {
    final paragraph = tester.renderObject<RenderParagraph>(find.text(text));
    expect(
      paragraph.size.width,
      greaterThanOrEqualTo(paragraph.getMaxIntrinsicWidth(double.infinity)),
      reason: '"$text" is cut off',
    );
  }

  testWidgets('quote badge stays tappable beside a wide range total', (
    tester,
  ) async {
    var opened = false;
    await pumpCard(
      tester,
      document(number: 'OFF-0012', quote: true),
      onTap: () => opened = true,
    );

    await tester.tap(find.text('Offerte'));
    await tester.pumpAndSettle();

    expect(opened, isFalse);
    expect(find.text('Omzetten naar factuur'), findsOneWidget);
  });

  for (final width in [320.0, 360.0, 412.0]) {
    testWidgets('number and badge are never cut off at ${width.toInt()} px', (
      tester,
    ) async {
      for (final (number, quote) in [
        ('OFF-0012', true),
        ('OFF-10012', true),
        ('F-0123', false),
        ('INV-12345', false),
      ]) {
        final invoice = document(number: number, quote: quote, price: 99999);
        await pumpCard(tester, invoice, width: width);
        expectWhole(tester, number);
        expectWhole(tester, quote ? 'Offerte' : invoice.statusLabel);
        // The amount is still shown, shrunk to fit if it has to be.
        expect(
          find.text(
            formatAmountRange(
              invoice.totaalInclBtw,
              invoice.totaalInclBtwMax,
              invoice.currency,
            ),
          ),
          findsOneWidget,
        );
      }
    });
  }
}
