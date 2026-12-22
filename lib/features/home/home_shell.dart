import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:warungku/features/screens/product_list_screen.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/app_links.dart';
import '../dashboard/screens/dashboard_screen.dart';
import '../debts/screens/debts_screen.dart';
import 'models/assistant_chat_message.dart';
import '../pos/screens/pos_screen.dart';
import '../store/screens/store_members_screen.dart';
import '../store/screens/store_settings_screen.dart';
import '../store/models/store_access.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.access});

  final StoreAccess access;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  // Default ke tab 0 (Beranda Laba Bersih) agar laporan harian langsung terlihat
  int _currentIndex = 0;
  int _dataSyncVersion = 0;
  final List<AssistantChatMessage> _assistantMessages = [];
  late StoreAccess _access;

  @override
  void initState() {
    super.initState();
    _access = widget.access;
  }

  @override
  Widget build(BuildContext context) {
    final access = _access;
    final pages = <Widget>[
      DashboardScreen(
        key: ValueKey('dashboard_$_dataSyncVersion'),
        assistantMessages: _assistantMessages,
        onOrderExecuted: () {
          setState(() => _dataSyncVersion++);
        },
      ),
      PosScreen(
        onCheckoutSuccess: () {
          setState(() => _dataSyncVersion++);
        },
        onDigitalSaleSuccess: () {
          setState(() => _dataSyncVersion++);
        },
      ),
      ProductListScreen(
        key: ValueKey('inventory_$_dataSyncVersion'),
      ),
      DebtsScreen(
        key: ValueKey('debts_$_dataSyncVersion'),
      ),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: Image.asset(
                'assets/logo_warung.jpg',
                width: 28,
                height: 28,
                fit: BoxFit.cover,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                access.storeName,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Profil Warung',
            icon: const Icon(Icons.storefront_sharp, color: AppColors.ink),
            onPressed: () async {
              final updated = await Navigator.of(context).push<StoreAccess>(
                MaterialPageRoute<StoreAccess>(
                  builder: (_) => StoreSettingsScreen(access: access),
                ),
              );
              if (updated != null && mounted) {
                setState(() => _access = updated);
              }
            },
          ),
          if (access.isOwner)
            IconButton(
              tooltip: 'Anggota Warung',
              icon: const Icon(Icons.people_alt_sharp, color: AppColors.ink),
              onPressed: () {
                Navigator.of(context).push<void>(
                  MaterialPageRoute<void>(
                    builder: (_) => StoreMembersScreen(access: access),
                  ),
                );
              },
            ),
          if (kIsWeb)
            IconButton(
              tooltip: 'Unduh Aplikasi Android',
              icon: const Icon(Icons.download_sharp, color: AppColors.ink),
              onPressed: AppLinks.openLatestApkRelease,
            ),
          IconButton(
            tooltip: 'Keluar Akun',
            icon: const Icon(Icons.logout_sharp, color: AppColors.ink),
            onPressed: () async {
              await Supabase.instance.client.auth.signOut();
            },
          ),
        ],
      ),
      body: IndexedStack(
        index: _currentIndex,
        children: pages,
      ),
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          color: AppColors.surface,
          border: Border(
            top: BorderSide(color: AppColors.ink, width: 1.5),
          ),
        ),
        child: SafeArea(
          child: SizedBox(
            height: 60,
            child: Row(
              children: [
                _NavTab(
                  index: '01',
                  label: 'BERANDA',
                  selected: _currentIndex == 0,
                  onTap: () => setState(() => _currentIndex = 0),
                ),
                const VerticalDivider(width: 1, color: AppColors.rule),
                _NavTab(
                  index: '02',
                  label: 'KASIR',
                  selected: _currentIndex == 1,
                  onTap: () => setState(() => _currentIndex = 1),
                ),
                const VerticalDivider(width: 1, color: AppColors.rule),
                _NavTab(
                  index: '03',
                  label: 'STOK',
                  selected: _currentIndex == 2,
                  onTap: () => setState(() => _currentIndex = 2),
                ),
                const VerticalDivider(width: 1, color: AppColors.rule),
                _NavTab(
                  index: '04',
                  label: 'KASBON',
                  selected: _currentIndex == 3,
                  onTap: () => setState(() => _currentIndex = 3),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NavTab extends StatelessWidget {
  final String index;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _NavTab({
    required this.index,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        child: Container(
          color: selected ? AppColors.ink : AppColors.surface,
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                index,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.2,
                  color:
                      selected ? AppColors.signalRed : AppColors.inkSecondary,
                  fontFeatures: AppTheme.tabularFigures,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.8,
                  color: selected ? AppColors.surface : AppColors.ink,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
