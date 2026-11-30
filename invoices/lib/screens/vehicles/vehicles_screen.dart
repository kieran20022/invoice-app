import 'package:flutter/material.dart';
import '../../utils/price.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../config/theme.dart';
import '../../models/invoice.dart';
import '../../models/vehicle.dart';
import '../../providers/business_provider.dart';
import '../../providers/invoice_provider.dart';
import '../../widgets/restock_snack.dart';
import '../../providers/vehicle_provider.dart';
import '../../services/email_service.dart';
import '../../services/pdf_service.dart';
import '../../services/whatsapp_service.dart';
import '../../utils/phone_format.dart';
import '../invoices/create_invoice_screen.dart';

/// Vehicles and products currently in the shop, on two pages picked with the
/// segmented button at the top. Each one carries the invoice its work is
/// billed on; tapping it opens that invoice straight at the Producten step.
class VehiclesScreen extends StatefulWidget {
  const VehiclesScreen({super.key});

  @override
  State<VehiclesScreen> createState() => _VehiclesScreenState();
}

class _VehiclesScreenState extends State<VehiclesScreen> {
  bool _busy = false;

  /// The page shown: vehicles (by plate) or products (by type).
  VehicleKind _kind = VehicleKind.vehicle;

  /// The two pages sit side by side, so a horizontal swipe switches between
  /// them; the segmented button drives the same controller.
  final _pages = PageController();

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _goTo(VehicleKind kind) {
    setState(() => _kind = kind);
    _pages.animateToPage(
      VehicleKind.values.indexOf(kind),
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    final vehicles = context.watch<VehicleProvider>();
    final isProduct = _kind == VehicleKind.product;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<VehicleKind>(
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(
                    value: VehicleKind.vehicle,
                    icon: const Icon(Icons.moped_outlined),
                    label: Text(
                      _segmentLabel(
                        'Scooters',
                        vehicles.vehicles,
                        VehicleKind.vehicle,
                      ),
                    ),
                  ),
                  ButtonSegment(
                    value: VehicleKind.product,
                    icon: const Icon(Icons.category_outlined),
                    label: Text(
                      _segmentLabel(
                        'Overig',
                        vehicles.vehicles,
                        VehicleKind.product,
                      ),
                    ),
                  ),
                ],
                selected: {_kind},
                onSelectionChanged: (s) => _goTo(s.first),
              ),
            ),
          ),
          Expanded(
            child: !vehicles.isLoaded
                ? const Center(child: CircularProgressIndicator())
                : PageView(
                    controller: _pages,
                    onPageChanged: (i) =>
                        setState(() => _kind = VehicleKind.values[i]),
                    children: [
                      for (final kind in VehicleKind.values)
                        _buildPage(context, vehicles.vehicles, kind),
                    ],
                  ),
          ),
        ],
      ),
      floatingActionButton: _buildFab(isProduct),
    );
  }

  /// One page: the records of [kind], or its empty state.
  Widget _buildPage(BuildContext context, List<Vehicle> all, VehicleKind kind) {
    final invoices = context.watch<InvoiceProvider>();
    final shown = all.where((v) => v.kind == kind).toList();
    return shown.isEmpty
        ? _EmptyState(kind: kind)
        : ListView.builder(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
            itemCount: shown.length,
            itemBuilder: (_, i) {
              final vehicle = shown[i];
              return _VehicleCard(
                vehicle: vehicle,
                invoice: _invoiceFor(invoices.allInvoices, vehicle),
                onTap: () => _openInvoice(vehicle),
                onShare: () => _shareInvoice(vehicle),
                onFinish: () => _confirmFinish(vehicle),
                onFinishAndShare: () => _finishAndShare(vehicle),
                onDelete: () => _confirmDelete(vehicle),
              );
            },
          );
  }

  Widget _buildFab(bool isProduct) {
    return FloatingActionButton.extended(
      heroTag: 'vehicles_add',
      onPressed: _busy ? null : () => _showVehicleForm(kind: _kind),
      backgroundColor: AppTheme.primary,
      icon: _busy
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white,
              ),
            )
          : const Icon(Icons.add, color: Colors.white),
      label: Text(
        isProduct ? 'Toevoegen' : 'Voertuig toevoegen',
        style: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  /// The segment's label with how many records it holds, when there are any.
  String _segmentLabel(String label, List<Vehicle> all, VehicleKind kind) {
    final count = all.where((v) => v.kind == kind).length;
    return count == 0 ? label : '$label ($count)';
  }

  Invoice? _invoiceFor(List<Invoice> invoices, Vehicle vehicle) {
    for (final inv in invoices) {
      if (inv.id == vehicle.invoiceId) return inv;
    }
    return null;
  }

  // ── Actions ────────────────────────────────────────────────────────────────

  /// Opens the vehicle's invoice at the Producten step. If the invoice is gone
  /// (deleted from the Facturen tab), a fresh one is started for the vehicle.
  Future<void> _openInvoice(Vehicle vehicle) async {
    final vehicleProvider = context.read<VehicleProvider>();
    var invoice = _invoiceFor(
      context.read<InvoiceProvider>().allInvoices,
      vehicle,
    );

    if (invoice == null) {
      final created = await _createInvoiceFor(
        vehicle.phone,
        vehicle.name,
        vehicle.plate,
        vehicle.kmstand,
        vehicle.productType,
        vehicle.frameNumber,
      );
      if (created == null || !mounted) return;
      await vehicleProvider.saveVehicle(
        vehicle.copyWith(invoiceId: created.id),
      );
      invoice = created;
    }

    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => CreateInvoiceScreen(
          editInvoice: invoice,
          initialStep: 1,
          saveOnClose: true,
        ),
      ),
    );
  }

  /// Creates and saves an empty invoice carrying the vehicle's phone number,
  /// name, plate and km stand — or, for a product, its product type. It is saved into the workshop buffer, so it
  /// stays out of the Facturen tab until the vehicle is taken out of the shop.
  Future<Invoice?> _createInvoiceFor(
    String phone,
    String name,
    String plate,
    String kmstand,
    String productType,
    String frameNumber,
  ) async {
    final invoiceProvider = context.read<InvoiceProvider>();
    final business = context.read<BusinessProvider>().businessInfo;
    if (business == null) {
      _snack('Vul eerst je bedrijfsgegevens in');
      return null;
    }

    setState(() => _busy = true);
    try {
      invoiceProvider.startNewDraft(business);
      invoiceProvider.updateDraftClient(
        telefoonnummer: phone,
        naam: name,
        kenteken: plate,
        productType: productType,
        framenummer: frameNumber,
        kmstand: kmstand,
        datum: DateFormat('dd-MM-yyyy').format(DateTime.now()),
      );
      return await invoiceProvider.saveDraft(
        status: InvoiceProvider.workshopStatus,
      );
    } catch (e) {
      invoiceProvider.clearDraft();
      _snack('Fout bij aanmaken factuur: $e');
      return null;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _showVehicleForm({
    Vehicle? vehicle,
    VehicleKind kind = VehicleKind.vehicle,
  }) async {
    final result = await showModalBottomSheet<_VehicleFormResult>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) =>
          _VehicleFormSheet(vehicle: vehicle, kind: vehicle?.kind ?? kind),
    );
    if (result == null || !mounted) return;

    final vehicleProvider = context.read<VehicleProvider>();

    if (vehicle != null) {
      await vehicleProvider.saveVehicle(
        vehicle.copyWith(
          phone: result.phone,
          name: result.name,
          plate: result.plate,
          productType: result.productType,
          frameNumber: result.frameNumber,
          icon: result.icon,
          plateColor: result.plateColor,
          kmstand: result.kmstand,
        ),
      );
      return;
    }

    final invoice = await _createInvoiceFor(
      result.phone,
      result.name,
      result.plate,
      result.kmstand,
      result.productType,
      result.frameNumber,
    );
    if (invoice == null) return;
    await vehicleProvider.saveVehicle(
      Vehicle(
        id: '',
        phone: result.phone,
        name: result.name,
        kind: kind,
        plate: result.plate,
        productType: result.productType,
        frameNumber: result.frameNumber,
        icon: result.icon,
        plateColor: result.plateColor,
        kmstand: result.kmstand,
        invoiceId: invoice.id,
        createdAt: DateTime.now(),
      ),
    );
  }

  /// Shares the vehicle's invoice PDF through the native share sheet.
  Future<void> _shareInvoice(Vehicle vehicle) async {
    final invoice = _invoiceFor(
      context.read<InvoiceProvider>().allInvoices,
      vehicle,
    );
    if (invoice == null) {
      _snack('Deze factuur bestaat niet meer');
      return;
    }

    setState(() => _busy = true);
    try {
      await _openShareSheet(invoice);
    } catch (e) {
      _snack('Delen mislukt: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Renders [invoice] and hands it to the native share sheet.
  Future<void> _openShareSheet(Invoice invoice) async {
    final businessProvider = context.read<BusinessProvider>();
    final template = businessProvider.businessInfo?.emailTemplate ?? '';
    final subject = EmailService.buildDefaultSubject(invoice);
    final body = EmailService.renderTemplate(template, invoice);
    final pdfBytes = await PdfService.generatePdf(
      invoice,
      logoBytes: businessProvider.logoBytes,
    );

    // WhatsApp drops the text when a document is attached, so the message
    // goes to the clipboard for the user to paste — same as the send flows.
    await Clipboard.setData(ClipboardData(text: '$subject\n\n$body'));

    await EmailService.shareInvoice(
      invoice: invoice,
      pdfBytes: pdfBytes,
      subject: subject,
      message: body,
    );
    _snack('Bericht gekopieerd — plak het in WhatsApp');
  }

  /// Finishes the job and opens the share sheet straight away: the invoice
  /// gets its number here, so what is shared is the real invoice rather than
  /// the unnumbered concept.
  Future<void> _finishAndShare(Vehicle vehicle) async {
    final invoiceProvider = context.read<InvoiceProvider>();
    final vehicleProvider = context.read<VehicleProvider>();

    final invoice = _invoiceFor(invoiceProvider.allInvoices, vehicle);
    if (invoice == null) {
      _snack('Deze factuur bestaat niet meer');
      return;
    }

    setState(() => _busy = true);
    try {
      // Number and release first: a vehicle deleted while its invoice is still
      // buffered would leave that invoice unreachable from either tab.
      final released = await invoiceProvider.releaseFromWorkshop(invoice);
      await vehicleProvider.deleteVehicle(vehicle.id);
      if (!mounted) return;
      await _openShareSheet(released);
    } catch (e) {
      _snack('Afronden en delen mislukt: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Finishes the job: the invoice leaves the workshop buffer — getting its
  /// number — and moves to the Facturen tab, and the vehicle leaves the shop.
  Future<void> _confirmFinish(Vehicle vehicle) async {
    final confirmed = await _confirm(
      title: vehicle.isProduct ? 'Product afronden' : 'Voertuig afronden',
      message:
          '${vehicle.reference} afronden? De factuur krijgt een nummer en '
          'verschijnt in het Facturen tabblad.',
      action: 'Afronden',
    );
    if (confirmed != true || !mounted) return;

    final invoiceProvider = context.read<InvoiceProvider>();
    final vehicleProvider = context.read<VehicleProvider>();

    // Leaving the workshop is what releases the invoice from the buffer into
    // the Facturen tab. Do that first: a vehicle deleted while its invoice is
    // still buffered would leave the invoice unreachable from either tab.
    final invoice = _invoiceFor(invoiceProvider.allInvoices, vehicle);
    if (invoice != null) {
      await invoiceProvider.releaseFromWorkshop(invoice);
    }
    await vehicleProvider.deleteVehicle(vehicle.id);
    _snack('${vehicle.reference} staat nu in het Facturen tabblad');
  }

  /// Throws the whole record away — the vehicle *and* its invoice. Nothing
  /// reaches the Facturen tab, and no invoice number is used.
  Future<void> _confirmDelete(Vehicle vehicle) async {
    final confirmed = await _confirm(
      title: vehicle.isProduct ? 'Product verwijderen' : 'Voertuig verwijderen',
      message:
          '${vehicle.reference} en de bijbehorende factuur definitief '
          'verwijderen? Dit kan niet ongedaan worden gemaakt.',
      action: 'Verwijderen',
      destructive: true,
    );
    if (confirmed != true || !mounted) return;

    final invoiceProvider = context.read<InvoiceProvider>();
    final vehicleProvider = context.read<VehicleProvider>();

    // Delete the vehicle last: if the invoice delete fails, the vehicle is
    // still there to reach it by.
    final messenger = ScaffoldMessenger.of(context);
    final overlay = Overlay.of(context, rootOverlay: true);
    final invoice = _invoiceFor(invoiceProvider.allInvoices, vehicle);
    final restocked = invoice == null
        ? const <String, double>{}
        : await invoiceProvider.deleteInvoice(invoice.id);
    await vehicleProvider.deleteVehicle(vehicle.id);
    showRestockSnack(
      overlay,
      messenger,
      restocked,
      onUndo: () => invoiceProvider.undoRestock(restocked),
      prefix: '${vehicle.reference} is verwijderd',
    );
  }

  Future<bool?> _confirm({
    required String title,
    required String message,
    required String action,
    bool destructive = false,
  }) {
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuleren'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: destructive
                ? TextButton.styleFrom(foregroundColor: AppTheme.error)
                : null,
            child: Text(action),
          ),
        ],
      ),
    );
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }
}

// ── Card ─────────────────────────────────────────────────────────────────────

class _VehicleCard extends StatelessWidget {
  final Vehicle vehicle;

  /// The vehicle's invoice, or null when it no longer exists.
  final Invoice? invoice;
  final VoidCallback onTap;
  final VoidCallback onShare;
  final VoidCallback onFinish;
  final VoidCallback onFinishAndShare;
  final VoidCallback onDelete;

  const _VehicleCard({
    required this.vehicle,
    required this.invoice,
    required this.onTap,
    required this.onShare,
    required this.onFinish,
    required this.onFinishAndShare,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final inv = invoice;
    final itemCount = inv?.items.length ?? 0;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: AppTheme.primary.withAlpha(26),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  vehicle.isProduct ? iconFor(vehicle.icon) : Icons.moped,
                  color: AppTheme.primary,
                  size: 22,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            // The name is optional; without one the number is
                            // all we have to identify the owner by.
                            vehicle.name.isNotEmpty
                                ? vehicle.name
                                : PhonePairFormatter.format(vehicle.phone),
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (vehicle.isProduct)
                          Flexible(
                            child: _ProductTypeBadge(vehicle.productType),
                          )
                        else
                          _PlateBadge(
                            plate: vehicle.plate,
                            color: vehicle.plateColor,
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      inv == null
                          ? 'Factuur verwijderd — tik om opnieuw te beginnen'
                          : '${inv.numberLabel} · $itemCount '
                                '${itemCount == 1 ? 'product' : 'producten'} · '
                                '${formatMoney(inv.totaalInclBtw, currency: inv.currency)}',
                      style: const TextStyle(
                        color: AppTheme.textSecondary,
                        fontSize: 13,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                icon: const Icon(
                  Icons.more_vert,
                  color: AppTheme.textSecondary,
                ),
                onSelected: (value) {
                  if (value == 'share') onShare();
                  if (value == 'finish') onFinish();
                  if (value == 'finish_share') onFinishAndShare();
                  if (value == 'delete') onDelete();
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'share', child: Text('Concept delen')),
                  PopupMenuItem(value: 'finish', child: Text('Afronden')),
                  PopupMenuItem(
                    value: 'finish_share',
                    child: Text('Afronden en delen'),
                  ),
                  PopupMenuItem(
                    value: 'delete',
                    child: Text(
                      'Verwijderen',
                      style: TextStyle(color: AppTheme.error),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Licence plate, styled after a Dutch number plate — yellow for a bromfiets,
/// blue (with white lettering) for a snorfiets.
class _PlateBadge extends StatelessWidget {
  final String plate;
  final PlateColor color;
  const _PlateBadge({required this.plate, this.color = PlateColor.yellow});

  static const _yellow = Color(0xFFFFD700);
  static const _blue = Color(0xFF1D4FD8);
  static const _dark = Color(0xFF1E293B);

  @override
  Widget build(BuildContext context) {
    final isBlue = color == PlateColor.blue;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: isBlue ? _blue : _yellow,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: _dark),
      ),
      child: Text(
        plate,
        style: TextStyle(
          color: isBlue ? Colors.white : _dark,
          fontWeight: FontWeight.w800,
          fontSize: 12,
          letterSpacing: 1,
        ),
      ),
    );
  }
}

/// Product type, as a neutral tag where a vehicle shows its plate.
class _ProductTypeBadge extends StatelessWidget {
  final String productType;
  const _ProductTypeBadge(this.productType);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: AppTheme.primary.withAlpha(20),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: AppTheme.primary.withAlpha(90)),
      ),
      child: Text(
        productType,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          color: AppTheme.primary,
          fontWeight: FontWeight.w700,
          fontSize: 12,
        ),
      ),
    );
  }
}

