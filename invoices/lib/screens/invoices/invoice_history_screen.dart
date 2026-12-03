import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:provider/provider.dart';
import '../../config/theme.dart';
import '../../models/invoice.dart';
import '../../providers/business_provider.dart';
import '../../providers/invoice_provider.dart';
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
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            decoration: InputDecoration(
                              hintText: 'Zoeken op naam, kenteken of nummer...',
                              prefixIcon: const Icon(Icons.search, size: 20),
                              contentPadding: const EdgeInsets.symmetric(
                                vertical: 10,
                              ),
                              fillColor: AppTheme.bg(context),
                              filled: true,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
                                borderSide: BorderSide(
                                  color: AppTheme.borderOf(context),
                                ),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
                                borderSide: BorderSide(
                                  color: AppTheme.borderOf(context),
                                ),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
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
                        _AdvancedFilterButton(
                          activeCount: _advanced.activeCount,
                          onPressed: () =>
                              _openAdvanced(searched, provider.invoices),
                        ),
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
            Container(
              color: AppTheme.surf(context),
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Maandoverzicht',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: AppTheme.onSurfaceVariant(context),
                    ),
                  ),
                  const SizedBox(height: 8),
                  _StatsRow(
                    invoices: facturen
                        .where(
                          (inv) =>
                              inv.issueDate.year == DateTime.now().year &&
                              inv.issueDate.month == DateTime.now().month,
                        )
                        .toList(),
                    onTap: () => _openStats(facturen),
                  ),
                ],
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
                      padding: const EdgeInsets.all(16),
                      itemCount: invoices.length,
                      itemBuilder: (ctx, i) {
                        final invoice = invoices[i];
                        return MovableInvoiceCard(
                          key: ValueKey(invoice.id),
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
                                      builder: (_) => InvoicePreviewScreen(
                                        invoice: invoice,
                                      ),
                                    ),
                                  ),
                          ),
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

class _StatsRow extends StatelessWidget {
  final List<Invoice> invoices;
  final VoidCallback? onTap;
  const _StatsRow({required this.invoices, this.onTap});

  static double _fontSize(List<String> values) {
    final longest = values.map((v) => v.length).reduce((a, b) => a > b ? a : b);
    if (longest <= 6) return 15;
    if (longest <= 8) return 13;
    if (longest <= 10) return 11;
    return 9;
  }

  @override
  Widget build(BuildContext context) {
    final total = invoices.fold(0.0, (s, i) => s + i.totaalInclBtw);
    final paid = invoices
        .where((i) => i.isPaid)
        .fold(0.0, (s, i) => s + i.totaalInclBtw);
    final currency = invoices.isNotEmpty ? invoices.first.currency : '€';

    final totalStr = formatMoney(total, currency: currency, decimals: 0);
    final paidStr = formatMoney(paid, currency: currency, decimals: 0);
    final unpaidStr = formatMoney(
      total - paid,
      currency: currency,
      decimals: 0,
    );
    final countStr = '${invoices.length}';
    final fs = _fontSize([totalStr, paidStr, unpaidStr, countStr]);

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Row(
        children: [
          Expanded(
            flex: 2,
            child: _Stat('Totaal', totalStr, AppTheme.onSurface(context), fs),
          ),
          _div(context),
          Expanded(
            flex: 2,
            child: _Stat('Betaald', paidStr, const Color(0xFF10B981), fs),
          ),
          _div(context),
          Expanded(
            flex: 3,
            child: _Stat('Openstaand', unpaidStr, AppTheme.error, fs),
          ),
          _div(context),
          Expanded(
            flex: 2,
            child: _Stat(
              'Aantal',
              countStr,
              AppTheme.onSurfaceVariant(context),
              fs,
            ),
          ),
          const Icon(
            Icons.chevron_right,
            size: 16,
            color: AppTheme.textSecondary,
          ),
        ],
      ),
    );
  }

  Widget _div(BuildContext context) => Container(
    height: 30,
    width: 1,
    color: AppTheme.borderOf(context),
    margin: const EdgeInsets.symmetric(horizontal: 8),
  );
}

