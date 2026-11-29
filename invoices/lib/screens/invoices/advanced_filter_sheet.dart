import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../config/theme.dart';
import '../../models/invoice.dart';
import '../../utils/invoice_filters.dart';
import '../../utils/price.dart';

String _rateLabel(double rate) =>
    '${rate == rate.roundToDouble() ? rate.toStringAsFixed(0) : rate}%';

const _paymentLabels = {
  Invoice.paidCash: 'Contant',
  Invoice.paidCard: 'Pin',
  AdvancedInvoiceFilter.open: 'Open',
  AdvancedInvoiceFilter.legacyPaid: 'Betaald (oud)',
};

/// Opens the extended filter. [base] is what the search and chips list right
/// now — the button counts how many of those the draft filter keeps — and
/// [all] supplies the clients and BTW rates to pick from. Returns the filter
/// to apply, or null when the sheet was dismissed.
Future<AdvancedInvoiceFilter?> showAdvancedFilterSheet(
  BuildContext context, {
  required AdvancedInvoiceFilter current,
  required List<Invoice> base,
  required List<Invoice> all,
}) => showModalBottomSheet<AdvancedInvoiceFilter>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  backgroundColor: AppTheme.surf(context),
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
  ),
  builder: (_) => _AdvancedFilterSheet(current: current, base: base, all: all),
);

class _AdvancedFilterSheet extends StatefulWidget {
  final AdvancedInvoiceFilter current;
  final List<Invoice> base, all;
  const _AdvancedFilterSheet({
    required this.current,
    required this.base,
    required this.all,
  });

  @override
  State<_AdvancedFilterSheet> createState() => _AdvancedFilterSheetState();
}

class _AdvancedFilterSheetState extends State<_AdvancedFilterSheet> {
  late final Set<DateTime> _months = {...widget.current.months};
  late final Set<String> _payment = {...widget.current.payment};
  late final Set<String> _clients = {...widget.current.clients};
  late final Set<double> _rates = {...widget.current.taxRates};
  late final _min = TextEditingController(
    text: _amountText(widget.current.minAmount),
  );
  late final _max = TextEditingController(
    text: _amountText(widget.current.maxAmount),
  );
  late final _item = TextEditingController(text: widget.current.itemQuery);
  late final _client = TextEditingController();
  late int _year = _months.isEmpty
      ? DateTime.now().year
      : (_months.toList()..sort()).last.year;
  bool _showAllClients = false;

  static String _amountText(double? v) => v == null ? '' : formatPriceInput(v);

  @override
  void dispose() {
    _min.dispose();
    _max.dispose();
    _item.dispose();
    _client.dispose();
    super.dispose();
  }

  AdvancedInvoiceFilter get _draft => AdvancedInvoiceFilter(
    months: _months,
    minAmount: parseDecimalInput(_min.text),
    maxAmount: parseDecimalInput(_max.text),
    payment: _payment,
    clients: _clients,
    itemQuery: _item.text.trim(),
    taxRates: _rates,
  );

  // What there is to pick from depends only on the invoices, so it is worked
  // out once rather than on every rebuild (each keystroke).

  /// Client names, most invoiced first, so the regulars are one tap away.
  late final List<String> _clientOptions = _rankClients();
  late final List<double> _allRates = {
    ...widget.all.map((i) => i.taxRate),
  }.toList();
  late final bool _hasLegacy = widget.all.any(
    (i) => i.status == AdvancedInvoiceFilter.legacyPaid,
  );

  List<String> _rankClients() {
    final counts = <String, int>{};
    for (final inv in widget.all) {
      final name = inv.clientNaam.trim();
      if (name.isNotEmpty) counts[name] = (counts[name] ?? 0) + 1;
    }
    return counts.keys.toList()
      ..sort((a, b) => counts[b]!.compareTo(counts[a]!));
  }

  void _clear() => setState(() {
    _months.clear();
    _payment.clear();
    _clients.clear();
    _rates.clear();
    _min.clear();
    _max.clear();
    _item.clear();
    _client.clear();
  });

