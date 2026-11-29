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

/// The Facturen tab's extended filter, opened from the tune button beside the
/// search field. It narrows whatever the search and the chips already list —
/// every part that is set must hold, and an unset part lets everything
/// through, so an empty filter changes nothing.
class AdvancedInvoiceFilter {
  /// Payment states to pick from. [legacyPaid] is the older `'betaald'`,
  /// from before the method was recorded: it matches neither Contant nor Pin.
  static const open = 'open';
  static const legacyPaid = 'betaald';

  /// Months of the issue date, each as the first of its month.
  final Set<DateTime> months;

  /// Bounds on the total incl. BTW, both inclusive.
  final double? minAmount, maxAmount;

  /// [Invoice.paidCash], [Invoice.paidCard], [open] and/or [legacyPaid].
  /// Quotes carry no payment state, so this part passes them over.
  final Set<String> payment;

  /// Client names, compared without case or surrounding spaces.
  final Set<String> clients;

  /// Text that must appear in one of the lines (its name, description or
  /// one of its parts) — "olie" finds every invoice that billed oil.
  final String itemQuery;

  /// BTW percentages.
  final Set<double> taxRates;

  const AdvancedInvoiceFilter({
    this.months = const {},
    this.minAmount,
    this.maxAmount,
    this.payment = const {},
    this.clients = const {},
    this.itemQuery = '',
    this.taxRates = const {},
  });

  static const none = AdvancedInvoiceFilter();

  bool get hasMonths => months.isNotEmpty;
  bool get hasAmount => minAmount != null || maxAmount != null;
  bool get hasPayment => payment.isNotEmpty;
  bool get hasClients => clients.isNotEmpty;
  bool get hasItemQuery => itemQuery.trim().isNotEmpty;
  bool get hasTaxRates => taxRates.isNotEmpty;

  /// How many parts are set — the number on the tune button's badge.
  int get activeCount => [
    hasMonths,
    hasAmount,
    hasPayment,
    hasClients,
    hasItemQuery,
    hasTaxRates,
  ].where((set) => set).length;

  bool get isEmpty => activeCount == 0;

  AdvancedInvoiceFilter copyWith({
    Set<DateTime>? months,
    double? minAmount,
    double? maxAmount,
    bool clearAmount = false,
    Set<String>? payment,
    Set<String>? clients,
    String? itemQuery,
    Set<double>? taxRates,
  }) => AdvancedInvoiceFilter(
    months: months ?? this.months,
    minAmount: clearAmount ? null : (minAmount ?? this.minAmount),
    maxAmount: clearAmount ? null : (maxAmount ?? this.maxAmount),
    payment: payment ?? this.payment,
    clients: clients ?? this.clients,
    itemQuery: itemQuery ?? this.itemQuery,
    taxRates: taxRates ?? this.taxRates,
  );

  static String _key(String s) => s.trim().toLowerCase();

  bool matches(Invoice inv) {
    if (hasMonths &&
        !months.contains(DateTime(inv.issueDate.year, inv.issueDate.month))) {
      return false;
    }
    if (hasAmount) {
      // A quote estimated as a range matches when any of its span lies
      // within the bounds, so "under €100" still finds a €80-€140 quote.
      final low = inv.totaalInclBtw;
      final high = inv.isQuote && inv.totaalInclBtwMax > low
          ? inv.totaalInclBtwMax
          : low;
      if (minAmount != null && high < minAmount! - 0.005) return false;
      if (maxAmount != null && low > maxAmount! + 0.005) return false;
    }
    if (hasPayment && !inv.isQuote) {
      final state = switch (inv.status) {
        Invoice.paidCash || Invoice.paidCard || legacyPaid => inv.status,
        _ => open,
      };
      if (!payment.contains(state)) return false;
    }
    if (hasClients && !clients.map(_key).contains(_key(inv.clientNaam))) {
      return false;
    }
    if (hasItemQuery) {
      final q = _key(itemQuery);
      final hit = inv.items.any(
        (item) =>
            item.omschrijving.toLowerCase().contains(q) ||
            item.beschrijving.toLowerCase().contains(q) ||
            item.parts.any((p) => p.naam.toLowerCase().contains(q)),
      );
      if (!hit) return false;
    }
    if (hasTaxRates && !taxRates.contains(inv.taxRate)) return false;
    return true;
  }
}

/// Everything that decides what the Facturen tab lists — the chips, the
/// extended filter and the search text. The stats screen hands one back when
/// a stat is tapped, so the tab opens on exactly the invoices behind it.
class InvoiceListFilter {
  final Set<String> chips;
  final AdvancedInvoiceFilter advanced;
  final String search;

  const InvoiceListFilter({
    this.chips = const {},
    this.advanced = AdvancedInvoiceFilter.none,
    this.search = '',
  });
}
