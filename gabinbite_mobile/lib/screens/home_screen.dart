import 'package:flutter/material.dart';

import '../api/api_client.dart';
import 'batches_screen.dart';
import 'dashboard_screen.dart';
import 'delivery_route_screen.dart';
import 'kas_screen.dart';
import 'laporan_screen.dart';
import 'login_screen.dart';
import 'master_data_screen.dart';
import 'modal_screen.dart';
import 'produksi_screen.dart';
import 'purchases_screen.dart';
import 'receivables_payables_screen.dart';
import 'sales_screen.dart';
import 'split_bill_screen.dart';

/// Item menu (ala sidebar web).
class _Menu {
  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
  final Widget Function() builder;
  const _Menu(this.title, this.subtitle, this.icon, this.color, this.builder);
}

/// Home dgn bottom nav 4 tab: Beranda (menu semua modul), Rute, Produksi,
/// Profil - meniru struktur sidebar web (Ruang Utama, Bos Besar, Data Dapur,
/// Jual-Jualan, Duit & Dompet, Belanja, Bikin Gabin, Laporan Cuan).
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _tab = 0;
  String _nama = '';
  String _role = '';

  @override
  void initState() {
    super.initState();
    _muatProfil();
  }

  Future<void> _muatProfil() async {
    try {
      final res = await ApiClient.instance.dio.get('/api/v1/auth/me');
      final user = res.data['user'] as Map?;
      if (mounted && user != null) {
        setState(() {
          _nama = (user['name'] ?? '') as String;
          _role = (user['role'] ?? '') as String;
        });
      }
    } catch (_) {}
  }

  Future<void> _logout() async {
    await ApiClient.instance.logout();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (_) => false,
    );
  }

  List<_Menu> _menus() {
    return [
      _Menu('Dashboard', 'Ringkasan cuan & stok kritis', Icons.dashboard_outlined, Ui2.primary,
          () => const DashboardScreen()),
      _Menu('Penjualan (PO)', 'Pesanan & penyerahan', Icons.receipt_long_outlined, Ui2.orange,
          () => const SalesScreen()),
      _Menu('Pembelian Bahan', 'Belanja & patungan', Icons.shopping_cart_outlined, Ui2.blue,
          () => const PurchasesScreen()),
      _Menu('Batch Pre-Order', 'Kelola batch buka/tutup', Icons.inventory_2_outlined, Ui2.purple,
          () => const BatchesScreen()),
      _Menu('Produksi', 'Kebutuhan produksi per batch', Icons.soup_kitchen_outlined, Ui2.brown,
          () => const ProduksiScreen()),
      _Menu('Rute Pengantaran', 'Peta & navigasi antar pelanggan', Icons.route_outlined, Ui2.teal,
          () => const DeliveryRouteScreen()),
      _Menu('Kas', 'Arus kas & penyesuaian', Icons.account_balance_wallet_outlined, Ui2.green,
          () => const KasScreen()),
      _Menu('Modal', 'Injeksi modal usaha', Icons.savings_outlined, Ui2.indigo,
          () => const ModalScreen()),
      _Menu('Patungan Partner', 'Saldo, tunggakan & transfer', Icons.handshake_outlined, Ui2.pink,
          () => const SplitBillScreen()),
      _Menu('Piutang & Hutang', 'Cicilan pelanggan & pemasok', Icons.swap_horiz_outlined, Ui2.cyan,
          () => const ReceivablesPayablesScreen()),
      _Menu('Data Dapur', 'Bahan, produk, pemasok, pelanggan', Icons.kitchen_outlined, Ui2.brown,
          () => const MasterDataScreen()),
      _Menu('Laporan Cuan', 'Arus kas, laba rugi, neraca', Icons.assessment_outlined, Ui2.deepPurple,
          () => const LaporanScreen()),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final halaman = [
      _BerandaTab(nama: _nama, role: _role, menus: _menus(), onLogout: _logout),
      const DeliveryRouteScreen(),
      const ProduksiScreen(),
      _ProfilTab(nama: _nama, role: _role, onLogout: _logout),
    ];
    return Scaffold(
      body: IndexedStack(index: _tab, children: halaman),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        height: 68,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: 'Beranda',
          ),
          NavigationDestination(
            icon: Icon(Icons.route_outlined),
            selectedIcon: Icon(Icons.route),
            label: 'Rute',
          ),
          NavigationDestination(
            icon: Icon(Icons.soup_kitchen_outlined),
            selectedIcon: Icon(Icons.soup_kitchen),
            label: 'Produksi',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person),
            label: 'Profil',
          ),
        ],
      ),
    );
  }
}