  @override
  Widget build(BuildContext context) {
    final draft = _draft;
    final count = widget.base.where(draft.matches).length;
    final rates = {..._allRates, ..._rates}.toList()..sort();
    final showLegacy =
        _hasLegacy || _payment.contains(AdvancedInvoiceFilter.legacyPaid);
    final amountInvalid =
        draft.minAmount != null &&
        draft.maxAmount != null &&
        draft.minAmount! > draft.maxAmount!;

    final query = _client.text.trim().toLowerCase();
    final clientOptions = _clientOptions
        .where((c) => query.isEmpty || c.toLowerCase().contains(query))
        .toList();
    // Picked clients stay visible even when the search hides them.
    final shownClients = {
      ..._clients,
      ...(_showAllClients || query.isNotEmpty
          ? clientOptions
          : clientOptions.take(8)),
    }.toList();

    // The keyboard inset is read by _KeyboardInset alone: while the keyboard
    // slides in, only that padding rebuilds and the sheet is merely laid out
    // again, instead of everything below being rebuilt every frame.
    return _KeyboardInset(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.85,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 8, 4),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Uitgebreid filteren',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: draft.isEmpty ? null : _clear,
                    child: const Text('Wissen'),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: ListView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                children: [
                  // ── Months ─────────────────────────────────────────────
                  _Section(
                    title: 'Maanden',
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.chevron_left),
                          visualDensity: VisualDensity.compact,
                          onPressed: () => setState(() => _year--),
                        ),
                        Text(
                          '$_year',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        IconButton(
                          icon: const Icon(Icons.chevron_right),
                          visualDensity: VisualDensity.compact,
                          onPressed: () => setState(() => _year++),
                        ),
                      ],
                    ),
                  ),
                  GridView.count(
                    crossAxisCount: 4,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                    childAspectRatio: 2.2,
                    children: [
                      for (var m = 1; m <= 12; m++)
                        _MonthCell(
                          month: DateTime(_year, m),
                          selected: _months.contains(DateTime(_year, m)),
                          onTap: () => setState(() {
                            final month = DateTime(_year, m);
                            if (!_months.remove(month)) _months.add(month);
                          }),
                        ),
                    ],
                  ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      onPressed: () => setState(() {
                        final year = [
                          for (var m = 1; m <= 12; m++) DateTime(_year, m),
                        ];
                        if (year.every(_months.contains)) {
                          _months.removeAll(year);
                        } else {
                          _months.addAll(year);
                        }
                      }),
                      child: Text('Hele $_year'),
                    ),
                  ),

                  // ── Amount ─────────────────────────────────────────────
                  const _Section(title: 'Bedrag (incl. BTW)'),
                  Row(
                    children: [
                      Expanded(
                        child: _AmountField(
                          controller: _min,
                          label: 'Vanaf',
                          onChanged: () => setState(() {}),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _AmountField(
                          controller: _max,
                          label: 'Tot en met',
                          error: amountInvalid ? 'Lager dan "Vanaf"' : null,
                          onChanged: () => setState(() {}),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // ── Payment ────────────────────────────────────────────
                  const _Section(title: 'Betaalwijze'),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final entry in _paymentLabels.entries)
                        if (entry.key != AdvancedInvoiceFilter.legacyPaid ||
                            showLegacy)
                          _ToggleChip(
                            label: entry.value,
                            selected: _payment.contains(entry.key),
                            onTap: () => setState(() {
                              if (!_payment.remove(entry.key)) {
                                _payment.add(entry.key);
                              }
                            }),
                          ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Offertes hebben geen betaalwijze en blijven staan.',
                    style: TextStyle(
                      fontSize: 11,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 20),

                  // ── Clients ────────────────────────────────────────────
                  const _Section(title: 'Klant'),
                  TextField(
                    controller: _client,
                    decoration: const InputDecoration(
                      hintText: 'Zoek een klant...',
                      prefixIcon: Icon(Icons.person_search_outlined, size: 20),
                      isDense: true,
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final name in shownClients)
                        _ToggleChip(
                          label: name,
                          selected: _clients.contains(name),
                          onTap: () => setState(() {
                            if (!_clients.remove(name)) _clients.add(name);
                          }),
                        ),
                    ],
                  ),
                  if (query.isEmpty && clientOptions.length > 8)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(
                        onPressed: () =>
                            setState(() => _showAllClients = !_showAllClients),
                        child: Text(
                          _showAllClients
                              ? 'Minder tonen'
                              : 'Alle ${clientOptions.length} klanten',
                        ),
                      ),
                    ),
                  const SizedBox(height: 20),

                  // ── Item text ──────────────────────────────────────────
                  const _Section(title: 'Bevat product of dienst'),
                  TextField(
                    controller: _item,
                    decoration: const InputDecoration(
                      hintText: 'Bijv. olie, banden, arbeid...',
                      prefixIcon: Icon(Icons.build_outlined, size: 20),
                      isDense: true,
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: 20),

                  // ── BTW ────────────────────────────────────────────────
                  if (rates.length > 1 || _rates.isNotEmpty) ...[
                    const _Section(title: 'BTW-tarief'),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final rate in rates)
                          _ToggleChip(
                            label: _rateLabel(rate),
                            selected: _rates.contains(rate),
                            onTap: () => setState(() {
                              if (!_rates.remove(rate)) _rates.add(rate);
                            }),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const Divider(height: 1),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: amountInvalid
                        ? null
                        : () => Navigator.pop(context, draft),
                    child: Text(
                      count == 1 ? 'Toon 1 document' : 'Toon $count documenten',
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Lifts its child above the keyboard. Kept apart so the keyboard's
/// animation rebuilds this padding and nothing else.
class _KeyboardInset extends StatelessWidget {
  final Widget child;
  const _KeyboardInset({required this.child});

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: child,
  );
}

class _Section extends StatelessWidget {
  final String title;
  final Widget? trailing;
  const _Section({required this.title, this.trailing});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: AppTheme.onSurfaceVariant(context),
              letterSpacing: 0.4,
            ),
          ),
        ),
        ?trailing,
      ],
    ),
  );
}

