import 'package:flutter_test/flutter_test.dart';
import 'package:invoices/utils/invoice_filters.dart';

void main() {
  group('InvoiceFilters.toggle', () {
    test('combines chips from different groups', () {
      expect(InvoiceFilters.toggle({'kenteken'}, 'concept'), {
        'kenteken',
        'concept',
      });
    });

    test('an impossible combination switches to the new chip', () {
      expect(InvoiceFilters.toggle({'kenteken', 'concept'}, 'betaald'), {
        'kenteken',
        'betaald',
      });
      expect(InvoiceFilters.toggle({'kenteken', 'concept'}, 'product'), {
        'product',
        'concept',
      });
      expect(InvoiceFilters.toggle({'betaald'}, 'offerte'), {'offerte'});
    });

    test('long-pressing a picked chip takes it off', () {
      expect(InvoiceFilters.toggle({'kenteken', 'concept'}, 'concept'), {
        'kenteken',
      });
      expect(InvoiceFilters.toggle({'kenteken'}, 'kenteken'), <String>{});
    });
  });
}
