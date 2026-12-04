import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../config/theme.dart';
import '../../models/business_info.dart';
import '../../models/inventory.dart';
import '../../models/product.dart';
import '../../providers/business_provider.dart';
import '../../providers/inventory_provider.dart';
import '../../providers/invoice_provider.dart';
import '../../providers/product_provider.dart';
import '../../utils/price.dart';
import '../../widgets/category_selector.dart';
import '../../widgets/group_row.dart';
import '../../widgets/sliding_segments.dart';

/// The inventory: the products picked from Producten to be counted, and the
/// parts open invoices have taken off the shelf ("Gereserveerd"). Deleting an
/// invoice puts its parts back by itself; a deleted invoice only shows up here
/// when that restock failed (or predates it), to be put back or written off.
class InventoryScreen extends StatefulWidget {
  const InventoryScreen({super.key});

  @override
  State<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends State<InventoryScreen> {
  bool _showReserved = false;

  final _searchCtrl = TextEditingController();
  final _searchFocus = FocusNode();
  String _query = '';

  @override
  void initState() {
    super.initState();
    _searchCtrl.addListener(() {
      final q = _searchCtrl.text.trim().toLowerCase();
      if (q != _query) setState(() => _query = q);
    });
    // The search button's icon follows the field's focus.
    _searchFocus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final products = context.watch<ProductProvider>();
    final inventory = context.watch<InventoryProvider>();
    final invoices = context.watch<InvoiceProvider>();
    final stock = products.stockProducts;

    // Until the invoices are in, every hold would look orphaned.
    final liveIds = {for (final i in invoices.allInvoices) i.id};
    bool isCancelled(StockHold h) =>
        invoices.isLoaded && !liveIds.contains(h.invoiceId);
    final cancelledCount = inventory.holds.where(isCancelled).length;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Column(
        children: [
          // Search first, then the page switch: the search serves both
          // pages, filtering the stock and the reservations alike.
          _searchField(),
          // On the search field's surface, so the two read as one header
          // band rather than a strip of page background between them.
          Container(
            color: AppTheme.surf(context),
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: SlidingSegments(
              selected: _showReserved ? 1 : 0,
              onSelected: (i) => setState(() => _showReserved = i == 1),
              segments: [
                SlidingSegment(
                  Icons.warehouse_outlined,
                  'Voorraad (${stock.length})',
                ),
                SlidingSegment(
                  Icons.hourglass_empty,
                  'Gereserveerd (${inventory.holds.length})',
                  badge: cancelledCount,
                ),
              ],
            ),
          ),
          Expanded(
            child: !products.isLoaded || !inventory.isLoaded
                ? const Center(child: CircularProgressIndicator())
                : _showReserved
                ? _ReservedList(
                    holds: inventory.holds,
                    products: products.products,
                    isCancelled: isCancelled,
                    query: _query,
                    searchText: _searchCtrl.text.trim(),
                  )
                : _StockList(
                    products: stock,
                    inventory: inventory,
                    query: _query,
                    searchText: _searchCtrl.text.trim(),
                  ),
          ),
        ],
      ),
      // Round and icon-only, as in Producten: the quiet one searches, the
      // blue one adds. Adding belongs to the stock page only.
      floatingActionButton: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          FloatingActionButton(
            heroTag: 'inventory_search',
            tooltip: _searchFocus.hasFocus ? 'Zoeken sluiten' : 'Zoeken',
            onPressed: () => _searchFocus.hasFocus
                ? _searchFocus.unfocus()
                : _searchFocus.requestFocus(),
            backgroundColor: AppTheme.surf(context),
            foregroundColor: AppTheme.primary,
            elevation: 2,
            shape: CircleBorder(
              side: BorderSide(color: AppTheme.borderOf(context)),
            ),
            child: Icon(
              _searchFocus.hasFocus ? Icons.search_off : Icons.search,
            ),
          ),
          if (!_showReserved) ...[
            const SizedBox(width: 12),
            FloatingActionButton(
              heroTag: 'inventory_add',
              tooltip: 'Producten toevoegen',
              onPressed: _addProducts,
              shape: const CircleBorder(),
              child: const Icon(Icons.add, size: 28),
            ),
          ],
        ],
      ),
    );
  }

  Widget _searchField() {
    return Container(
      color: AppTheme.surf(context),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: TextField(
        controller: _searchCtrl,
        focusNode: _searchFocus,
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          hintText: 'Zoeken',
          prefixIcon: const Icon(Icons.search, size: 20),
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(vertical: 12),
          fillColor: AppTheme.fillOf(context),
          filled: true,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(AppTheme.radius),
            borderSide: BorderSide.none,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(AppTheme.radius),
            borderSide: BorderSide.none,
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: AppTheme.primary, width: 2),
          ),
          suffixIcon: _query.isNotEmpty
              ? IconButton(
                  icon: const Icon(Icons.clear, size: 18),
                  onPressed: _searchCtrl.clear,
                )
              : null,
        ),
      ),
    );
  }

  Future<void> _addProducts() async {
    final provider = context.read<ProductProvider>();
    final candidates = provider.products.where((p) => !p.trackStock).toList();
    if (candidates.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Alle producten staan al in de voorraad.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    final picked = await Navigator.of(context).push<List<String>>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => _TrackProductsScreen(products: candidates),
      ),
    );
    if (picked == null || picked.isEmpty) return;
    await provider.setTracking(picked, true);
  }
}

