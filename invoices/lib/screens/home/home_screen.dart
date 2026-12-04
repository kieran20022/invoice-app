import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/business_provider.dart';
import '../../config/theme.dart';
import '../invoices/invoice_history_screen.dart';
import '../invoices/create_invoice_screen.dart';
import '../inventory/inventory_screen.dart';
import '../products/products_screen.dart';
import '../vehicles/vehicles_screen.dart';
import '../business/business_info_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _currentIndex = 0;

  /// The page title under the business name, one per tab.
  static const _titles = [
    'Facturen',
    'Voertuigen',
    'Producten',
    'Voorraad',
    'Instellingen',
  ];

  final List<Widget> _screens = const [
    InvoiceHistoryScreen(),
    VehiclesScreen(),
    ProductsScreen(),
    InventoryScreen(),
    BusinessInfoScreen(isFirstTime: false),
  ];

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final business = context.watch<BusinessProvider>();

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 60,
        title: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: AppTheme.primary,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.receipt_long,
                color: Colors.white,
                size: 20,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    business.businessInfo?.name.isNotEmpty == true
                        ? business.businessInfo!.name
                        : 'Facturatie App',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.primary,
                      letterSpacing: 0.3,
                    ),
                  ),
                  _SlidingTitle(
                    title: _titles[_currentIndex],
                    index: _currentIndex,
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          if (auth.user?.photoURL != null)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: GestureDetector(
                onTap: _showProfileMenu,
                child: CircleAvatar(
                  radius: 18,
                  backgroundImage: NetworkImage(auth.user!.photoURL!),
                ),
              ),
            )
          else
            IconButton(
              icon: const Icon(Icons.account_circle_outlined),
              onPressed: _showProfileMenu,
            ),
        ],
      ),
      body: IndexedStack(index: _currentIndex, children: _screens),
      // The buttons belong to the Facturen tab and should be gone the instant
      // another tab is picked. Scaffold runs a 200ms transition whenever this
      // slot goes from a child to null, leaving them on screen after the tab
      // has already changed, so the slot always holds the same keyed child and
      // empties itself instead — an unchanged key skips the transition.
      floatingActionButton: KeyedSubtree(
        key: const ValueKey('home_fabs'),
        child: _currentIndex == 0
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  FloatingActionButton(
                    heroTag: 'home_new_quote',
                    tooltip: 'Offerte maken',
                    onPressed: () => _openCreateInvoice(isQuote: true),
                    backgroundColor: AppTheme.surf(context),
                    foregroundColor: AppTheme.primary,
                    elevation: 2,
                    shape: CircleBorder(
                      side: BorderSide(color: AppTheme.borderOf(context)),
                    ),
                    child: const Icon(Icons.request_quote_outlined),
                  ),
                  const SizedBox(width: 12),
                  FloatingActionButton(
                    heroTag: 'home_new_invoice',
                    tooltip: 'Nieuwe factuur',
                    onPressed: _openCreateInvoice,
                    shape: const CircleBorder(),
                    child: const Icon(Icons.add, size: 28),
                  ),
                ],
              )
            : const SizedBox.shrink(),
      ),
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: AppTheme.borderOf(context))),
        ),
        child: _SlidingNavBar(
          selectedIndex: _currentIndex,
          onSelected: (i) => setState(() => _currentIndex = i),
          destinations: const [
            (Icons.receipt_long_outlined, Icons.receipt_long, 'Facturen'),
            (Icons.moped_outlined, Icons.moped, 'Voertuigen'),
            (Icons.inventory_2_outlined, Icons.inventory_2, 'Producten'),
            (Icons.warehouse_outlined, Icons.warehouse, 'Voorraad'),
            (Icons.settings_outlined, Icons.settings, 'Instellingen'),
          ],
        ),
      ),
    );
  }

  void _openCreateInvoice({bool isQuote = false}) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => CreateInvoiceScreen(isQuote: isQuote)),
    );
  }

  void _showProfileMenu() {
    final auth = context.read<AuthProvider>();
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (auth.user?.photoURL != null)
                CircleAvatar(
                  radius: 32,
                  backgroundImage: NetworkImage(auth.user!.photoURL!),
                ),
              const SizedBox(height: 12),
              Text(
                auth.user?.displayName ?? 'Gebruiker',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                auth.user?.email ?? '',
                style: const TextStyle(color: AppTheme.textSecondary),
              ),
              const SizedBox(height: 20),
              const Divider(),
              ListTile(
                leading: const Icon(Icons.logout, color: AppTheme.error),
                title: const Text(
                  'Uitloggen',
                  style: TextStyle(color: AppTheme.error),
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  auth.signOut();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The bottom navigation, looking like Material 3's [NavigationBar] but with
/// its highlight sliding from the old tab to the new one: the stock bar only
/// fades the highlight in place.
///
/// The highlight sits on a layer of its own, laid out like a destination (a
/// 64×32 pill over a hidden label of the same style), so it lines up with the
/// icons without measuring them.
class _SlidingNavBar extends StatelessWidget {
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  /// Icon, selected icon and label per destination.
  final List<(IconData, IconData, String)> destinations;

  const _SlidingNavBar({
    required this.selectedIndex,
    required this.onSelected,
    required this.destinations,
  });

  static const _duration = Duration(milliseconds: 280);
  static const _curve = Curves.easeOutCubic;

  @override
  Widget build(BuildContext context) {
    final dark = AppTheme.isDark(context);
    final active = dark ? Colors.white : AppTheme.primary;
    final muted = AppTheme.onSurfaceVariant(context);
    final n = destinations.length;

    TextStyle labelStyle(bool selected) => TextStyle(
      fontSize: 12,
      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
      color: selected ? active : muted,
    );

    Widget slot({required Widget top, required Widget label}) => Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        SizedBox(width: 64, height: 32, child: top),
        const SizedBox(height: 4),
        label,
      ],
    );

    return Material(
      color: AppTheme.surf(context),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 68,
          child: Stack(
            children: [
              // The highlight, one destination wide, sliding between them.
              Positioned.fill(
                child: AnimatedAlign(
                  duration: _duration,
                  curve: _curve,
                  alignment: Alignment(
                    n == 1 ? 0 : -1 + 2 * selectedIndex / (n - 1),
                    0,
                  ),
                  child: FractionallySizedBox(
                    widthFactor: 1 / n,
                    heightFactor: 1,
                    child: slot(
                      top: DecoratedBox(
                        decoration: ShapeDecoration(
                          color: AppTheme.primary.withAlpha(dark ? 60 : 28),
                          shape: const StadiumBorder(),
                        ),
                      ),
                      label: Visibility(
                        visible: false,
                        maintainSize: true,
                        maintainAnimation: true,
                        maintainState: true,
                        child: Text('X', style: labelStyle(true)),
                      ),
                    ),
                  ),
                ),
              ),
              Positioned.fill(
                child: Row(
                  children: [
                    for (var i = 0; i < n; i++)
                      Expanded(
                        child: Semantics(
                          button: true,
                          selected: i == selectedIndex,
                          child: InkWell(
                            onTap: () => onSelected(i),
                            splashColor: Colors.transparent,
                            highlightColor: Colors.transparent,
                            child: slot(
                              top: Icon(
                                i == selectedIndex
                                    ? destinations[i].$2
                                    : destinations[i].$1,
                                size: 24,
                                color: i == selectedIndex ? active : muted,
                              ),
                              label: AnimatedDefaultTextStyle(
                                duration: _duration,
                                style: labelStyle(i == selectedIndex),
                                child: Text(
                                  destinations[i].$3,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The tab's title under the business name. On a tab switch the new title
/// slides in from the side of the tab it came from — from the right when
/// moving right along the bar — while the old one slides out the other way.
class _SlidingTitle extends StatefulWidget {
  final String title;
  final int index;

  const _SlidingTitle({required this.title, required this.index});

  @override
  State<_SlidingTitle> createState() => _SlidingTitleState();
}

class _SlidingTitleState extends State<_SlidingTitle> {
  /// +1 when the new tab lies to the right of the old one, -1 to the left.
  double _direction = 1;

  @override
  void didUpdateWidget(_SlidingTitle old) {
    super.didUpdateWidget(old);
    if (old.index != widget.index) {
      _direction = widget.index > old.index ? 1 : -1;
    }
  }

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 260),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        // Both titles share the left edge while they pass each other.
        layoutBuilder: (current, previous) => Stack(
          alignment: Alignment.centerLeft,
          children: [...previous, ?current],
        ),
        transitionBuilder: (child, animation) {
          // The incoming title runs the animation forwards, the outgoing one
          // in reverse, so one offset serves both: in from +dir, out to -dir.
          final incoming = child.key == ValueKey(widget.index);
          final dir = _direction;
          final offset = Tween<Offset>(
            begin: Offset(incoming ? 0.6 * dir : -0.6 * dir, 0),
            end: Offset.zero,
          ).animate(animation);
          return FadeTransition(
            opacity: animation,
            child: SlideTransition(position: offset, child: child),
          );
        },
        child: Text(
          widget.title,
          key: ValueKey(widget.index),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 20,
            height: 1.15,
          ),
        ),
      ),
    );
  }
}