class _MonthCell extends StatelessWidget {
  final DateTime month;
  final bool selected;
  final VoidCallback onTap;
  const _MonthCell({
    required this.month,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(8),
    child: Container(
      decoration: BoxDecoration(
        color: selected ? AppTheme.primary : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: selected ? AppTheme.primary : AppTheme.borderOf(context),
        ),
      ),
      alignment: Alignment.center,
      child: Text(
        DateFormat('MMM').format(month),
        style: TextStyle(
          color: selected ? Colors.white : AppTheme.onSurface(context),
          fontWeight: selected ? FontWeight.w700 : FontWeight.normal,
          fontSize: 13,
        ),
      ),
    ),
  );
}

class _AmountField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final String? error;
  final VoidCallback onChanged;
  const _AmountField({
    required this.controller,
    required this.label,
    required this.onChanged,
    this.error,
  });

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    decoration: InputDecoration(
      labelText: label,
      prefixText: '€ ',
      isDense: true,
      errorText: error,
    ),
    onChanged: (_) => onChanged(),
  );
}

class _ToggleChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _ToggleChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => FilterChip(
    label: Text(label),
    selected: selected,
    onSelected: (_) => onTap(),
    showCheckmark: false,
    selectedColor: AppTheme.primary.withAlpha(26),
    labelStyle: TextStyle(
      color: selected ? AppTheme.primary : AppTheme.onSurfaceVariant(context),
      fontWeight: selected ? FontWeight.w600 : FontWeight.normal,
    ),
    side: BorderSide(
      color: selected ? AppTheme.primary : AppTheme.borderOf(context),
    ),
  );
}
