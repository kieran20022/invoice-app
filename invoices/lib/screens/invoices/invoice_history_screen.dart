import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../config/theme.dart';
import '../../widgets/group_row.dart';
import '../../models/invoice.dart';
import '../../providers/business_provider.dart';
import '../../providers/invoice_provider.dart';
import '../../widgets/phone_link.dart';
import '../../widgets/restock_snack.dart';
import '../../services/download_service.dart';
import '../../services/email_service.dart';
import '../../services/pdf_service.dart';
import '../../utils/invoice_filters.dart';
import '../../utils/price.dart';
import 'advanced_filter_sheet.dart';
import 'movable_invoice_card.dart';
import 'invoice_preview_screen.dart';
import 'invoice_stats_screen.dart';

/// How the list is ordered. The number runs with the sequence, so the default
/// puts the newest document on top — what the numbers themselves read off the
/// cards — and the amount is offered for looking a document up.
enum _Sort {
  numberDesc('Nummer (hoog-laag)'),
  numberAsc('Nummer (laag-hoog)'),
  priceDesc('Bedrag (hoog-laag)'),
  priceAsc('Bedrag (laag-hoog)');

  const _Sort(this.label);
  final String label;
}

/// The sequence number out of `F-0012`, so numbers sort by their sequence
/// rather than as text. Quotes run their own sequence and are listed on their
/// own; a document still without a number sorts last.
int _numberValue(Invoice invoice) {
  final digits = RegExp(r'(\d+)$').firstMatch(invoice.invoiceNumber)?.group(1);
  return int.tryParse(digits ?? '') ?? -1;
}

int _compare(Invoice a, Invoice b, _Sort sort) => switch (sort) {
  _Sort.numberDesc => _numberValue(b).compareTo(_numberValue(a)),
  _Sort.numberAsc => _numberValue(a).compareTo(_numberValue(b)),
  _Sort.priceDesc => b.total.compareTo(a.total),
  _Sort.priceAsc => a.total.compareTo(b.total),
};

/// Month names for the summary strip; the app does not load intl's Dutch
/// locale data, so they are spelled out here.
const _monthNames = [
  'Januari',
  'Februari',
  'Maart',
  'April',
  'Mei',
  'Juni',
  'Juli',
  'Augustus',
  'September',
  'Oktober',
  'November',
  'December',
];

const _dayNames = [
  'Maandag',
  'Dinsdag',
  'Woensdag',
  'Donderdag',
  'Vrijdag',
  'Zaterdag',
  'Zondag',
];

/// The heading for the day [date] falls on: "Vandaag", "Gisteren", else
/// "Zondag 30 november", with the year added outside the current one.
String _dayLabel(DateTime date, {DateTime? now}) {
  now ??= DateTime.now();
  final day = DateTime(date.year, date.month, date.day);
  final today = DateTime(now.year, now.month, now.day);
  final diff = today.difference(day).inHours ~/ 24;
  // Hours, not days: across the start of summer time a day is 23 hours long.
  if (diff == 0 && !day.isAfter(today)) return 'Vandaag';
  if (diff == 1) return 'Gisteren';
  final label =
      '${_dayNames[date.weekday - 1]} ${date.day} '
      '${_monthNames[date.month - 1].toLowerCase()}';
  return date.year == now.year ? label : '$label ${date.year}';
}

class InvoiceHistoryScreen extends StatefulWidget {
  const InvoiceHistoryScreen({super.key});

  @override
  State<InvoiceHistoryScreen> createState() => _InvoiceHistoryScreenState();
}

class _InvoiceHistoryScreenState extends State<InvoiceHistoryScreen> {
  /// The picked filter chips; empty is the plain "Facturen" list.
  Set<String> _filters = {};
  String _search = '';

  /// Holds the search text so a filter handed back by the stats screen can
  /// show its search in the field.
  final _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  /// Back to the plain list: no chips, no extended filter, no search.
  void _clearAll() {
    FocusScope.of(context).unfocus();
    setState(() {
      _filters = {};
      _advanced = AdvancedInvoiceFilter.none;
      _search = '';
      _searchController.clear();
    });
  }

