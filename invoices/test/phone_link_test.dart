import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:invoices/models/invoice.dart';
import 'package:invoices/screens/invoices/invoice_history_screen.dart';
import 'package:invoices/services/whatsapp_service.dart';

/// The phone number on an invoice row takes its own tap (WhatsApp) rather
/// than opening the invoice; while selecting it is plain text again.
void main() {
  final invoice = Invoice(
    id: 'a',
    invoiceNumber: 'F-0012',
    issueDate: DateTime(2026, 11, 20),
    clientNaam: 'Jan',
    clientKenteken: 'AB-12-CD',
    clientTelefoonnummer: '0612345678',
    businessName: 'Werkplaats',
    createdAt: DateTime(2026, 11, 20),
    items: [],
  );

  Future<void> pump(
    WidgetTester tester, {
    bool selecting = false,
    required VoidCallback onTap,
  }) => tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: InvoiceCard(invoice: invoice, selecting: selecting, onTap: onTap),
      ),
    ),
  );

  testWidgets('tapping the number does not open the invoice', (tester) async {
    var opened = false;
    await pump(tester, onTap: () => opened = true);
    expect(find.text('F-0012'), findsOneWidget);
    await tester.tap(find.text('06 12 34 56 78'));
    await tester.pumpAndSettle();
    expect(opened, isFalse);
    // No WhatsApp on the test host: the tap says so instead.
    expect(find.textContaining('Kon WhatsApp niet openen'), findsOneWidget);
  });

  testWidgets('while selecting the number toggles the card', (tester) async {
    var toggled = false;
    await pump(tester, selecting: true, onTap: () => toggled = true);
    await tester.tap(find.text('06 12 34 56 78'));
    expect(toggled, isTrue);
  });

  test('openChat refuses a number with nothing usable in it', () async {
    expect(await WhatsappService.openChat('abc'), isNotNull);
  });
}