class _Stat extends StatelessWidget {
  final String label, value;
  final Color color;
  final double fontSize;
  const _Stat(this.label, this.value, this.color, this.fontSize);

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.center,
    children: [
      Text(
        label,
        style: const TextStyle(color: AppTheme.textSecondary, fontSize: 11),
        overflow: TextOverflow.ellipsis,
      ),
      FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          value,
          style: TextStyle(
            color: color,
            fontWeight: FontWeight.w700,
            fontSize: fontSize,
          ),
        ),
      ),
    ],
  );
}

@visibleForTesting
class InvoiceCard extends StatelessWidget {
  final Invoice invoice;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final EdgeInsetsGeometry margin;
  final bool wrapInCard;

  /// While the list is selecting, the icon becomes a tick box and the badge
  /// menus go quiet — a tap anywhere on the card toggles it.
  final bool selecting;
  final bool selected;

  const InvoiceCard({
    super.key,
    required this.invoice,
    required this.onTap,
    this.onLongPress,
    this.margin = const EdgeInsets.only(bottom: 10),
    this.wrapInCard = true,
    this.selecting = false,
    this.selected = false,
  });

  static const _numberStyle = TextStyle(
    fontWeight: FontWeight.w700,
    fontSize: 14,
  );
  static const _leadingSize = 44.0;
  static const _iconGap = 14.0;
  static const _badgeGap = 8.0;
  static const _chevronGap = 4.0;

  /// The space between the header (number + badge) and the amount.
  static const _amountGap = 8.0;

  /// The amount does not shrink below this unless the number itself needs
  /// the space. On a card too narrow for both beside the number and badge, the
  /// badge drops under the number rather than either being cut.
  static const _minAmountRoom = 64.0;

  /// What the amount may take of the card's inner width [box]. In order of
  /// priority: the number always fits whole; then the amount keeps
  /// [_minAmountRoom]; the badge stays beside the number only if there is room
  /// left for it, and otherwise wraps under it.
  double _amountRoom(BuildContext context, BoxConstraints box) {
    final scaler = MediaQuery.textScalerOf(context);
    final badgeLabel = invoice.isQuote
        ? invoice.shortDocumentLabel
        : invoice.statusLabel;
    final number = _textWidth(invoice.invoiceNumber, _numberStyle, scaler);
    final badge = _badgeGap + _BadgeChip.widthOf(badgeLabel, scaler);
    final chevron = selecting
        ? 0.0
        : _chevronGap + (IconTheme.of(context).size ?? 24);
    // Everything but the icon and chevron, less the gap before the amount.
    final free = box.maxWidth - _leadingSize - _iconGap - chevron - _amountGap;

    final besideHeader = free - number - badge;
    if (besideHeader >= _minAmountRoom) return besideHeader;
    final besideNumber = free - number;
    final room = besideNumber < _minAmountRoom ? besideNumber : _minAmountRoom;
    return room < 0 ? 0 : room;
  }

  @override
  Widget build(BuildContext context) {
    final content = InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Container(
        color: selected ? AppTheme.primary.withAlpha(20) : null,
        padding: const EdgeInsets.all(16),
        child: LayoutBuilder(
          builder: (context, box) => Row(
            children: [
              Container(
                width: _leadingSize,
                height: _leadingSize,
                decoration: BoxDecoration(
                  color: selected
                      ? AppTheme.primary
                      : AppTheme.primary.withAlpha(26),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  selected
                      ? Icons.check
                      : selecting
                      ? Icons.check_box_outline_blank
                      : Icons.receipt_long,
                  color: selected ? Colors.white : AppTheme.primary,
                  size: 22,
                ),
              ),
              const SizedBox(width: _iconGap),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Side by side whenever the amount's room allows; on a
                    // card too narrow even for that, the badge drops under
                    // the number. Neither is ever cut.
                    Wrap(
                      spacing: _badgeGap,
                      runSpacing: 2,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(invoice.invoiceNumber, style: _numberStyle),
                        IgnorePointer(
                          ignoring: selecting,
                          child: invoice.isQuote
                              ? _QuoteBadge(invoice: invoice)
                              : _TappableStatusBadge(invoice: invoice),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      () {
                        final ref = invoice.clientKenteken.isNotEmpty
                            ? invoice.clientKenteken
                            : invoice.clientProductType;
                        return ref.isNotEmpty
                            ? '${invoice.clientNaam} · $ref'
                            : invoice.clientNaam;
                      }(),
                      style: const TextStyle(
                        color: AppTheme.textSecondary,
                        fontSize: 13,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      DateFormat('dd-MM-yyyy').format(invoice.issueDate),
                      style: const TextStyle(
                        color: AppTheme.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              // The number and badge are never cut, so the amount gets only
              // what they leave, shrinking to fit — a quote's range
              // ("€1 210,00 - €4 840,00") is wide. A badge pushed past the
              // header's edge would still be painted but no longer hit-tested,
              // so its tap would open the card instead.
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: _amountRoom(context, box),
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
                      fontSize: 15,
                      color: AppTheme.onSurface(context),
                    ),
                  ),
                ),
              ),
              if (!selecting) ...[
                const SizedBox(width: _chevronGap),
                const Icon(Icons.chevron_right, color: AppTheme.textSecondary),
              ],
            ],
          ),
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
          selectedColor: AppTheme.primary.withAlpha(26),
          labelStyle: TextStyle(
            color: selected
                ? AppTheme.primary
                : AppTheme.onSurfaceVariant(context),
            fontWeight: selected ? FontWeight.w600 : FontWeight.normal,
          ),
          side: BorderSide(
            color: selected ? AppTheme.primary : AppTheme.borderOf(context),
          ),
        ),
      ),
    );
  }
}

