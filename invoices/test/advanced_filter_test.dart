import 'package:flutter_test/flutter_test.dart';
import 'package:invoices/models/invoice.dart';
import 'package:invoices/utils/invoice_filters.dart';

Invoice _inv({
  DateTime? date,
  double price = 100,
  String status = 'concept',
  String client = 'Jan',
  String item = 'Arbeid',
  double taxRate = 21,
  bool isQuote = false,
  double? aantalTot,
}) => Invoice(
  id: '1',
  invoiceNumber: 'F-0001',
  issueDate: date ?? DateTime(2026, 3, 15),
  clientNaam: client,
  businessName: 'Garage',
  items: [
    InvoiceItem(
      id: 'i',
      omschrijving: item,
      aantal: 1,
      aantalTot: aantalTot,
      prijsExBtw: price,
    ),
  ],
  status: status,
  taxRate: taxRate,
  isQuote: isQuote,
  createdAt: DateTime(2026, 3, 15),
);

void main() {
  test('an empty filter lets everything through', () {
    expect(AdvancedInvoiceFilter.none.isEmpty, isTrue);
    expect(AdvancedInvoiceFilter.none.matches(_inv()), isTrue);
  });

  test('months match on the issue date', () {
    final f = AdvancedInvoiceFilter(months: {DateTime(2026, 3)});
    expect(f.matches(_inv(date: DateTime(2026, 3, 31))), isTrue);
    expect(f.matches(_inv(date: DateTime(2026, 4, 1))), isFalse);
    expect(f.matches(_inv(date: DateTime(2025, 3, 10))), isFalse);
  });

  test('amount bounds are inclusive and read the total incl. BTW', () {
    // 100 ex. → 121 incl.
    expect(const AdvancedInvoiceFilter(minAmount: 121).matches(_inv()), isTrue);
    expect(const AdvancedInvoiceFilter(maxAmount: 121).matches(_inv()), isTrue);
    expect(
      const AdvancedInvoiceFilter(maxAmount: 120).matches(_inv()),
      isFalse,
    );
    expect(
      const AdvancedInvoiceFilter(minAmount: 122).matches(_inv()),
      isFalse,
    );
  });

  test('a ranged quote matches when its span reaches the bounds', () {
    // 1-3 × 100 ex. → €121 - €363
    final quote = _inv(isQuote: true, aantalTot: 3);
    expect(const AdvancedInvoiceFilter(minAmount: 300).matches(quote), isTrue);
    expect(const AdvancedInvoiceFilter(minAmount: 400).matches(quote), isFalse);
  });

  test('payment picks methods; open is anything unpaid', () {
    const f = AdvancedInvoiceFilter(payment: {Invoice.paidCash, 'open'});
    expect(f.matches(_inv(status: Invoice.paidCash)), isTrue);
    expect(f.matches(_inv(status: 'concept')), isTrue);
    expect(f.matches(_inv(status: Invoice.paidCard)), isFalse);
    expect(f.matches(_inv(status: 'betaald')), isFalse);
    expect(
      const AdvancedInvoiceFilter(
        payment: {'betaald'},
      ).matches(_inv(status: 'betaald')),
      isTrue,
    );
  });

  test('payment passes quotes over', () {
    const f = AdvancedInvoiceFilter(payment: {Invoice.paidCard});
    expect(f.matches(_inv(isQuote: true)), isTrue);
  });

  test('clients compare without case or spaces', () {
    const f = AdvancedInvoiceFilter(clients: {'jan '});
    expect(f.matches(_inv(client: 'Jan')), isTrue);
    expect(f.matches(_inv(client: 'Piet')), isFalse);
  });

  test('item text searches the lines', () {
    const f = AdvancedInvoiceFilter(itemQuery: 'OLIE');
    expect(f.matches(_inv(item: 'Motorolie 1L')), isTrue);
    expect(f.matches(_inv(item: 'Arbeid')), isFalse);
  });

  test('BTW rates', () {
    final f = AdvancedInvoiceFilter(taxRates: {9.0});
    expect(f.matches(_inv(taxRate: 9)), isTrue);
    expect(f.matches(_inv(taxRate: 21)), isFalse);
  });

  test('every part set must hold, and the count says how many are set', () {
    final f = AdvancedInvoiceFilter(
      months: {DateTime(2026, 3)},
      maxAmount: 200,
      clients: const {'Jan'},
    );
    expect(f.activeCount, 3);
    expect(f.matches(_inv()), isTrue);
    expect(f.matches(_inv(price: 500)), isFalse);
    expect(f.copyWith(clearAmount: true).matches(_inv(price: 500)), isTrue);
  });
}