  /// Opens the stats. Tapping a stat there comes back with the filter for
  /// the invoices behind it, which replaces whatever the list showed.
  Future<void> _openStats(List<Invoice> facturen) async {
    final filter = await Navigator.of(context).push<InvoiceListFilter>(
      MaterialPageRoute(
        builder: (_) => InvoiceStatsScreen(allInvoices: facturen),
      ),
    );
    if (filter == null || !mounted) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _selected.clear();
      _filters = {...filter.chips};
      _advanced = filter.advanced;
      _search = filter.search;
      _searchController.text = filter.search;
    });
  }

  /// The extended filter from the tune button, narrowing what the search and
  /// chips list.
  AdvancedInvoiceFilter _advanced = AdvancedInvoiceFilter.none;
  _Sort _sort = _Sort.numberDesc;

  /// Ids of the cards picked for a bulk action. Selecting starts with a
  /// long-press and ends when the last card is unticked or the bar is closed.
  final Set<String> _selected = {};
  bool _busy = false;

  bool get _isSelecting => _selected.isNotEmpty;

  void _toggleSelected(Invoice invoice) => setState(() {
    if (!_selected.remove(invoice.id)) _selected.add(invoice.id);
  });

  void _exitSelection() => setState(_selected.clear);

  /// The selected documents that still exist — one may have been deleted
  /// elsewhere while it was ticked.
  List<Invoice> _selectedInvoices() => context
      .read<InvoiceProvider>()
      .invoices
      .where((i) => _selected.contains(i.id))
      .toList();

  void _snack(String message, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        backgroundColor: error ? AppTheme.error : null,
      ),
    );
  }

  /// Opens the share sheet with the selected documents' PDFs. A single one
  /// goes out the way the preview's "Versturen" sends it — with the email
  /// template as its message, also put on the clipboard for WhatsApp. Several
  /// go together under a subject naming them, as the template speaks about
  /// one invoice.
  Future<void> _shareSelected() async {
    final invoices = _selectedInvoices();
    if (invoices.isEmpty) return;
    final business = context.read<BusinessProvider>();
    setState(() => _busy = true);
    try {
      final documents = [
        for (final invoice in invoices)
          (
            invoice: invoice,
            pdfBytes: await PdfService.generatePdf(
              invoice,
              logoBytes: business.logoBytes,
            ),
          ),
      ];
      if (documents.length == 1) {
        final invoice = documents.single.invoice;
        final subject = EmailService.buildDefaultSubject(invoice);
        final body = EmailService.renderTemplate(
          business.businessInfo?.emailTemplate ?? '',
          invoice,
        );
        await Clipboard.setData(ClipboardData(text: '$subject\n\n$body'));
        await EmailService.shareInvoice(
          invoice: invoice,
          pdfBytes: documents.single.pdfBytes,
          subject: subject,
          message: body,
        );
      } else {
        await EmailService.shareInvoices(documents);
      }
      if (mounted) _exitSelection();
    } catch (e) {
      if (mounted) _snack('Delen mislukt: $e', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Saves each selected document's PDF to Downloads, under the same name it
  /// would be shared with.
  Future<void> _downloadSelected() async {
    final invoices = _selectedInvoices();
    if (invoices.isEmpty) return;
    final logoBytes = context.read<BusinessProvider>().logoBytes;
    setState(() => _busy = true);
    var saved = 0;
    String? location;
    try {
      for (final invoice in invoices) {
        final bytes = await PdfService.generatePdf(
          invoice,
          logoBytes: logoBytes,
        );
        location = await DownloadService.save(
          bytes: bytes,
          filename: invoice.pdfFilename,
          mimeType: 'application/pdf',
        );
        saved++;
      }
      if (!mounted) return;
      _exitSelection();
      _snack(
        saved == 1
            ? 'Opgeslagen in $location'
            : "$saved PDF's opgeslagen in Downloads",
      );
    } catch (e) {
      if (!mounted) return;
      _snack(
        saved == 0
            ? 'Downloaden mislukt: $e'
            : '$saved van ${invoices.length} opgeslagen, daarna mislukt: $e',
        error: true,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Marks every selected invoice paid with [status]. Quotes carry no payment
  /// state and are passed over, and an invoice already paid this way is left
  /// alone so it keeps its original payment date.
  Future<void> _markSelectedPaid(String status) async {
    final invoices = _selectedInvoices()
        .where((i) => !i.isQuote && i.status != status)
        .toList();
    final provider = context.read<InvoiceProvider>();
    setState(() => _busy = true);
    try {
      await Future.wait(
        invoices.map((i) => provider.updateStatus(i.id, status)),
      );
      if (!mounted) return;
      _exitSelection();
      final how = status == Invoice.paidCash ? 'contant' : 'pin';
      _snack(
        invoices.length == 1
            ? '1 factuur gemarkeerd als $how betaald'
            : '${invoices.length} facturen gemarkeerd als $how betaald',
      );
    } catch (e) {
      if (mounted) _snack('Bijwerken mislukt: $e', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deleteSelected() async {
    final invoices = _selectedInvoices();
    if (invoices.isEmpty) return;
    final count = invoices.length;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          count == 1
              ? '${invoices.first.documentLabel} verwijderen'
              : '$count documenten verwijderen',
        ),
        content: Text(
          count == 1
              ? 'Wil je ${invoices.first.numberLabel} verwijderen? '
                    'Dit kan niet ongedaan worden gemaakt.'
              : 'Wil je deze $count documenten verwijderen? '
                    'Dit kan niet ongedaan worden gemaakt.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuleren'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: AppTheme.error),
            child: const Text('Verwijderen'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final provider = context.read<InvoiceProvider>();
    setState(() => _busy = true);
    try {
      final messenger = ScaffoldMessenger.of(context);
      final overlay = Overlay.of(context, rootOverlay: true);
      final restocks = await Future.wait(
        invoices.map((i) => provider.deleteInvoice(i.id)),
      );
      final restocked = mergeRestocked(restocks);
      if (!mounted) return;
      _exitSelection();
      showRestockSnack(
        overlay,
        messenger,
        restocked,
        onUndo: () => provider.undoRestock(restocked),
        prefix: count == 1
            ? '1 document verwijderd'
            : '$count documenten verwijderd',
      );
    } catch (e) {
      if (mounted) _snack('Verwijderen mislukt: $e', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openAdvanced(List<Invoice> base, List<Invoice> all) async {
    final result = await showAdvancedFilterSheet(
      context,
      current: _advanced,
      base: base,
      all: all,
    );
    if (result != null && mounted) setState(() => _advanced = result);
  }

  /// Marking an invoice paid, swiped right and up (contant) or right and
  /// down (pin). A quote carries no payment state, so it gets neither.
  MovableCardAction? _paidAction(Invoice invoice, String status) {
    if (invoice.isQuote) return null;
    final cash = status == Invoice.paidCash;
    return MovableCardAction(
      label: cash ? 'Contant' : 'Pin',
      icon: cash ? Icons.payments_rounded : Icons.credit_card_rounded,
      color: cash ? AppTheme.cash : AppTheme.card,
      selected: invoice.status == status,
      onPressed: () =>
          context.read<InvoiceProvider>().updateStatus(invoice.id, status),
    );
  }

  /// A quote swiped right becomes an invoice — the same flow as its badge's
  /// "Omzetten naar factuur", ranges settled and confirmation included.
  MovableCardAction? _convertAction(Invoice invoice) {
    if (!invoice.isQuote) return null;
    return MovableCardAction(
      label: 'Factuur',
      icon: Icons.receipt_long_rounded,
      color: AppTheme.primary,
      onPressed: () => convertQuoteToInvoice(context, invoice),
    );
  }

  /// Deleting throws the document away for good, so it asks first. Returns
  /// once the user has answered, and the card closes either way.
  Future<void> _confirmDelete(Invoice invoice) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${invoice.documentLabel} verwijderen'),
        content: Text(
          'Wil je ${invoice.numberLabel} verwijderen? '
          'Dit kan niet ongedaan worden gemaakt.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuleren'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: AppTheme.error),
            child: const Text('Verwijderen'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      final provider = context.read<InvoiceProvider>();
      final messenger = ScaffoldMessenger.of(context);
      final overlay = Overlay.of(context, rootOverlay: true);
      final restocked = await provider.deleteInvoice(invoice.id);
      showRestockSnack(
        overlay,
        messenger,
        restocked,
        onUndo: () => provider.undoRestock(restocked),
      );
    }
  }

  /// One swipeable invoice row, for inside an [InvoiceGroup].
  Widget _buildCard(Invoice invoice) => MovableInvoiceCard(
    key: ValueKey(invoice.id),
    grouped: true,
    swipeEnabled: !_isSelecting,
    swipeUp: _paidAction(invoice, Invoice.paidCash),
    swipeDown: _paidAction(invoice, Invoice.paidCard),
    swipeRight: _convertAction(invoice),
    onDelete: () => _confirmDelete(invoice),
    child: InvoiceCard(
      invoice: invoice,
      margin: EdgeInsets.zero,
      wrapInCard: false,
      selecting: _isSelecting,
      selected: _selected.contains(invoice.id),
      onLongPress: () => _toggleSelected(invoice),
      onTap: _isSelecting
          ? () => _toggleSelected(invoice)
          : () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => InvoicePreviewScreen(invoice: invoice),
              ),
            ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<InvoiceProvider>();
    // Quotes are not invoices: they carry no payment state, so the status
    // filters skip them and the revenue stats leave them out.
    final facturen = provider.invoices.where((i) => !i.isQuote).toList();

    // What the search and chips list; the extended filter narrows it, and
    // its sheet counts against it so "Toon 12 documenten" is what you get.
    final searched = provider.invoices.where((inv) {
      if (!InvoiceFilters.matches(inv, _filters)) return false;
      if (_search.isNotEmpty) {
        final q = _search.toLowerCase();
        return inv.invoiceNumber.toLowerCase().contains(q) ||
            inv.clientNaam.toLowerCase().contains(q) ||
            inv.clientKenteken.toLowerCase().contains(q);
      }
      return true;
    }).toList();
    final invoices = searched.where(_advanced.matches).toList()
      ..sort((a, b) => _compare(a, b, _sort));
    final anyFilter =
        _filters.isNotEmpty || !_advanced.isEmpty || _search.isNotEmpty;

    // Only what is on screen can be ticked, so "select all" means the list as
    // it is currently filtered.
    final allSelected =
        invoices.isNotEmpty && invoices.every((i) => _selected.contains(i.id));

    // Sorted by number the list runs through the days, so each day gets a
    // header. Sorted by amount the days are mixed and the headers would only
    // repeat, so it is a plain list then.
    final byDay = _sort == _Sort.numberDesc || _sort == _Sort.numberAsc;
    // A day's invoices sit together in one block under that day; sorted by
    // amount each invoice is a block of its own, without a day.
    // Each invoice is its own list item (built only as it scrolls in), told
    // where it sits in its day's block.
    final days = byDay
        ? [for (final invoice in invoices) _dayLabel(invoice.issueDate)]
        : null;

    return PopScope(
      canPop: !_isSelecting,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _exitSelection();
      },
      child: Scaffold(
        body: Column(
          children: [
            if (_isSelecting)
              _SelectionBar(
                count: _selected.length,
                busy: _busy,
                allSelected: allSelected,
                // Paying only applies to invoices; a selection of quotes alone
                // has nothing to mark.
                canMarkPaid: _selectedInvoices().any((i) => !i.isQuote),
                onClose: _exitSelection,
                onSelectAll: () => setState(() {
                  if (allSelected) {
                    _selected.clear();
                  } else {
                    _selected.addAll(invoices.map((i) => i.id));
                  }
                }),
                onShare: _shareSelected,
                onDownload: _downloadSelected,
                onMarkPaid: _markSelectedPaid,
                onDelete: _deleteSelected,
              )
            else
              Container(
                color: AppTheme.surf(context),
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            decoration: InputDecoration(
                              hintText: 'Zoeken',
                              prefixIcon: const Icon(Icons.search, size: 20),
                              isDense: true,
                              contentPadding: const EdgeInsets.symmetric(
                                vertical: 12,
                              ),
                              fillColor: AppTheme.fillOf(context),
                              filled: true,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(
                                  AppTheme.radius,
                                ),
                                borderSide: BorderSide.none,
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(
                                  AppTheme.radius,
                                ),
                                borderSide: BorderSide.none,
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(
                                  AppTheme.radius,
                                ),
                                borderSide: const BorderSide(
                                  color: AppTheme.primary,
                                  width: 2,
                                ),
                              ),
                            ),
                            controller: _searchController,
                            onChanged: (v) => setState(() => _search = v),
                          ),
                        ),
                        const SizedBox(width: 8),
                        _AdvancedFilterButton(
                          activeCount: _advanced.activeCount,
                          onPressed: () =>
                              _openAdvanced(searched, provider.invoices),
                        ),
                        const SizedBox(width: 6),
                        _SortButton(
                          sort: _sort,
                          onChanged: (s) => setState(() => _sort = s),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          // First in the row so it is in reach without
                          // scrolling, and only there when there is
                          // something to clear.
                          if (anyFilter)
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: ActionChip(
                                avatar: const Icon(
                                  Icons.filter_alt_off_outlined,
                                  size: 18,
                                  color: AppTheme.error,
                                ),
                                label: const Text('Wissen'),
                                tooltip: 'Alle filters en zoekopdracht wissen',
                                onPressed: _clearAll,
                                materialTapTargetSize:
                                    MaterialTapTargetSize.shrinkWrap,
                                labelStyle: const TextStyle(
                                  color: AppTheme.error,
                                  fontWeight: FontWeight.w600,
                                ),
                                side: BorderSide(
                                  color: AppTheme.error.withAlpha(90),
                                ),
                              ),
                            ),
                          _FilterChip(
                            label: 'Facturen',
                            selected: _filters.isEmpty,
                            onTap: () => setState(() => _filters = {}),
                            onLongPress: () => setState(() => _filters = {}),
                          ),
                          _FilterChip(
                            label: 'Concept',
                            selected: _filters.contains('concept'),
                            onTap: () => setState(() => _filters = {'concept'}),
                            onLongPress: () => setState(
                              () => _filters = InvoiceFilters.toggle(
                                _filters,
                                'concept',
                              ),
                            ),
                          ),
                          _FilterChip(
                            label: 'Betaald',
                            selected: _filters.contains('betaald'),
                            onTap: () => setState(() => _filters = {'betaald'}),
                            onLongPress: () => setState(
                              () => _filters = InvoiceFilters.toggle(
                                _filters,
                                'betaald',
                              ),
                            ),
                          ),
                          _FilterChip(
                            label: 'Kenteken',
                            selected: _filters.contains('kenteken'),
                            onTap: () =>
                                setState(() => _filters = {'kenteken'}),
                            onLongPress: () => setState(
                              () => _filters = InvoiceFilters.toggle(
                                _filters,
                                'kenteken',
                              ),
                            ),
                          ),
                          _FilterChip(
                            label: 'Product',
                            selected: _filters.contains('product'),
                            onTap: () => setState(() => _filters = {'product'}),
                            onLongPress: () => setState(
                              () => _filters = InvoiceFilters.toggle(
                                _filters,
                                'product',
                              ),
                            ),
                          ),
                          _FilterChip(
                            label: 'Offertes',
                            selected: _filters.contains('offerte'),
                            onTap: () => setState(() => _filters = {'offerte'}),
                            onLongPress: () => setState(
                              () => _filters = InvoiceFilters.toggle(
                                _filters,
                                'offerte',
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            if (!_isSelecting)
              Container(
                decoration: BoxDecoration(
                  color: AppTheme.surf(context),
                  border: Border(
                    top: BorderSide(color: AppTheme.borderOf(context)),
                  ),
                ),
                child: _StatsRow(
                  label: _monthNames[DateTime.now().month - 1],
                  invoices: facturen
                      .where(
                        (inv) =>
                            inv.issueDate.year == DateTime.now().year &&
                            inv.issueDate.month == DateTime.now().month,
                      )
                      .toList(),
                  onTap: () => _openStats(facturen),
                ),
              ),
            const Divider(height: 1),
            Expanded(
              child: !provider.isLoaded
                  ? const Center(child: CircularProgressIndicator())
                  : invoices.isEmpty
                  ? _EmptyState(
                      filtered: _filters.isNotEmpty || !_advanced.isEmpty,
                      search: _search,
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(12, 4, 12, 96),
                      itemCount: invoices.length,
                      itemBuilder: (ctx, i) {
                        final invoice = invoices[i];
                        final day = days?[i];
                        return InvoiceGroupRow(
                          key: ValueKey('row-${invoice.id}'),
                          first: days == null || i == 0 || days[i - 1] != day,
                          last:
                              days == null ||
                              i == days.length - 1 ||
                              days[i + 1] != day,
                          label: day,
                          child: _buildCard(invoice),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Stands in for the search field and filter chips while cards are selected:
/// the count, select-all, and the bulk actions.
class _SelectionBar extends StatelessWidget {
  final int count;
  final bool busy, allSelected, canMarkPaid;
  final VoidCallback onClose, onSelectAll, onShare, onDownload, onDelete;
  final ValueChanged<String> onMarkPaid;

  /// Five actions beside the count is a tight fit on a phone, so the action
  /// buttons run compact and the count gives way first.
  static final _compact = IconButton.styleFrom(
    visualDensity: VisualDensity.compact,
  );

  const _SelectionBar({
    required this.count,
    required this.busy,
    required this.allSelected,
    required this.canMarkPaid,
    required this.onClose,
    required this.onSelectAll,
    required this.onShare,
    required this.onDownload,
    required this.onMarkPaid,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppTheme.primary.withAlpha(20),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 6, 4, 6),
        child: Row(
          children: [
            IconButton(
              icon: const Icon(Icons.close),
              tooltip: 'Selectie annuleren',
              onPressed: busy ? null : onClose,
            ),
            Expanded(
              child: Text(
                '$count geselecteerd',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                ),
              ),
            ),
            if (busy)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16),
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              )
            else ...[
              IconButton(
                style: _compact,
                icon: Icon(allSelected ? Icons.deselect : Icons.select_all),
                tooltip: allSelected ? 'Niets selecteren' : 'Alles selecteren',
                onPressed: onSelectAll,
              ),
              IconButton(
                style: _compact,
                icon: const Icon(Icons.share_outlined),
                tooltip: 'Delen',
                onPressed: onShare,
              ),
              IconButton(
                style: _compact,
                icon: const Icon(Icons.download_outlined),
                tooltip: 'PDF downloaden',
                onPressed: onDownload,
              ),
              PopupMenuButton<String>(
                popUpAnimationStyle: AppTheme.menuAnimation,
                style: _compact,
                icon: const Icon(Icons.price_check),
                tooltip: 'Markeer als betaald',
                enabled: canMarkPaid,
                onSelected: onMarkPaid,
                itemBuilder: (_) => const [
                  PopupMenuItem(
                    value: Invoice.paidCash,
                    child: Row(
                      children: [
                        Icon(
                          Icons.payments_rounded,
                          size: 18,
                          color: AppTheme.cash,
                        ),
                        SizedBox(width: 8),
                        Text('Contant betaald'),
                      ],
                    ),
                  ),
                  PopupMenuItem(
                    value: Invoice.paidCard,
                    child: Row(
                      children: [
                        Icon(
                          Icons.credit_card_rounded,
                          size: 18,
                          color: AppTheme.card,
                        ),
                        SizedBox(width: 8),
                        Text('Pin betaald'),
                      ],
                    ),
                  ),
                ],
              ),
              IconButton(
                style: _compact,
                icon: const Icon(Icons.delete_outline),
                color: AppTheme.error,
                tooltip: 'Verwijderen',
                onPressed: onDelete,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// This month at a glance, in one thin strip. Tapping it opens the stats.
class _StatsRow extends StatelessWidget {
  final String label;
  final List<Invoice> invoices;
  final VoidCallback? onTap;
  const _StatsRow({required this.label, required this.invoices, this.onTap});

  @override
  Widget build(BuildContext context) {
    final total = invoices.fold(0.0, (s, i) => s + i.totaalInclBtw);
    final paid = invoices
        .where((i) => i.isPaid)
        .fold(0.0, (s, i) => s + i.totaalInclBtw);
    final currency = invoices.isNotEmpty ? invoices.first.currency : '€';
    String money(double v) => formatMoney(v, currency: currency, decimals: 0);

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
        child: Row(
          children: [
            Expanded(
              child: _Stat(label, money(total), AppTheme.onSurface(context)),
            ),
            Expanded(child: _Stat('Betaald', money(paid), AppTheme.cash)),
            Expanded(child: _Stat('Open', money(total - paid), AppTheme.error)),
            Expanded(
              child: _Stat(
                'Aantal',
                '${invoices.length}',
                AppTheme.onSurface(context),
              ),
            ),
            Icon(
              Icons.chevron_right,
              size: 20,
              color: AppTheme.onSurfaceVariant(context),
            ),
          ],
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  final String label, value;
  final Color color;
  const _Stat(this.label, this.value, this.color);

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: AppTheme.onSurfaceVariant(context),
          fontSize: 11,
          fontWeight: FontWeight.w500,
        ),
      ),
      const SizedBox(height: 1),
      FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text(
          value,
          style: TextStyle(
            color: color,
            fontWeight: FontWeight.w700,
            fontSize: 15,
          ),
        ),
      ),
    ],
  );
}

/// One document in the list, in two lines: what it is for (kenteken or
/// product type) with the amount, then its number and the client's phone
/// with the status button beside them.
@visibleForTesting
class InvoiceCard extends StatelessWidget {
  final Invoice invoice;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final EdgeInsetsGeometry margin;
  final bool wrapInCard;

  /// While the list is selecting, a tick box leads the row and the status
  /// button goes quiet — a tap anywhere on the card toggles it.
  final bool selecting;
  final bool selected;

  const InvoiceCard({
    super.key,
    required this.invoice,
    required this.onTap,
    this.onLongPress,
    this.margin = const EdgeInsets.only(bottom: 8),
    this.wrapInCard = true,
    this.selecting = false,
    this.selected = false,
  });

  /// Kenteken and product type exclude each other; an invoice carrying
  /// neither falls back to the client's name.
  String get _title {
    if (invoice.clientKenteken.isNotEmpty) return invoice.clientKenteken;
    if (invoice.clientProductType.isNotEmpty) return invoice.clientProductType;
    return invoice.clientNaam;
  }

  @override
  Widget build(BuildContext context) {
    final muted = AppTheme.onSurfaceVariant(context);
    final title = _title;
    final phone = invoice.clientTelefoonnummer.trim();

    final content = InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Container(
        color: selected ? AppTheme.tint(context, AppTheme.primary) : null,
        padding: const EdgeInsets.fromLTRB(14, 10, 6, 4),
        child: Row(
          children: [
            if (selecting) ...[
              Icon(
                selected ? Icons.check_circle : Icons.radio_button_unchecked,
                color: selected ? AppTheme.primary : muted,
                size: 24,
              ),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: LayoutBuilder(
                      builder: (context, box) => Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Expanded(
                            child: Text(
                              title.isNotEmpty
                                  ? title
                                  : 'Geen kenteken of type',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.2,
                                color: title.isNotEmpty
                                    ? AppTheme.onSurface(context)
                                    : muted,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          // A quote's range ("€1 210,00 - €4 840,00") can be
                          // wider than the row: the amount keeps at most 60%
                          // of it and shrinks to fit rather than overflow.
                          ConstrainedBox(
                            constraints: BoxConstraints(
                              maxWidth: box.maxWidth * 0.6,
                            ),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerRight,
                              child: Text(
                                formatAmountRange(
                                  invoice.totaalInclBtw,
                                  invoice.totaalInclBtwMax,
                                  invoice.currency,
                                ),
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 16,
                                  color: AppTheme.onSurface(context),
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      // The number, then the client's phone, which opens
                      // their WhatsApp chat on a tap of its own.
                      Expanded(
                        child: Row(
                          children: [
                            Text(
                              invoice.numberLabel,
                              maxLines: 1,
                              style: TextStyle(color: muted, fontSize: 13),
                            ),
                            if (phone.isNotEmpty) ...[
                              Text(
                                ' ·',
                                style: TextStyle(color: muted, fontSize: 13),
                              ),
                              Flexible(
                                child: PhoneLink(
                                  phone: phone,
                                  enabled: !selecting,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 4),
                      IgnorePointer(
                        ignoring: selecting,
                        child: Opacity(
                          opacity: selecting ? 0.5 : 1,
                          child: invoice.isQuote
                              ? _QuoteBadge(invoice: invoice)
                              : _TappableStatusBadge(invoice: invoice),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    if (!wrapInCard) return content;
    return Card(margin: margin, child: content);
  }
}

/// A tap picks this chip alone; a long-press combines it with the others
/// ([InvoiceFilters.toggle]).
class _FilterChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap, onLongPress;
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
    required this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      // The chip itself has no long-press, so the detector around it wins
      // that gesture while taps still reach the chip.
      child: GestureDetector(
        onLongPress: () {
          HapticFeedback.selectionClick();
          onLongPress();
        },
        child: ChoiceChip(
          label: Text(label),
          selected: selected,
          onSelected: (_) => onTap(),
          showCheckmark: false,
          // No invisible 48px tap band above and below: it only added
          // empty space around the row of pills.
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          color: WidgetStatePropertyAll(
            selected ? AppTheme.primary : AppTheme.surf(context),
          ),
          labelStyle: TextStyle(
            color: selected ? Colors.white : AppTheme.onSurface(context),
            fontWeight: FontWeight.w600,
          ),
          side: BorderSide(
            color: selected ? AppTheme.primary : AppTheme.borderOf(context),
          ),
        ),
      ),
    );
  }
}

/// The status as a pill, with a drop-down menu of what it can change to.
/// The menu opens under the pill; the tap target (34px) is taller than the
/// pill itself (26px) without making the row taller than its two lines.
class _StatusPill<T> extends StatelessWidget {
  final String label;
  final Color color;
  final IconData icon;
  final List<PopupMenuEntry<T>> Function(BuildContext) itemBuilder;
  final ValueChanged<T> onSelected;
  const _StatusPill({
    required this.label,
    required this.color,
    required this.itemBuilder,
    required this.onSelected,
    required this.icon,
  });

  /// Opens the menu under the pill, the way [PopupMenuButton] places it.
  /// Not a PopupMenuButton itself: that wraps every pill in a [Tooltip],
  /// one per row, which costs while the list scrolls.
  Future<void> _open(BuildContext context) async {
    final button = context.findRenderObject()! as RenderBox;
    final overlay =
        Navigator.of(context).overlay!.context.findRenderObject()! as RenderBox;
    final below = Offset(0, button.size.height);
    final position = RelativeRect.fromRect(
      Rect.fromPoints(
        button.localToGlobal(below, ancestor: overlay),
        button.localToGlobal(
          button.size.bottomRight(Offset.zero) + below,
          ancestor: overlay,
        ),
      ),
      Offset.zero & overlay.size,
    );
    final picked = await showMenu<T>(
      context: context,
      position: position,
      items: itemBuilder(context),
      popUpAnimationStyle: AppTheme.menuAnimation,
    );
    if (picked != null && context.mounted) onSelected(picked);
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: '$label, status wijzigen',
      excludeSemantics: true,
      child: InkWell(
        onTap: () => _open(context),
        borderRadius: BorderRadius.circular(17),
        child: SizedBox(
          height: 34,
          child: Center(
            child: Container(
              height: 26,
              margin: const EdgeInsets.symmetric(horizontal: 2),
              padding: const EdgeInsets.only(left: 8, right: 4),
              decoration: BoxDecoration(
                color: AppTheme.tint(context, color),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: color.withAlpha(70)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 14, color: color),
                  const SizedBox(width: 5),
                  Text(
                    label,
                    style: TextStyle(
                      color: color,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(width: 1),
                  Icon(Icons.arrow_drop_down_rounded, size: 18, color: color),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One choice in a pill's menu: its icon in its colour, the current one
/// ticked.
PopupMenuItem<T> _menuOption<T>(
  T value,
  String label,
  IconData icon,
  Color color, {
  bool current = false,
}) => PopupMenuItem<T>(
  value: value,
  child: Row(
    children: [
      Icon(icon, size: 20, color: color),
      const SizedBox(width: 12),
      Expanded(
        child: Text(
          label,
          style: TextStyle(fontWeight: current ? FontWeight.w700 : null),
        ),
      ),
      if (current) ...[
        const SizedBox(width: 12),
        const Icon(Icons.check_rounded, size: 20, color: AppTheme.primary),
      ],
    ],
  ),
);

class _TappableStatusBadge extends StatelessWidget {
  final Invoice invoice;
  const _TappableStatusBadge({required this.invoice});

  /// The states an invoice can be put in from its badge. How it was paid is
  /// part of the state, so there are two paid ones.
  static const _allStatuses = [
    ('concept', 'Concept', Icons.edit_note_rounded),
    (Invoice.paidCash, 'Contant betaald', Icons.payments_rounded),
    (Invoice.paidCard, 'Pin betaald', Icons.credit_card_rounded),
  ];

  static Color _colorFor(String s) => switch (s) {
    Invoice.paidCash || 'betaald' => AppTheme.cash,
    Invoice.paidCard => AppTheme.card,
    _ => AppTheme.textSecondary,
  };

  /// The same icon the state has in the menu; the older plain "betaald"
  /// counts as paid, so it gets the cash one, as it gets the cash colour.
  static IconData _iconFor(String s) => switch (s) {
    Invoice.paidCash || 'betaald' => Icons.payments_rounded,
    Invoice.paidCard => Icons.credit_card_rounded,
    _ => Icons.edit_note_rounded,
  };

  @override
  Widget build(BuildContext context) {
    return _StatusPill<String>(
      label: invoice.statusLabel,
      color: _colorFor(invoice.status),
      icon: _iconFor(invoice.status),
      itemBuilder: (_) => [
        for (final s in _allStatuses)
          _menuOption(
            s.$1,
            s.$2,
            s.$3,
            _colorFor(s.$1),
            current: s.$1 == invoice.status,
          ),
      ],
      onSelected: (picked) {
        if (picked == invoice.status) return;
        context.read<InvoiceProvider>().updateStatus(invoice.id, picked);
      },
    );
  }
}

/// A quote has no payment state to toggle, so its badge names the document and
/// offers the one transition it does have: becoming an invoice.
class _QuoteBadge extends StatelessWidget {
  final Invoice invoice;
  const _QuoteBadge({required this.invoice});

  @override
  Widget build(BuildContext context) {
    return _StatusPill<String>(
      label: invoice.shortDocumentLabel,
      color: AppTheme.primary,
      icon: Icons.request_quote_outlined,
      itemBuilder: (_) => [
        _menuOption(
          'factuur',
          'Omzetten naar factuur',
          Icons.receipt_long_rounded,
          AppTheme.primary,
        ),
      ],
      onSelected: (_) => convertQuoteToInvoice(context, invoice),
    );
  }
}

/// Turns [quote] into an invoice, first settling every estimated range: an
/// invoice bills an exact quantity, so "1-4 uur" has to become a number the
/// customer is actually charged for.
Future<void> convertQuoteToInvoice(BuildContext context, Invoice quote) async {
  final ranged = quote.items.where((i) => i.isRange).toList();

  Map<String, double>? quantities = const {};
  if (ranged.isNotEmpty) {
    quantities = await showModalBottomSheet<Map<String, double>>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _SettleRangesSheet(quote: quote, ranged: ranged),
    );
  } else {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Omzetten naar factuur'),
        content: Text(
          '${quote.documentLabel} ${quote.numberLabel} wordt een factuur en '
          'krijgt het eerstvolgende factuurnummer.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuleren'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Omzetten'),
          ),
        ],
      ),
    );
    if (confirmed != true) quantities = null;
  }

  if (quantities == null || !context.mounted) return;

  final prefix =
      context.read<BusinessProvider>().businessInfo?.invoicePrefix ?? 'F';
  try {
    final invoice = await context.read<InvoiceProvider>().convertToInvoice(
      quote,
      invoicePrefix: prefix,
      quantities: quantities,
    );
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Omgezet naar factuur ${invoice.invoiceNumber}'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  } catch (e) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Omzetten mislukt: $e'),
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppTheme.error,
      ),
    );
  }
}

/// Asks for the settled quantity of every estimated item. Each field starts at
/// the low end of its range and has to stay inside it — that span is what the
/// customer was quoted.
class _SettleRangesSheet extends StatefulWidget {
  final Invoice quote;
  final List<InvoiceItem> ranged;
  const _SettleRangesSheet({required this.quote, required this.ranged});

  @override
  State<_SettleRangesSheet> createState() => _SettleRangesSheetState();
}

class _SettleRangesSheetState extends State<_SettleRangesSheet> {
  final _formKey = GlobalKey<FormState>();
  late final Map<String, TextEditingController> _controllers = {
    for (final item in widget.ranged)
      item.id: TextEditingController(text: formatPriceInput(item.aantal)),
  };

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.pop(context, {
      for (final entry in _controllers.entries)
        // The form validated every field before this runs.
        entry.key: parseDecimalInput(entry.value.text)!,
    });
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Aantallen vastleggen',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                'Een factuur rekent een vast aantal. Kies per geschat product '
                'het aantal dat je in rekening brengt.',
                style: TextStyle(
                  fontSize: 13,
                  color: AppTheme.onSurfaceVariant(context),
                ),
              ),
              const SizedBox(height: 16),
              ...widget.ranged.map(
                (item) => Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: TextFormField(
                    controller: _controllers[item.id],
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: InputDecoration(
                      labelText: item.omschrijving,
                      helperText: 'Geschat: ${item.aantalLabel}',
                      suffixText:
                          '${formatMoney(item.prijsExBtw, currency: widget.quote.currency)}'
                          ' p/st',
                    ),
                    validator: (v) {
                      final value = parseDecimalInput(v ?? '');
                      if (value == null) return 'Ongeldig';
                      if (value < item.aantal || value > item.aantalMax) {
                        return 'Kies tussen ${item.aantalLabel}';
                      }
                      return null;
                    },
                  ),
                ),
              ),
              const SizedBox(height: 4),
              ElevatedButton(
                onPressed: _submit,
                child: const Text('Omzetten naar factuur'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Opens the extended filter; the badge counts the parts that are set.
class _AdvancedFilterButton extends StatelessWidget {
  final int activeCount;
  final VoidCallback onPressed;
  const _AdvancedFilterButton({
    required this.activeCount,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'Uitgebreid filteren',
    onPressed: onPressed,
    style: IconButton.styleFrom(
      backgroundColor: AppTheme.fillOf(context),
      fixedSize: const Size(46, 46),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTheme.radius),
      ),
    ),
    icon: Badge(
      isLabelVisible: activeCount > 0,
      label: Text('$activeCount'),
      backgroundColor: AppTheme.primary,
      child: Icon(Icons.tune, color: activeCount > 0 ? AppTheme.primary : null),
    ),
  );
}

/// Picks the list order. Sits beside the search field rather than among the
/// filter chips, which scroll sideways and would push it off the row.
class _SortButton extends StatelessWidget {
  final _Sort sort;
  final ValueChanged<_Sort> onChanged;
  const _SortButton({required this.sort, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<_Sort>(
      popUpAnimationStyle: AppTheme.menuAnimation,
      icon: const Icon(Icons.sort),
      style: IconButton.styleFrom(
        backgroundColor: AppTheme.fillOf(context),
        fixedSize: const Size(46, 46),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTheme.radius),
        ),
      ),
      tooltip: 'Sorteren',
      initialValue: sort,
      onSelected: onChanged,
      itemBuilder: (_) => [
        for (final option in _Sort.values)
          PopupMenuItem(
            value: option,
            child: Row(
              children: [
                Icon(
                  option == sort ? Icons.check : null,
                  size: 18,
                  color: AppTheme.primary,
                ),
                const SizedBox(width: 8),
                Text(option.label),
              ],
            ),
          ),
      ],
    );
  }
}

class _EmptyState extends StatelessWidget {
  final bool filtered;
  final String search;
  const _EmptyState({required this.filtered, required this.search});

  @override
  Widget build(BuildContext context) {
    final isFiltered = filtered || search.isNotEmpty;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.receipt_long_outlined,
              size: 64,
              color: AppTheme.borderOf(context),
            ),
            const SizedBox(height: 16),
            Text(
              isFiltered
                  ? 'Geen overeenkomende documenten'
                  : 'Nog geen facturen',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Text(
              isFiltered
                  ? 'Probeer een andere zoekopdracht of filter'
                  : 'Tik op "Nieuwe factuur" om te beginnen',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppTheme.textSecondary,
                fontSize: 14,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