class _TappableStatusBadge extends StatelessWidget {
  final Invoice invoice;
  const _TappableStatusBadge({required this.invoice});

  /// The states an invoice can be put in from its badge. How it was paid is
  /// part of the state, so there are two paid ones.
  static const _allStatuses = [
    ('concept', 'Concept'),
    (Invoice.paidCash, 'Contant betaald'),
    (Invoice.paidCard, 'Pin betaald'),
  ];

  static Color _colorFor(String s) => switch (s) {
    Invoice.paidCash || 'betaald' => AppTheme.cash,
    Invoice.paidCard => AppTheme.card,
    _ => AppTheme.textSecondary,
  };

  @override
  Widget build(BuildContext context) {
    final color = _colorFor(invoice.status);
    final label = invoice.statusLabel;

    return PopupMenuButton<String>(
      onSelected: (s) =>
          context.read<InvoiceProvider>().updateStatus(invoice.id, s),
      itemBuilder: (_) => _allStatuses
          .where((s) => s.$1 != invoice.status)
          .map((s) => PopupMenuItem(value: s.$1, child: Text(s.$2)))
          .toList(),
      padding: EdgeInsets.zero,
      child: _BadgeChip(label: label, color: color),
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
    return PopupMenuButton<String>(
      onSelected: (_) => convertQuoteToInvoice(context, invoice),
      itemBuilder: (_) => const [
        PopupMenuItem(value: 'factuur', child: Text('Omzetten naar factuur')),
      ],
      padding: EdgeInsets.zero,
      child: _BadgeChip(
        label: invoice.shortDocumentLabel,
        color: AppTheme.primary,
      ),
    );
  }
}

/// The small tinted label with a drop-down arrow beside a card's number. Its
/// look lives here alone so [widthOf] measures exactly what is drawn.
class _BadgeChip extends StatelessWidget {
  final String label;
  final Color color;
  const _BadgeChip({required this.label, required this.color});

  static const _textStyle = TextStyle(
    fontWeight: FontWeight.w600,
    fontSize: 10,
  );
  static const _hPadding = 6.0;
  static const _iconSize = 12.0;

  /// The width a badge reading [label] takes up.
  static double widthOf(String label, TextScaler scaler) =>
      _hPadding * 2 + _textWidth(label, _textStyle, scaler) + _iconSize;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: _hPadding, vertical: 2),
    decoration: BoxDecoration(
      color: color.withAlpha(26),
      borderRadius: BorderRadius.circular(4),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: _textStyle.copyWith(color: color)),
        Icon(Icons.arrow_drop_down, size: _iconSize, color: color),
      ],
    ),
  );
}

/// How wide [text] lays out on one line in [style].
double _textWidth(String text, TextStyle style, TextScaler scaler) {
  final painter = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: TextDirection.ltr,
    textScaler: scaler,
    maxLines: 1,
  )..layout();
  final width = painter.width;
  painter.dispose();
  return width;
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
      icon: const Icon(Icons.sort),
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