// ── Form ─────────────────────────────────────────────────────────────────────

class _VehicleFormResult {
  final String phone;
  final String name;
  final String plate;
  final PlateColor plateColor;
  final String kmstand;
  final String productType;
  final String frameNumber;
  final RecordIcon icon;
  const _VehicleFormResult(
    this.phone,
    this.name,
    this.plate,
    this.plateColor,
    this.kmstand,
    this.productType,
    this.frameNumber,
    this.icon,
  );
}

class _VehicleFormSheet extends StatefulWidget {
  final Vehicle? vehicle;
  final VehicleKind kind;
  const _VehicleFormSheet({this.vehicle, this.kind = VehicleKind.vehicle});

  @override
  State<_VehicleFormSheet> createState() => _VehicleFormSheetState();
}

class _VehicleFormSheetState extends State<_VehicleFormSheet> {
  final _formKey = GlobalKey<FormState>();
  final _phone = TextEditingController();
  final _plate = TextEditingController();
  final _kmstand = TextEditingController();
  final _name = TextEditingController();
  final _productType = TextEditingController();
  final _frameNumber = TextEditingController();
  PlateColor _plateColor = PlateColor.yellow;
  RecordIcon _icon = RecordIcon.bike;

  // Enter walks the fields in order and submits from the last one.
  final _plateFocus = FocusNode();
  final _kmstandFocus = FocusNode();
  final _nameFocus = FocusNode();
  final _frameNumberFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    final v = widget.vehicle;
    if (v != null) {
      _phone.text = PhonePairFormatter.format(v.phone);
      _plate.text = v.plate;
      _plateColor = v.plateColor;
      _kmstand.text = v.kmstand;
      _name.text = v.name;
      _productType.text = v.productType;
      _frameNumber.text = v.frameNumber;
      _icon = v.icon;
    }
  }

  @override
  void dispose() {
    _phone.dispose();
    _plate.dispose();
    _kmstand.dispose();
    _name.dispose();
    _productType.dispose();
    _frameNumber.dispose();
    _plateFocus.dispose();
    _kmstandFocus.dispose();
    _nameFocus.dispose();
    _frameNumberFocus.dispose();
    super.dispose();
  }

  bool get _isProduct => widget.kind == VehicleKind.product;

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.pop(
      context,
      _VehicleFormResult(
        // The grouping spaces are for reading only — strip them before saving.
        _phone.text.replaceAll(' ', '').trim(),
        _name.text.trim(),
        _isProduct ? '' : _plate.text.trim().toUpperCase(),
        _plateColor,
        _isProduct ? '' : _kmstand.text.trim(),
        _isProduct ? _productType.text.trim() : '',
        _isProduct ? _frameNumber.text.trim().toUpperCase() : '',
        _icon,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.vehicle != null;
    final noun = _isProduct ? 'Product' : 'Voertuig';
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              isEdit ? '$noun bewerken' : '$noun toevoegen',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            if (!isEdit) ...[
              const SizedBox(height: 4),
              Text(
                'Er wordt meteen een factuur voor dit '
                '${_isProduct ? 'product' : 'voertuig'} aangemaakt.',
                style: const TextStyle(
                  color: AppTheme.textSecondary,
                  fontSize: 13,
                ),
              ),
            ],
            if (_isProduct) ...[
              const SizedBox(height: 16),
              _IconPicker(
                selected: _icon,
                onChanged: (i) => setState(() => _icon = i),
              ),
            ],
            const SizedBox(height: 16),
            TextFormField(
              controller: _phone,
              autofocus: !isEdit,
              keyboardType: TextInputType.phone,
              textInputAction: TextInputAction.next,
              inputFormatters: const [PhonePairFormatter()],
              decoration: const InputDecoration(
                labelText: 'Telefoonnummer',
                hintText: '06 12 34 56 78',
                prefixIcon: Icon(Icons.phone_outlined),
              ),
              validator: (v) {
                if (v == null || v.trim().isEmpty) {
                  return 'Vul een telefoonnummer in';
                }
                // Same check the WhatsApp send does, so a number that would
                // fail there is rejected while it can still be corrected.
                return WhatsappService.normalizePhone(v) == null
                    ? 'Geen geldig telefoonnummer'
                    : null;
              },
              onFieldSubmitted: (_) => _plateFocus.requestFocus(),
            ),
            const SizedBox(height: 12),
            if (_isProduct) ...[
              TextFormField(
                controller: _productType,
                focusNode: _plateFocus,
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(
                  labelText: 'Product type',
                  hintText: 'Model, Framenummer',
                  prefixIcon: Icon(iconFor(_icon)),
                ),
                validator: (v) => (v == null || v.trim().isEmpty)
                    ? 'Vul een product type in'
                    : null,
                onFieldSubmitted: (_) => _frameNumberFocus.requestFocus(),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _frameNumber,
                focusNode: _frameNumberFocus,
                textCapitalization: TextCapitalization.characters,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'Framenummer (optioneel)',
                  prefixIcon: Icon(Icons.qr_code_outlined),
                ),
                onFieldSubmitted: (_) => _nameFocus.requestFocus(),
              ),
            ] else ...[
              Row(
                // The colour belongs to the plate, so it sits beside it. The
                // field keeps whatever width is left over.
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _plate,
                      focusNode: _plateFocus,
                      textCapitalization: TextCapitalization.characters,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: 'Kenteken',
                        prefixIcon: Icon(Icons.confirmation_number_outlined),
                      ),
                      validator: (v) => (v == null || v.trim().isEmpty)
                          ? 'Vul een kenteken in'
                          : null,
                      onFieldSubmitted: (_) => _kmstandFocus.requestFocus(),
                    ),
                  ),
                  const SizedBox(width: 10),
                  _PlateColorPicker(
                    selected: _plateColor,
                    onChanged: (c) => setState(() => _plateColor = c),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _kmstand,
                focusNode: _kmstandFocus,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'KM stand (optioneel)',
                  prefixIcon: Icon(Icons.speed_outlined),
                ),
                onFieldSubmitted: (_) => _nameFocus.requestFocus(),
              ),
            ],
            const SizedBox(height: 12),
            TextFormField(
              controller: _name,
              focusNode: _nameFocus,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.done,
              decoration: const InputDecoration(
                labelText: 'Naam eigenaar (optioneel)',
                prefixIcon: Icon(Icons.person_outline),
              ),
              onFieldSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _submit,
                child: Text(isEdit ? 'Opslaan' : 'Toevoegen'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The icons a record on the Overig page can carry.
IconData iconFor(RecordIcon icon) => switch (icon) {
  RecordIcon.bike => Icons.pedal_bike,
  RecordIcon.scooter => Icons.moped,
  RecordIcon.car => Icons.directions_car,
  RecordIcon.wrench => Icons.build,
};

/// A row of the four icons; the picked one is filled in.
class _IconPicker extends StatelessWidget {
  final RecordIcon selected;
  final ValueChanged<RecordIcon> onChanged;

  const _IconPicker({required this.selected, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (final icon in RecordIcon.values) ...[
          if (icon != RecordIcon.values.first) const SizedBox(width: 8),
          Expanded(child: _tile(context, icon)),
        ],
      ],
    );
  }

  Widget _tile(BuildContext context, RecordIcon icon) {
    final isSelected = icon == selected;
    return Tooltip(
      message: icon.label,
      child: InkWell(
        onTap: () => onChanged(icon),
        borderRadius: BorderRadius.circular(10),
        child: Container(
          height: 52,
          decoration: BoxDecoration(
            color: isSelected
                ? AppTheme.primary.withAlpha(26)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isSelected ? AppTheme.primary : AppTheme.borderOf(context),
              width: isSelected ? 2 : 1,
            ),
          ),
          child: Icon(
            iconFor(icon),
            color: isSelected ? AppTheme.primary : AppTheme.textSecondary,
          ),
        ),
      ),
    );
  }
}

