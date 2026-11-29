import '../models/invoice.dart';

/// The Facturen tab's filter chips. A tap picks one chip; a long-press adds a
/// chip to the ones already picked ("Kenteken" + "Concept"). No chips picked
/// means the plain "Facturen" list.
class InvoiceFilters {
  static const concept = 'concept';
  static const betaald = 'betaald';
  static const offerte = 'offerte';
  static const kenteken = 'kenteken';
  static const product = 'product';

  /// Chips that cannot hold at once: a document is a draft, paid or a quote,
  /// and is billed for a vehicle or for a product. Within one group only one
  /// chip is picked — adding another replaces it.
  static const groups = [
    {concept, betaald, offerte},
    {kenteken, product},
  ];

  /// The selection after a long-press on [value]: an already-picked chip is
  /// taken off; otherwise it is added and any chip it cannot combine with is
  /// dropped, so Kenteken + Concept → Betaald gives Kenteken + Betaald.
  static Set<String> toggle(Set<String> current, String value) {
    if (current.contains(value)) return {...current}..remove(value);
    final group = groups.firstWhere(
      (g) => g.contains(value),
      orElse: () => const {},
    );
    return {...current.where((f) => !group.contains(f)), value};
  }

  /// Whether [inv] belongs in the list for [filters]. Quotes only appear when
  /// "Offertes" is picked; every other chip lists invoices.
  static bool matches(Invoice inv, Set<String> filters) {
    if (inv.isQuote != filters.contains(offerte)) return false;
    if (filters.contains(concept) && inv.status != concept) return false;
    if (filters.contains(betaald) && !inv.isPaid) return false;
    if (filters.contains(kenteken) && inv.clientKenteken.trim().isEmpty) {
      return false;
    }
    if (filters.contains(product) && inv.clientProductType.trim().isEmpty) {
      return false;
    }
    return true;
  }
}