// ── Voorraad ────────────────────────────────────────────────────────────────

/// The products being counted, in the Producten tab's accordion — categories,
/// then their sub-categories — with a search field above. A search lists the
/// hits grouped under "Categorie › Subcategorie", as Producten does.
class _StockList extends StatefulWidget {
  final List<Product> products;
  final InventoryProvider inventory;

  /// The search, lower-cased and trimmed ('' when not searching), and as
  /// typed for the "no results" line. The field itself sits on the screen,
  /// above the page switch, so it serves both pages.
  final String query;
  final String searchText;

  const _StockList({
    required this.products,
    required this.inventory,
    required this.query,
    required this.searchText,
  });

  @override
  State<_StockList> createState() => _StockListState();
}

class _StockListState extends State<_StockList> {
  String get _query => widget.query;

  /// Open category ('' = "Overig") and open sub-category, keyed with
  /// [subCategoryKey] — one of each at a time, as in Producten.
  String? _expandedCategory;
  String? _expandedSub;

  List<Product> get _products => widget.products;

  List<Product> get _uncategorized =>
      _products.where((p) => p.category.isEmpty).toList();

  @override
  Widget build(BuildContext context) {
    if (_products.isEmpty) {
      return const _Empty(
        icon: Icons.warehouse_outlined,
        title: 'Nog niets in de voorraad',
        message:
            'Voeg producten toe die je op voorraad hebt. Komen ze op een '
            'factuur, dan gaan ze vanzelf van de voorraad af. Arbeid en '
            'andere diensten laat je er gewoon buiten.',
      );
    }

    final business = context.watch<BusinessProvider>();
    final subOrder = business.subCategoryOrder;
    final present = _products
        .map((p) => p.category)
        .where((c) => c.isNotEmpty)
        .toSet();
    final categories = business.categoryOrder.where(present.contains).toList()
      ..addAll(
        present.difference(business.categoryOrder.toSet()).toList()..sort(),
      );

    return Column(
      children: [
        Expanded(
          child: CustomScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            slivers: [
              ...(_query.isNotEmpty
                  ? _searchSlivers(categories, subOrder)
                  : categories.isEmpty
                  ? [_rowSliver(_uncategorized)]
                  : _accordionSlivers(categories, subOrder)),
              // Room for the buttons floating over the list.
              const SliverToBoxAdapter(child: SizedBox(height: 96)),
            ],
          ),
        ),
      ],
    );
  }

  List<Widget> _accordionSlivers(
    List<String> categories,
    List<String> subOrder,
  ) {
    final uncategorized = _uncategorized;
    return [
      for (final cat in categories) ...[
        _categoryHeader(cat, _products.where((p) => p.category == cat).length),
        if (_expandedCategory == cat) ..._categoryBody(cat, subOrder),
      ],
      if (uncategorized.isNotEmpty) ...[
        _categoryHeader('', uncategorized.length),
        if (_expandedCategory == '') _rowSliver(uncategorized),
      ],
    ];
  }

  Widget _categoryHeader(String cat, int count) {
    return SliverToBoxAdapter(
      child: CategoryHeader(
        label: cat.isEmpty ? 'Overig' : toTitleCase(cat),
        count: count,
        isExpanded: _expandedCategory == cat,
        onTap: () => setState(() {
          _expandedCategory = _expandedCategory == cat ? null : cat;
          _expandedSub = null;
        }),
      ),
    );
  }

  /// A category's sub-category headers, then its "Overig" bucket — or just
  /// its products when it has no sub-categories.
  List<Widget> _categoryBody(String cat, List<String> subOrder) {
    final subs = orderedSubCategoriesIn(_products, cat, subOrder);
    final loose = productsIn(_products, cat, '');
    if (subs.isEmpty) return [_rowSliver(loose)];

    final slivers = <Widget>[];
    for (final sub in [...subs, '']) {
      final products = sub.isEmpty ? loose : productsIn(_products, cat, sub);
      if (products.isEmpty) continue;
      final key = subCategoryKey(cat, sub);
      slivers.add(
        SliverToBoxAdapter(
          child: SubCategoryHeader(
            label: sub.isEmpty ? 'Overig' : toTitleCase(sub),
            count: products.length,
            isExpanded: _expandedSub == key,
            onTap: () =>
                setState(() => _expandedSub = _expandedSub == key ? null : key),
          ),
        ),
      );
      if (_expandedSub == key) slivers.add(_rowSliver(products));
    }
    return slivers;
  }

  /// One group per (category, sub-category) with hits. A matching category
  /// or sub-category name shows everything filed under it.
  List<Widget> _searchSlivers(List<String> categories, List<String> subOrder) {
    final q = _query;
    bool matches(Product p) =>
        p.name.toLowerCase().contains(q) ||
        p.description.toLowerCase().contains(q);

    final slivers = <Widget>[];
    void addGroup(String label, List<Product> group) {
      if (group.isEmpty) return;
      slivers.add(_rowSliver(group, label: label));
    }

    for (final cat in categories) {
      final catMatches = cat.toLowerCase().contains(q);
      for (final sub in [
        ...orderedSubCategoriesIn(_products, cat, subOrder),
        '',
      ]) {
        final group = productsIn(_products, cat, sub);
        final subMatches = sub.isNotEmpty && sub.toLowerCase().contains(q);
        addGroup(
          sub.isEmpty
              ? toTitleCase(cat)
              : '${toTitleCase(cat)} › ${toTitleCase(sub)}',
          catMatches || subMatches ? group : group.where(matches).toList(),
        );
      }
    }
    addGroup('Overig', _uncategorized.where(matches).toList());

    if (slivers.isEmpty) {
      slivers.add(
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Text(
              'Geen resultaten voor "${widget.searchText}".',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppTheme.onSurfaceVariant(context)),
            ),
          ),
        ),
      );
    }
    return slivers;
  }

  /// The products as one connected block, like a day in Facturen: one
  /// rounded outline with thin dividers, [label] (a search group's name) in
  /// its top border. Each row draws its own slice, so the list stays lazy.
  Widget _rowSliver(List<Product> products, {String? label}) {
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      sliver: SliverList.builder(
        itemCount: products.length,
        itemBuilder: (_, i) => InvoiceGroupRow(
          key: ValueKey('stock-${products[i].id}'),
          first: i == 0,
          last: i == products.length - 1,
          label: label,
          child: _StockRow(
            product: products[i],
            reserved: widget.inventory.reservedFor(products[i].id),
          ),
        ),
      ),
    );
  }
}