/// Yellow / blue plate choice, as two swatches sized to sit beside the
/// Kenteken field rather than under it.
class _PlateColorPicker extends StatelessWidget {
  final PlateColor selected;
  final ValueChanged<PlateColor> onChanged;

  const _PlateColorPicker({required this.selected, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final color in PlateColor.values) ...[
          if (color != PlateColor.values.first) const SizedBox(width: 6),
          _swatch(context, color),
        ],
      ],
    );
  }

  Widget _swatch(BuildContext context, PlateColor color) {
    final isSelected = color == selected;
    final isBlue = color == PlateColor.blue;
    return Tooltip(
      message: color.label,
      child: InkWell(
        onTap: () => onChanged(color),
        borderRadius: BorderRadius.circular(8),
        child: Container(
          width: 44,
          height: 52,
          decoration: BoxDecoration(
            color: isBlue ? const Color(0xFF1D4FD8) : const Color(0xFFFFD700),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: isSelected ? AppTheme.primary : AppTheme.borderOf(context),
              width: isSelected ? 2.5 : 1,
            ),
          ),
          child: isSelected
              ? Icon(
                  Icons.check,
                  size: 20,
                  color: isBlue ? Colors.white : const Color(0xFF1E293B),
                )
              : null,
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  final VehicleKind kind;
  const _EmptyState({required this.kind});

  @override
  Widget build(BuildContext context) {
    final isProduct = kind == VehicleKind.product;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              isProduct ? Icons.category_outlined : Icons.moped_outlined,
              size: 64,
              color: AppTheme.borderOf(context),
            ),
            const SizedBox(height: 16),
            Text(
              isProduct
                  ? 'Geen producten in de werkplaats'
                  : 'Geen voertuigen in de werkplaats',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Text(
              isProduct
                  ? 'Tik op "Toevoegen" om iets '
                        'met een lopende factuur bij te houden'
                  : 'Tik op "Voertuig toevoegen" om een voertuig '
                        'met een lopende factuur bij te houden',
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