/// Alias warna (hindari konflik import dgn Ui di widget bersama).
class Ui2 {
  static const Color ink2 = Color(0xFF23150F);
  static const Color primary = Color(0xFF7C3AED);
  static const Color orange = Color(0xFFF59E0B);
  static const Color blue = Color(0xFF3B82F6);
  static const Color purple = Color(0xFF8B5CF6);
  static const Color brown = Color(0xFF92400E);
  static const Color teal = Color(0xFF0D9488);
  static const Color green = Color(0xFF16A34A);
  static const Color indigo = Color(0xFF4F46E5);
  static const Color pink = Color(0xFFDB2777);
  static const Color cyan = Color(0xFF0891B2);
  static const Color deepPurple = Color(0xFF6D28D9);
}

/// Tab Beranda: greeting + grid semua modul.
class _BerandaTab extends StatelessWidget {
  final String nama;
  final String role;
  final List<_Menu> menus;
  final Future<void> Function() onLogout;

  const _BerandaTab({required this.nama, required this.role, required this.menus, required this.onLogout});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Halo, ${nama.isEmpty ? 'Pengguna' : nama.split(' ').first} 👋',
                      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: Ui2.ink2),
                    ),
                    Text(
                      'Semua modul GabinBite dalam genggaman',
                      style: TextStyle(fontSize: 12, color: Colors.black.withValues(alpha: 0.55)),
                    ),
                  ],
                ),
              ),
              if (role.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: Ui2.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    role.toUpperCase(),
                    style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Ui2.primary),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          ..._grup(context, 'Ruang Utama', menus),
        ],
      ),
    );
  }

  List<Widget> _grup(BuildContext context, String judul, List<_Menu> semua) {
    final list = <Widget>[];
    void grup(String namaGrup, List<_Menu> pilih) {
      if (pilih.isEmpty) return;
      list
        ..add(Padding(
          padding: const EdgeInsets.fromLTRB(2, 8, 2, 8),
          child: Text(
            namaGrup,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Ui2.ink2),
          ),
        ))
        ..add(Card(
          child: Column(
            children: pilih
                .map((m) => ListTile(
                      leading: Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: m.color.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(m.icon, size: 20, color: m.color),
                      ),
                      title: Text(m.title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                      subtitle: Text(m.subtitle, style: const TextStyle(fontSize: 10)),
                      trailing: const Icon(Icons.chevron_right, size: 18),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => m.builder()),
                      ),
                    ))
                .toList(),
          ),
        ))
        ..add(const SizedBox(height: 4));
    }

    // Grup modul ala sidebar web
    grup('Ruang Utama', semua.where((m) => ['Dashboard', 'Rute Pengantaran'].contains(m.title)).toList());
    grup('Jual-Belanja', semua.where((m) => ['Penjualan (PO)', 'Pembelian Bahan', 'Batch Pre-Order', 'Produksi'].contains(m.title)).toList());
    grup('Duit & Dompet', semua.where((m) => ['Kas', 'Modal', 'Patungan Partner', 'Piutang & Hutang'].contains(m.title)).toList());
    grup('Data Dapur', semua.where((m) => m.title == 'Data Dapur').toList());
    grup('Laporan Cuan', semua.where((m) => m.title == 'Laporan Cuan').toList());
    return list;
  }
}

class _ProfilTab extends StatelessWidget {
  final String nama;
  final String role;
  final Future<void> Function() onLogout;
  const _ProfilTab({required this.nama, required this.role, required this.onLogout});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 26,
                    backgroundColor: const Color(0xFF7C3AED).withValues(alpha: 0.12),
                    child: Text(
                      nama.isNotEmpty ? nama[0].toUpperCase() : '?',
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF7C3AED),
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          nama.isEmpty ? 'Pengguna' : nama,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF23150F),
                          ),
                        ),
                        if (role.isNotEmpty)
                          Text(
                            'Role: $role',
                            style: TextStyle(fontSize: 11, color: Colors.black.withValues(alpha: 0.5)),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: ListTile(
              leading: const Icon(Icons.logout, color: Colors.red),
              title: const Text('Keluar'),
              onTap: () => showDialog(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Keluar?'),
                  content: const Text('Token login akan dihapus dari perangkat.'),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Batal'),
                    ),
                    FilledButton(
                      onPressed: () {
                        Navigator.pop(ctx);
                        onLogout();
                      },
                      child: const Text('Keluar'),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          const Center(
            child: Text(
              'GabinBite Mobile v2.0 - semua modul',
              style: TextStyle(fontSize: 11, color: Colors.black38),
            ),
          ),
        ],
      ),
    );
  }
}