class _StockRow extends StatelessWidget {
  final Product product;
  final double reserved;

  const _StockRow({required this.product, required this.reserved});

  @override
  Widget build(BuildContext context) {
    final provider = context.read<ProductProvider>();
    // The default is set in Instellingen: 1 unless changed. A product can
    // have its own — smaller when counted in litres or metres, larger when
    // bought by the box.
    final defaultStep = context.select<BusinessProvider, double>(
      (b) => b.businessInfo?.stockStep ?? 1,
    );
    // The product's own step when it has one (via ⋮ → Stapgrootte).
    final step = product.stockStep ?? defaultStep;
    final stepLabel = formatStock(step).replaceAll('.', ',');
    final stock = product.stock;
    final color = stock < 0
        ? AppTheme.error
        : stock == 0
        ? const Color(0xFFF59E0B)
        : AppTheme.onSurface(context);
    // The category is the header the row sits under, so it is not repeated.
    final details = [if (reserved > 0) '${formatStock(reserved)} gereserveerd'];

    // No card of its own: the block it sits in draws the outline.
    return Material(
      type: MaterialType.transparency,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 0, 6),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    product.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 15,
                    ),
                  ),
                  if (details.isNotEmpty)
                    Text(
                      details.join(' · '),
                      style: TextStyle(
                        fontSize: 12,
                        color: AppTheme.onSurfaceVariant(context),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ),
            ),
            // One stepper pill: big enough to hit with a thumb, and the
            // count in the middle opens the exact-number dialog.
            Container(
              decoration: BoxDecoration(
                color: AppTheme.fillOf(context),
                borderRadius: BorderRadius.circular(22),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: const Icon(Icons.remove_rounded, size: 20),
                    tooltip: '$stepLabel minder',
                    color: AppTheme.onSurfaceVariant(context),
                    onPressed: () => provider.adjustStock(product.id, -step),
                  ),
                  InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => _editCount(context),
                    child: Container(
                      constraints: const BoxConstraints(
                        minWidth: 36,
                        minHeight: 44,
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        formatStock(stock),
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                          color: color,
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.add_rounded, size: 20),
                    tooltip: '$stepLabel meer',
                    color: AppTheme.primary,
                    onPressed: () => provider.adjustStock(product.id, step),
                  ),
                ],
              ),
            ),
            PopupMenuButton<String>(
              popUpAnimationStyle: AppTheme.menuAnimation,
              icon: Icon(
                Icons.more_vert,
                size: 20,
                color: AppTheme.onSurfaceVariant(context),
              ),
              tooltip: 'Meer',
              onSelected: (v) {
                if (v == 'count') _editCount(context);
                if (v == 'step') _editStep(context, defaultStep);
                if (v == 'untrack') _confirmUntrack(context);
              },
              itemBuilder: (_) => [
                const PopupMenuItem(
                  value: 'count',
                  child: Text('Aantal invoeren'),
                ),
                PopupMenuItem(
                  value: 'step',
                  child: Text('Stapgrootte ($stepLabel)'),
                ),
                const PopupMenuItem(
                  value: 'untrack',
                  child: Text('Uit voorraad halen'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _editCount(BuildContext context) async {
    final provider = context.read<ProductProvider>();
    final value = await showDialog<double>(
      context: context,
      builder: (_) => _CountDialog(product: product),
    );
    if (value != null) await provider.setStock(product.id, value);
  }

  /// Picks this product's −/+ step, or "Standaard" to follow Instellingen.
  Future<void> _editStep(BuildContext context, double defaultStep) async {
    final provider = context.read<ProductProvider>();
    String label(double v) => formatStock(v).replaceAll('.', ',');
    // A sentinel for "Standaard": showDialog's null already means dismissed.
    const useDefault = -1.0;
    final picked = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Stapgrootte'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Hoeveel de − en + knoppen van "${product.name}" afhalen of '
              'bijtellen.',
              style: TextStyle(
                fontSize: 13,
                color: AppTheme.onSurfaceVariant(context),
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ChoiceChip(
                  label: Text('Standaard (${label(defaultStep)})'),
                  selected: product.stockStep == null,
                  onSelected: (_) => Navigator.pop(ctx, useDefault),
                ),
                for (final v in BusinessInfo.stockSteps)
                  ChoiceChip(
                    label: Text(label(v)),
                    selected: product.stockStep == v,
                    onSelected: (_) => Navigator.pop(ctx, v),
                  ),
              ],
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Annuleren'),
          ),
        ],
      ),
    );
    if (picked == null) return;
    await provider.setStockStep(
      product.id,
      picked == useDefault ? null : picked,
    );
  }

  Future<void> _confirmUntrack(BuildContext context) async {
    final provider = context.read<ProductProvider>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Uit voorraad halen?'),
        content: Text(
          '"${product.name}" blijft in Producten staan, maar wordt niet meer '
          'geteld als hij op een factuur komt.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuleren'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Uit voorraad halen'),
          ),
        ],
      ),
    );
    if (ok == true) await provider.setTracking([product.id], false);
  }
}

class _CountDialog extends StatefulWidget {
  final Product product;
  const _CountDialog({required this.product});

  @override
  State<_CountDialog> createState() => _CountDialogState();
}

class _CountDialogState extends State<_CountDialog> {
  late final TextEditingController _ctrl = TextEditingController(
    text: formatStock(widget.product.stock),
  );
  String? _error;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _submit() {
    final value = parseDecimalInput(_ctrl.text);
    if (value == null) {
      setState(() => _error = 'Ongeldig aantal');
      return;
    }
    Navigator.pop(context, value);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.product.name),
      content: TextField(
        controller: _ctrl,
        autofocus: true,
        keyboardType: const TextInputType.numberWithOptions(
          decimal: true,
          signed: true,
        ),
        onTap: () => _ctrl.selection = TextSelection(
          baseOffset: 0,
          extentOffset: _ctrl.text.length,
        ),
        onSubmitted: (_) => _submit(),
        decoration: InputDecoration(
          labelText: 'Op voorraad',
          suffixText: widget.product.unit,
          errorText: _error,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Annuleren'),
        ),
        TextButton(onPressed: _submit, child: const Text('Opslaan')),
      ],
    );
  }
}

// ── Gereserveerd ────────────────────────────────────────────────────────────

class _ReservedList extends StatelessWidget {
  final List<StockHold> holds;
  final List<Product> products;
  final bool Function(StockHold) isCancelled;

  /// The screen's search, lower-cased ('' when not searching), and as typed.
  final String query;
  final String searchText;

  const _ReservedList({
    required this.holds,
    required this.products,
    required this.isCancelled,
    this.query = '',
    this.searchText = '',
  });

  /// A hold matches on its invoice, client, kenteken or any of its products.
  bool _matches(StockHold h, Map<String, String> names) {
    final q = query;
    return [
      h.invoiceLabel,
      h.clientNaam,
      h.clientKenteken,
      for (final id in h.quantities.keys) names[id] ?? h.names[id] ?? '',
    ].any((t) => t.toLowerCase().contains(q));
  }

  @override
  Widget build(BuildContext context) {
    if (holds.isEmpty) {
      return const _Empty(
        icon: Icons.hourglass_empty,
        title: 'Niets gereserveerd',
        message:
            'Onderdelen op een concept- of werkplaatsfactuur staan hier '
            'tot de factuur betaald is. Wordt de factuur verwijderd, dan '
            'gaan ze vanzelf terug in de voorraad.',
      );
    }
    // Cancelled invoices first: those are the ones asking for something.
    final sorted = [...holds]
      ..sort((a, b) {
        final ca = isCancelled(a) ? 0 : 1;
        final cb = isCancelled(b) ? 0 : 1;
        return ca != cb ? ca - cb : b.updatedAt.compareTo(a.updatedAt);
      });
    final names = {for (final p in products) p.id: p.name};
    if (query.isNotEmpty) {
      sorted.retainWhere((h) => _matches(h, names));
      if (sorted.isEmpty) {
        return Padding(
          padding: const EdgeInsets.all(32),
          child: Text(
            'Geen resultaten voor "$searchText".',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppTheme.onSurfaceVariant(context)),
          ),
        );
      }
    }

    return ListView.separated(
      // Room at the bottom for the search button floating over the list.
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
      itemCount: sorted.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (_, i) => _HoldCard(
        hold: sorted[i],
        cancelled: isCancelled(sorted[i]),
        productNames: names,
      ),
    );
  }
}

class _HoldCard extends StatelessWidget {
  final StockHold hold;
  final bool cancelled;
  final Map<String, String> productNames;

  const _HoldCard({
    required this.hold,
    required this.cancelled,
    required this.productNames,
  });

  String _nameOf(String id) =>
      productNames[id] ?? hold.names[id] ?? 'Verwijderd product';

  @override
  Widget build(BuildContext context) {
    const warn = Color(0xFFF59E0B);
    final who = [
      hold.clientNaam,
      hold.clientKenteken,
    ].where((s) => s.isNotEmpty).join(' · ');

    return Card(
      margin: EdgeInsets.zero,
      shape: cancelled
          ? RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: const BorderSide(color: warn),
            )
          : null,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        hold.invoiceLabel,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                      ),
                      if (who.isNotEmpty)
                        Text(
                          who,
                          style: TextStyle(
                            fontSize: 12,
                            color: AppTheme.onSurfaceVariant(context),
                          ),
                        ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: (cancelled ? warn : AppTheme.primary).withAlpha(26),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    cancelled ? 'Factuur verwijderd' : 'Op factuur',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: cancelled ? warn : AppTheme.primary,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
              ],
            ),
            const SizedBox(height: 6),
            for (final e in hold.quantities.entries)
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${formatStock(e.value)} × ${_nameOf(e.key)}',
                      style: const TextStyle(fontSize: 13),
                    ),
                  ),
                  if (cancelled)
                    IconButton(
                      tooltip: 'Terug in voorraad',
                      icon: const Icon(Icons.undo, size: 18),
                      color: AppTheme.primary,
                      visualDensity: VisualDensity.compact,
                      onPressed: () => _run(
                        context,
                        (inv) =>
                            inv.restock(hold.invoiceId, productIds: [e.key]),
                        '${_nameOf(e.key)} terug in voorraad',
                      ),
                    )
                  else
                    const SizedBox(height: 32),
                ],
              ),
            if (cancelled)
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => _confirmWriteOff(context),
                    child: const Text(
                      'Afschrijven',
                      style: TextStyle(color: AppTheme.error),
                    ),
                  ),
                  const SizedBox(width: 4),
                  FilledButton.icon(
                    onPressed: () => _run(
                      context,
                      (inv) => inv.restock(hold.invoiceId),
                      'Terug in voorraad gezet',
                    ),
                    icon: const Icon(Icons.undo, size: 18),
                    label: const Text('Alles terugzetten'),
                  ),
                ],
              )
            else
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  'Verkocht zodra de factuur betaald is.',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppTheme.onSurfaceVariant(context),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmWriteOff(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Afschrijven?'),
        content: const Text(
          'Deze onderdelen gaan niet terug in de voorraad — bijvoorbeeld '
          'omdat ze toch gebruikt of kapot zijn.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuleren'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text(
              'Afschrijven',
              style: TextStyle(color: AppTheme.error),
            ),
          ),
        ],
      ),
    );
    if (ok == true && context.mounted) {
      await _run(
        context,
        (inv) => inv.writeOff(hold.invoiceId),
        'Afgeschreven',
      );
    }
  }

  Future<void> _run(
    BuildContext context,
    Future<void> Function(InventoryProvider) action,
    String done,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await action(context.read<InventoryProvider>());
      messenger.showSnackBar(
        SnackBar(content: Text(done), behavior: SnackBarBehavior.floating),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(e is StateError ? e.message : 'Mislukt: $e'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }
}

// ── Adding products ─────────────────────────────────────────────────────────

/// Picks products from Producten to start counting. Pops the chosen ids.
///
/// Laid out as the Producten tab's own accordion — categories, then their
/// sub-categories — and each of those headers ticks everything under it.
class _TrackProductsScreen extends StatefulWidget {
  final List<Product> products;
  const _TrackProductsScreen({required this.products});

  @override
  State<_TrackProductsScreen> createState() => _TrackProductsScreenState();
}

class _TrackProductsScreenState extends State<_TrackProductsScreen> {
  final _selected = <String>{};
  String _query = '';

  /// Open category ('' = "Overig") and open sub-category, keyed with
  /// [subCategoryKey] — one of each at a time, as in Producten.
  String? _expandedCategory;
  String? _expandedSub;

  late final List<String> _categories;
  late final List<String> _subOrder;

  @override
  void initState() {
    super.initState();
    final business = context.read<BusinessProvider>();
    _subOrder = business.subCategoryOrder;
    final all = widget.products
        .map((p) => p.category)
        .where((c) => c.isNotEmpty)
        .toSet();
    _categories = business.categoryOrder.where(all.contains).toList();
    _categories.addAll(all.difference(_categories.toSet()).toList()..sort());
  }

  List<Product> get _uncategorized =>
      widget.products.where((p) => p.category.isEmpty).toList();

  /// true = all of [group] picked, false = none, null = some.
  bool? _stateOf(List<Product> group) {
    final n = group.where((p) => _selected.contains(p.id)).length;
    return n == 0 ? false : (n == group.length ? true : null);
  }

  void _selectGroup(List<Product> group, bool select) => setState(() {
    final ids = group.map((p) => p.id);
    select ? _selected.addAll(ids) : _selected.removeAll(ids);
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Naar voorraad'),
        actions: [
          TextButton(
            onPressed: _selected.isEmpty
                ? null
                : () => Navigator.pop(context, _selected.toList()),
            child: Text(
              _selected.isEmpty
                  ? 'Toevoegen'
                  : 'Toevoegen (${_selected.length})',
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              decoration: const InputDecoration(
                hintText: 'Zoeken…',
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: CustomScrollView(
              slivers: _query.isNotEmpty
                  ? _searchSlivers()
                  : _categories.isEmpty
                  ? [_productSliver(_uncategorized)]
                  : _accordionSlivers(),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _accordionSlivers() {
    final uncategorized = _uncategorized;
    return [
      for (final cat in _categories) ...[
        _categoryHeader(
          cat,
          widget.products.where((p) => p.category == cat).toList(),
        ),
        if (_expandedCategory == cat) ..._categoryBody(cat),
      ],
      if (uncategorized.isNotEmpty) ...[
        _categoryHeader('', uncategorized),
        if (_expandedCategory == '') _productSliver(uncategorized),
      ],
      const SliverToBoxAdapter(child: SizedBox(height: 32)),
    ];
  }

  Widget _categoryHeader(String cat, List<Product> products) {
    return SliverToBoxAdapter(
      child: CategoryHeader(
        label: cat.isEmpty ? 'Overig' : toTitleCase(cat),
        count: products.length,
        isExpanded: _expandedCategory == cat,
        onTap: () => setState(() {
          _expandedCategory = _expandedCategory == cat ? null : cat;
          _expandedSub = null;
        }),
        selected: _stateOf(products),
        onSelect: (v) => _selectGroup(products, v),
      ),
    );
  }

  /// A category's sub-category headers, then its "Overig" bucket — or just
  /// its products when it has no sub-categories.
  List<Widget> _categoryBody(String cat) {
    final subs = orderedSubCategoriesIn(widget.products, cat, _subOrder);
    final loose = productsIn(widget.products, cat, '');
    if (subs.isEmpty) return [_productSliver(loose)];

    final slivers = <Widget>[];
    for (final sub in [...subs, '']) {
      final products = sub.isEmpty
          ? loose
          : productsIn(widget.products, cat, sub);
      if (products.isEmpty) continue;
      final key = subCategoryKey(cat, sub);
      slivers.add(
        SliverToBoxAdapter(
          child: SubCategoryHeader(
            label: sub.isEmpty ? 'Overig' : toTitleCase(sub),
            count: products.length,
            isExpanded: _expandedSub == key,
            onTap: () =>
                setState(() => _expandedSub = _expandedSub == key ? null : key),
            selected: _stateOf(products),
            onSelect: (v) => _selectGroup(products, v),
          ),
        ),
      );
      if (_expandedSub == key) {
        slivers.add(_productSliver(products, indent: 20));
      }
    }
    return slivers;
  }

  /// While searching: one labelled group per (category, sub-category) with
  /// hits, as Producten shows them. A matching category or sub-category name
  /// shows everything filed under it.
  List<Widget> _searchSlivers() {
    final q = _query;
    bool matches(Product p) =>
        p.name.toLowerCase().contains(q) ||
        p.description.toLowerCase().contains(q);

    final slivers = <Widget>[];
    void addGroup(String label, List<Product> group) {
      if (group.isEmpty) return;
      slivers
        ..add(SliverToBoxAdapter(child: _SearchGroupHeader(label: label)))
        ..add(_productSliver(group));
    }

    for (final cat in _categories) {
      final catMatches = cat.toLowerCase().contains(q);
      for (final sub in [
        ...orderedSubCategoriesIn(widget.products, cat, _subOrder),
        '',
      ]) {
        final group = productsIn(widget.products, cat, sub);
        final subMatches = sub.isNotEmpty && sub.toLowerCase().contains(q);
        addGroup(
          sub.isEmpty
              ? toTitleCase(cat)
              : '${toTitleCase(cat)} › ${toTitleCase(sub)}',
          catMatches || subMatches ? group : group.where(matches).toList(),
        );
      }
    }
    addGroup('Overig', _uncategorized.where(matches).toList());

    if (slivers.isEmpty) {
      slivers.add(
        SliverFillRemaining(
          hasScrollBody: false,
          child: Center(
            child: Text(
              'Geen resultaten voor "$_query".',
              style: TextStyle(color: AppTheme.onSurfaceVariant(context)),
            ),
          ),
        ),
      );
    }
    return slivers;
  }

  Widget _productSliver(List<Product> products, {double indent = 4}) {
    return SliverList(
      delegate: SliverChildBuilderDelegate((_, i) {
        final p = products[i];
        return CheckboxListTile(
          value: _selected.contains(p.id),
          onChanged: (v) => setState(
            () => v == true ? _selected.add(p.id) : _selected.remove(p.id),
          ),
          controlAffinity: ListTileControlAffinity.leading,
          contentPadding: EdgeInsets.only(left: indent, right: 16),
          visualDensity: VisualDensity.compact,
          title: Text(
            p.name,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          subtitle: p.description.isEmpty
              ? null
              : Text(
                  p.description,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
        );
      }, childCount: products.length),
    );
  }
}

class _SearchGroupHeader extends StatelessWidget {
  final String label;
  const _SearchGroupHeader({required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      color: AppTheme.bg(context),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: AppTheme.primary,
          letterSpacing: 0.5,
        ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;

  const _Empty({
    required this.icon,
    required this.title,
    required this.message,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 56, color: AppTheme.onSurfaceVariant(context)),
            const SizedBox(height: 12),
            Text(
              title,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(color: AppTheme.onSurfaceVariant(context)),
            ),
          ],
        ),
      ),
    );
  }
}
