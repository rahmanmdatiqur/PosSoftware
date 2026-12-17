import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../services/api_service.dart';
import '../services/pdf_report_service.dart';
import 'barcode_scanner_screen.dart';
import 'login_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  String _currentMenu = 'dashboard';

  Map<String, dynamic>? _dashboard;
  Map<String, dynamic>? _company;
  List<dynamic> _categories = [];
  List<dynamic> _products = [];
  List<dynamic> _customers = [];
  List<dynamic> _suppliers = [];
  List<dynamic> _sales = [];
  List<dynamic> _purchases = [];
  List<dynamic> _units = [];
  List<dynamic> _users = [];
  List<dynamic> _roles = [];
  bool _loading = true;

  // Sale / Barcode Terminal State
  int? _editingSaleId;
  int? _selectedCategoryId;
  String _searchQuery = '';
  final _posSearchCtrl = TextEditingController();
  final List<Map<String, dynamic>> _cart = [];
  int _selectedCustomerId = 1;
  String _paymentMethod = 'Cash';
  final _paidCtrl = TextEditingController();
  final _extraDiscCtrl = TextEditingController(text: '0');

  // Purchase Entry State
  int? _editingPurchaseId;
  final List<Map<String, dynamic>> _purchaseCart = [];
  int _selectedSupplierId = 1;
  String _purSearchQuery = '';
  final _purDiscCtrl = TextEditingController(text: '0');
  final _purPaidCtrl = TextEditingController(text: '0');
  final _purNotesCtrl = TextEditingController();

  // Reports & Stock State
  bool _lowStockOnly = false;
  DateTime _reportStart = DateTime.now().subtract(const Duration(days: 30));
  DateTime _reportEnd = DateTime.now();
  Map<String, dynamic>? _salesReport;
  Map<String, dynamic>? _purchaseReport;
  int? _reportCategoryId;
  String _baseUrl = ApiService.defaultBaseUrl;
  int? _permRoleId;
  List<dynamic> _permRows = [];
  bool _permLoading = false;
  String _dashPeriod = 'this_year';

  @override
  void initState() {
    super.initState();
    _initFast();
  }

  void _applyBootstrap(Map<String, dynamic> data) {
    _dashboard = data['Dashboard'] as Map<String, dynamic>?;
    _company = data['Company'] as Map<String, dynamic>?;
    _categories = (data['Categories'] as List<dynamic>?) ?? [];
    _products = (data['Products'] as List<dynamic>?) ?? [];
    _customers = (data['Customers'] as List<dynamic>?) ?? [];
    _suppliers = (data['Suppliers'] as List<dynamic>?) ?? [];
    _sales = (data['Sales'] as List<dynamic>?) ?? [];
    _purchases = (data['Purchases'] as List<dynamic>?) ?? [];
    _units = (data['Units'] as List<dynamic>?) ?? [];
    _users = (data['Users'] as List<dynamic>?) ?? [];
    _roles = (data['Roles'] as List<dynamic>?) ?? [];
    if (_customers.isNotEmpty && !_customers.any((c) => c['Id'] == _selectedCustomerId)) {
      _selectedCustomerId = _customers.first['Id'] ?? 1;
    }
    if (_suppliers.isNotEmpty && !_suppliers.any((s) => s['Id'] == _selectedSupplierId)) {
      _selectedSupplierId = _suppliers.first['Id'] ?? 1;
    }
  }

  Future<void> _initFast() async {
    _baseUrl = await ApiService.getBaseUrl();
    final cached = await ApiService.getCachedBootstrap();
    if (cached != null && mounted) {
      setState(() {
        _applyBootstrap(cached);
        _loading = false;
      });
    }
    await _loadAll(showSpinner: cached == null);
  }

  Future<void> _loadAll({bool showSpinner = false}) async {
    if (showSpinner && mounted) setState(() => _loading = true);
    try {
      final data = await ApiService.getBootstrap();
      if (!mounted) return;
      setState(() {
        _applyBootstrap(data);
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Sync error: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  void _selectMenu(String key) {
    Navigator.pop(context);
    setState(() => _currentMenu = key);
  }

  String get _pageTitle {
    switch (_currentMenu) {
      case 'dashboard':
        return _company?['CompanyName'] ?? 'POS Dashboard';
      case 'sales':
        return 'Sales Invoices';
      case 'pos':
        return _editingSaleId == null ? 'Barcode POS Terminal' : 'Edit Sale #$_editingSaleId';
      case 'purchases':
        return 'Purchase List';
      case 'purchase_entry':
        return _editingPurchaseId == null ? 'Purchase Entry' : 'Edit Purchase #$_editingPurchaseId';
      case 'stock':
        return 'Stock Overview';
      case 'products':
        return 'Products Catalog';
      case 'categories':
        return 'Categories';
      case 'suppliers':
        return 'Suppliers';
      case 'customers':
        return 'Customers';
      case 'company':
        return 'Company Profile';
      case 'reports':
        return 'Sales & Stock Reports';
      case 'users':
        return 'User Management';
      case 'permissions':
        return 'Permissions Matrix';
      default:
        return 'ASM POS';
    }
  }

  // -------------------- BARCODE SCANNER --------------------
  Future<void> _scanBarcodeForSale() async {
    final code = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => const BarcodeScannerScreen()),
    );
    if (code == null || code.isEmpty) return;
    final found = _products.cast<Map<String, dynamic>?>().firstWhere(
      (p) =>
          (p?['Barcode'] ?? '').toString().toLowerCase() == code.toLowerCase() ||
          (p?['SKU'] ?? '').toString().toLowerCase() == code.toLowerCase(),
      orElse: () => null,
    );
    if (found != null) {
      _addToCart(found);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Added: ${found['Name']}'), backgroundColor: Colors.green, duration: const Duration(seconds: 1)),
        );
      }
    } else {
      setState(() {
        _searchQuery = code;
        _posSearchCtrl.text = code;
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('No exact match for "$code"'), backgroundColor: Colors.orange),
        );
      }
    }
  }

  Future<void> _scanBarcodeForPurchase() async {
    final code = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => const BarcodeScannerScreen()),
    );
    if (code == null || code.isEmpty) return;
    final found = _products.cast<Map<String, dynamic>?>().firstWhere(
      (p) =>
          (p?['Barcode'] ?? '').toString().toLowerCase() == code.toLowerCase() ||
          (p?['SKU'] ?? '').toString().toLowerCase() == code.toLowerCase(),
      orElse: () => null,
    );
    if (found != null) {
      _addToPurchaseCart(found);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Added to Purchase: ${found['Name']}'), backgroundColor: Colors.green, duration: const Duration(seconds: 1)),
        );
      }
    }
  }

  // -------------------- SALE CART & EDIT --------------------
  void _addToCart(Map<String, dynamic> p) {
    final stock = (p['CurrentStock'] ?? 0) as int;
    if (stock <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Out of stock!'), backgroundColor: Colors.orange),
      );
      return;
    }
    setState(() {
      final idx = _cart.indexWhere((c) => c['ProductId'] == p['Id']);
      if (idx >= 0) {
        if (_cart[idx]['Quantity'] < stock) _cart[idx]['Quantity'] += 1;
      } else {
        _cart.add({
          'ProductId': p['Id'],
          'Name': p['Name'],
          'Quantity': 1,
          'UnitPrice': ((p['SellingPrice'] ?? 0) as num).toDouble(),
          'DiscountAmount': 0.0,
          'MaxStock': stock,
        });
      }
      _paidCtrl.text = _cartPayable.toStringAsFixed(2);
    });
  }

  double get _cartSubTotal => _cart.fold(0.0, (s, i) => s + (i['Quantity'] * i['UnitPrice']) - i['DiscountAmount']);
  double get _cartPayable => (_cartSubTotal - (double.tryParse(_extraDiscCtrl.text) ?? 0)).clamp(0, double.infinity);

  void _editCartItemDialog(int index) {
    final item = _cart[index];
    final qtyCtrl = TextEditingController(text: '${item['Quantity']}');
    final priceCtrl = TextEditingController(text: '${item['UnitPrice']}');
    final discCtrl = TextEditingController(text: '${item['DiscountAmount']}');

    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(item['Name'] ?? 'Edit Item'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: qtyCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Quantity')),
            TextField(controller: priceCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Unit Price (৳)')),
            TextField(controller: discCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Discount Amt (৳)')),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              setState(() => _cart.removeAt(index));
              _paidCtrl.text = _cartPayable.toStringAsFixed(2);
              Navigator.pop(context);
            },
            child: const Text('Remove', style: TextStyle(color: Colors.red)),
          ),
          FilledButton(
            onPressed: () {
              setState(() {
                item['Quantity'] = int.tryParse(qtyCtrl.text) ?? 1;
                item['UnitPrice'] = double.tryParse(priceCtrl.text) ?? item['UnitPrice'];
                item['DiscountAmount'] = double.tryParse(discCtrl.text) ?? 0.0;
                _paidCtrl.text = _cartPayable.toStringAsFixed(2);
              });
              Navigator.pop(context);
            },
            child: const Text('Apply'),
          ),
        ],
      ),
    );
  }

  Future<void> _submitSale({required bool isPosted}) async {
    if (_cart.isEmpty) return;
    try {
      final itemsPayload = _cart
          .map((c) => {
                'ProductId': c['ProductId'],
                'Quantity': c['Quantity'],
                'UnitPrice': c['UnitPrice'],
                'DiscountAmount': c['DiscountAmount'],
              })
          .toList();

      Map<String, dynamic> res;
      if (_editingSaleId == null) {
        res = await ApiService.createSale(
          customerId: _selectedCustomerId,
          paymentMethod: _paymentMethod,
          paidAmount: double.tryParse(_paidCtrl.text) ?? _cartPayable,
          extraDiscount: double.tryParse(_extraDiscCtrl.text) ?? 0,
          isPosted: isPosted,
          items: itemsPayload,
        );
      } else {
        res = await ApiService.updateSale(
          id: _editingSaleId!,
          customerId: _selectedCustomerId,
          paymentMethod: _paymentMethod,
          paidAmount: double.tryParse(_paidCtrl.text) ?? _cartPayable,
          extraDiscount: double.tryParse(_extraDiscCtrl.text) ?? 0,
          isPosted: isPosted,
          items: itemsPayload,
        );
      }

      if (!mounted) return;
      setState(() {
        _editingSaleId = null;
        _cart.clear();
        _extraDiscCtrl.text = '0';
        _paidCtrl.text = '0';
        _currentMenu = 'sales';
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(res['Message'] ?? 'Saved!'), backgroundColor: Colors.green),
      );
      _loadAll();
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', '')), backgroundColor: Colors.red),
      );
    }
  }

  Future<void> _loadSaleForEdit(int saleId) async {
    try {
      final d = await ApiService.getSaleDetail(saleId);
      if (!mounted) return;
      final items = (d['Items'] as List<dynamic>? ?? []);
      setState(() {
        _editingSaleId = saleId;
        _paymentMethod = d['PaymentMethod'] ?? 'Cash';
        _paidCtrl.text = '${d['PaidAmount'] ?? 0}';
        _extraDiscCtrl.text = '0';
        _cart.clear();
        for (final it in items) {
          _cart.add({
            'ProductId': it['ProductId'],
            'Name': it['ProductName'],
            'Quantity': it['Quantity'],
            'UnitPrice': ((it['UnitPrice'] ?? 0) as num).toDouble(),
            'DiscountAmount': ((it['DiscountAmount'] ?? 0) as num).toDouble(),
            'MaxStock': 99999,
          });
        }
        _currentMenu = 'pos';
      });
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed to load sale: $e')));
    }
  }

  // -------------------- PURCHASE CART & EDIT --------------------
  void _addToPurchaseCart(Map<String, dynamic> p) {
    setState(() {
      final idx = _purchaseCart.indexWhere((c) => c['ProductId'] == p['Id']);
      if (idx >= 0) {
        _purchaseCart[idx]['Quantity'] += 1;
      } else {
        _purchaseCart.add({
          'ProductId': p['Id'],
          'Name': p['Name'],
          'Quantity': 1,
          'UnitPrice': ((p['CostPrice'] ?? 0) as num).toDouble(),
        });
      }
      _purPaidCtrl.text = _purchasePayable.toStringAsFixed(2);
    });
  }

  double get _purchaseSubTotal => _purchaseCart.fold(0.0, (s, i) => s + (i['Quantity'] * i['UnitPrice']));
  double get _purchasePayable => (_purchaseSubTotal - (double.tryParse(_purDiscCtrl.text) ?? 0)).clamp(0, double.infinity);

  void _editPurchaseItemDialog(int index) {
    final item = _purchaseCart[index];
    final qtyCtrl = TextEditingController(text: '${item['Quantity']}');
    final costCtrl = TextEditingController(text: '${item['UnitPrice']}');

    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(item['Name'] ?? 'Edit Item'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: qtyCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Quantity')),
            TextField(controller: costCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Unit Cost (৳)')),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              setState(() => _purchaseCart.removeAt(index));
              _purPaidCtrl.text = _purchasePayable.toStringAsFixed(2);
              Navigator.pop(context);
            },
            child: const Text('Remove', style: TextStyle(color: Colors.red)),
          ),
          FilledButton(
            onPressed: () {
              setState(() {
                item['Quantity'] = int.tryParse(qtyCtrl.text) ?? 1;
                item['UnitPrice'] = double.tryParse(costCtrl.text) ?? item['UnitPrice'];
                _purPaidCtrl.text = _purchasePayable.toStringAsFixed(2);
              });
              Navigator.pop(context);
            },
            child: const Text('Apply'),
          ),
        ],
      ),
    );
  }

  Future<void> _submitPurchase({required bool isPosted}) async {
    if (_purchaseCart.isEmpty) return;
    try {
      final itemsPayload = _purchaseCart
          .map((c) => {
                'ProductId': c['ProductId'],
                'Quantity': c['Quantity'],
                'UnitPrice': c['UnitPrice'],
              })
          .toList();

      Map<String, dynamic> res;
      if (_editingPurchaseId == null) {
        res = await ApiService.createPurchase(
          supplierId: _selectedSupplierId,
          discountAmount: double.tryParse(_purDiscCtrl.text) ?? 0,
          paidAmount: double.tryParse(_purPaidCtrl.text) ?? _purchasePayable,
          notes: _purNotesCtrl.text,
          isPosted: isPosted,
          items: itemsPayload,
        );
      } else {
        res = await ApiService.updatePurchase(
          id: _editingPurchaseId!,
          supplierId: _selectedSupplierId,
          discountAmount: double.tryParse(_purDiscCtrl.text) ?? 0,
          paidAmount: double.tryParse(_purPaidCtrl.text) ?? _purchasePayable,
          notes: _purNotesCtrl.text,
          isPosted: isPosted,
          items: itemsPayload,
        );
      }

      if (!mounted) return;
      setState(() {
        _editingPurchaseId = null;
        _purchaseCart.clear();
        _purDiscCtrl.text = '0';
        _purPaidCtrl.text = '0';
        _purNotesCtrl.clear();
        _currentMenu = 'purchases';
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(res['Message'] ?? 'Purchase saved!'), backgroundColor: Colors.green),
      );
      _loadAll();
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', '')), backgroundColor: Colors.red),
      );
    }
  }

  Future<void> _loadPurchaseForEdit(int purchaseId) async {
    try {
      final d = await ApiService.getPurchaseDetail(purchaseId);
      if (!mounted) return;
      final items = (d['Items'] as List<dynamic>? ?? []);
      setState(() {
        _editingPurchaseId = purchaseId;
        _selectedSupplierId = d['SupplierId'] ?? _selectedSupplierId;
        _purDiscCtrl.text = '${d['DiscountAmount'] ?? 0}';
        _purPaidCtrl.text = '${d['PaidAmount'] ?? 0}';
        _purNotesCtrl.text = d['Notes'] ?? '';
        _purchaseCart.clear();
        for (final it in items) {
          _purchaseCart.add({
            'ProductId': it['ProductId'],
            'Name': it['ProductName'],
            'Quantity': it['Quantity'],
            'UnitPrice': ((it['UnitPrice'] ?? 0) as num).toDouble(),
          });
        }
        _currentMenu = 'purchase_entry';
      });
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed to load purchase: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_pageTitle, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
        backgroundColor: const Color(0xFF1B3B6F),
        foregroundColor: Colors.white,
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _loadAll),
        ],
      ),
      drawer: _buildDrawer(),
      body: _loading ? const Center(child: CircularProgressIndicator()) : _buildBody(),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentMenu == 'dashboard'
            ? 0
            : _currentMenu == 'pos'
                ? 1
                : _currentMenu == 'purchase_entry'
                    ? 2
                    : 3,
        onDestinationSelected: (i) {
          setState(() {
            if (i == 0) _currentMenu = 'dashboard';
            if (i == 1) _currentMenu = 'pos';
            if (i == 2) _currentMenu = 'purchase_entry';
            if (i == 3) _currentMenu = 'reports';
          });
        },
        destinations: [
          const NavigationDestination(icon: Icon(Icons.dashboard_outlined), label: 'Dashboard'),
          NavigationDestination(
            icon: Badge(label: Text('${_cart.length}'), isLabelVisible: _cart.isNotEmpty, child: const Icon(Icons.qr_code_scanner)),
            label: 'POS Scan',
          ),
          NavigationDestination(
            icon: Badge(label: Text('${_purchaseCart.length}'), isLabelVisible: _purchaseCart.isNotEmpty, child: const Icon(Icons.add_business)),
            label: 'Purchase',
          ),
          const NavigationDestination(icon: Icon(Icons.bar_chart), label: 'Reports'),
        ],
      ),
    );
  }

  Widget _buildDrawer() {
    final code = _company?['CompanyCode'] ?? 'ASM';
    final name = _company?['CompanyName'] ?? 'ASM ENTERPRISE';
    final addr = _company?['Address'] ?? '';

    return Drawer(
      child: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(16, 44, 16, 16),
            color: const Color(0xFF1E293B),
            child: Column(
              children: [
                CircleAvatar(
                  radius: 28,
                  backgroundColor: const Color(0xFF1B3B6F),
                  child: Text(code, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 16)),
                ),
                const SizedBox(height: 8),
                Text(name, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
                if (addr.toString().isNotEmpty)
                  Text(addr, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70, fontSize: 11)),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: EdgeInsets.zero,
              children: [
                _drawerItem('dashboard', 'POS Dashboard', Icons.speed, Colors.blue),
                _drawerHeader('SALES & PURCHASE'),
                _drawerItem('pos', 'Barcode POS Terminal', Icons.qr_code_scanner, Colors.green),
                _drawerItem('sales', 'Sales Invoices', Icons.receipt_long, Colors.orange),
                _drawerItem('purchase_entry', 'Purchase Entry', Icons.add_business, Colors.teal),
                _drawerItem('purchases', 'Purchase List', Icons.shopping_bag, Colors.indigo),
                _drawerItem('stock', 'Stock Overview', Icons.warehouse, Colors.red),
                _drawerHeader('CATALOG & SETTINGS'),
                _drawerItem('products', 'Products (Add/Edit)', Icons.inventory_2, Colors.blueGrey),
                _drawerItem('categories', 'Categories (Add/Edit)', Icons.category, Colors.amber),
                _drawerItem('suppliers', 'Suppliers (Add/Edit)', Icons.local_shipping, Colors.cyan),
                _drawerItem('customers', 'Customers (Add/Edit)', Icons.people, Colors.blue),
                _drawerItem('company', 'Company Profile', Icons.business, Colors.deepOrange),
                _drawerHeader('REPORTS & SECURITY'),
                _drawerItem('reports', 'Sales & Stock Reports', Icons.bar_chart, Colors.green),
                _drawerItem('users', 'User Management', Icons.manage_accounts, Colors.purple),
                _drawerItem('permissions', 'Permissions Matrix', Icons.verified_user, Colors.red),
              ],
            ),
          ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.logout, color: Colors.red),
            title: const Text('Sign Out', style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
            onTap: () async {
              await ApiService.logout();
              if (!mounted) return;
              Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const LoginScreen()));
            },
          ),
        ],
      ),
    );
  }

  Widget _drawerHeader(String text) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
        child: Text(text, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.grey, letterSpacing: 0.8)),
      );

  Widget _drawerItem(String key, String title, IconData icon, Color color) {
    final selected = _currentMenu == key;
    return ListTile(
      dense: true,
      selected: selected,
      selectedTileColor: Colors.blue.shade50,
      leading: Icon(icon, color: color, size: 22),
      title: Text(title, style: TextStyle(fontWeight: selected ? FontWeight.bold : FontWeight.w500)),
      onTap: () => _selectMenu(key),
    );
  }

  Widget _buildBody() {
    switch (_currentMenu) {
      case 'dashboard':
        return _buildDashboardTab();
      case 'pos':
        return _buildPosTab();
      case 'sales':
        return _buildSalesListTab();
      case 'purchases':
        return _buildPurchasesListTab();
      case 'purchase_entry':
        return _buildPurchaseEntryTab();
      case 'stock':
        return _buildStockTab();
      case 'products':
        return _buildProductsTab();
      case 'categories':
        return _buildCategoriesTab();
      case 'suppliers':
        return _buildContactsTab(isSupplier: true);
      case 'customers':
        return _buildContactsTab(isSupplier: false);
      case 'company':
        return _buildCompanyTab();
      case 'reports':
        return _buildReportsTab();
      case 'users':
        return _buildUsersTab();
      case 'permissions':
        return _buildPermissionsTab();
      default:
        return _buildDashboardTab();
    }
  }

  Widget _buildDashboardTab() {
    final periods = _dashboard?['Periods'] as Map<String, dynamic>?;
    final currentPeriod = periods?[_dashPeriod] as Map<String, dynamic>?;
    final salesAmt = currentPeriod?['Sales'] ?? _dashboard?['TodaySales'] ?? 0;
    final salesCnt = currentPeriod?['SalesCount'] ?? _dashboard?['TotalSalesCount'] ?? 0;
    final purAmt = currentPeriod?['Purchases'] ?? 0;
    final purCnt = currentPeriod?['PurchasesCount'] ?? _dashboard?['TotalPurchasesCount'] ?? 0;

    return RefreshIndicator(
      onRefresh: _loadAll,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            color: const Color(0xFF1B3B6F),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_company?['CompanyName'] ?? 'ASM ENTERPRISE',
                      style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 4),
                  Text(_company?['Address'] ?? '', style: const TextStyle(color: Colors.white70, fontSize: 13)),
                  if ((_company?['Phone'] ?? '').toString().isNotEmpty)
                    Text('Phone: ${_company?['Phone']}', style: const TextStyle(color: Colors.white70, fontSize: 12)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  value: _dashPeriod,
                  decoration: const InputDecoration(
                    labelText: 'Sales & Purchase Period',
                    border: OutlineInputBorder(),
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  ),
                  items: const [
                    DropdownMenuItem(value: 'daily', child: Text('Daily (Today)')),
                    DropdownMenuItem(value: 'this_month', child: Text('This Month')),
                    DropdownMenuItem(value: 'last_3_months', child: Text('Last 3 Months')),
                    DropdownMenuItem(value: 'this_year', child: Text('This Year')),
                    DropdownMenuItem(value: 'all_time', child: Text('All Time')),
                  ],
                  onChanged: (v) => setState(() => _dashPeriod = v ?? 'this_year'),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.outlined(onPressed: _loadAll, icon: const Icon(Icons.refresh)),
            ],
          ),
          const SizedBox(height: 12),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            childAspectRatio: 1.35,
            children: [
              _statCard('Sales ($salesCnt)', '৳ $salesAmt', Icons.trending_up, Colors.green, () => setState(() => _currentMenu = 'sales')),
              _statCard('Purchase ($purCnt)', '৳ $purAmt', Icons.shopping_bag, Colors.blue, () => setState(() => _currentMenu = 'purchases')),
              _statCard('Total Products', '${_dashboard?['TotalProducts'] ?? 0}', Icons.inventory_2, Colors.indigo, () => setState(() => _currentMenu = 'products')),
              _statCard('Total Stock Qty', '${_dashboard?['TotalStockQty'] ?? 0}', Icons.warehouse, Colors.teal, () => setState(() => _currentMenu = 'stock')),
            ],
          ),
          const SizedBox(height: 16),
          const Text('Quick Actions', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(onPressed: () => setState(() => _currentMenu = 'pos'), icon: const Icon(Icons.qr_code_scanner), label: const Text('Barcode POS')),
              FilledButton.tonalIcon(onPressed: () => setState(() => _currentMenu = 'purchase_entry'), icon: const Icon(Icons.add_business), label: const Text('New Purchase')),
              OutlinedButton.icon(onPressed: () => setState(() => _currentMenu = 'reports'), icon: const Icon(Icons.bar_chart), label: const Text('Reports')),
              OutlinedButton.icon(onPressed: () => setState(() => _currentMenu = 'products'), icon: const Icon(Icons.inventory_2), label: const Text('Products')),
            ],
          ),
        ],
      ),
    );
  }

  Widget _statCard(String title, String val, IconData icon, Color color, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      child: Card(
        elevation: 2,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Icon(icon, color: color, size: 26),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(val, style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: color)),
                  Text(title, style: const TextStyle(fontSize: 12, color: Colors.grey)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  // -------------------- BARCODE TERMINAL / POS --------------------
  Widget _buildPosTab() {
    final filtered = _products.where((p) {
      final matchCat = _selectedCategoryId == null || p['CategoryId'] == _selectedCategoryId;
      final q = _searchQuery.toLowerCase();
      final matchSearch = q.isEmpty ||
          (p['Name'] ?? '').toString().toLowerCase().contains(q) ||
          (p['SKU'] ?? '').toString().toLowerCase().contains(q) ||
          (p['Barcode'] ?? '').toString().toLowerCase().contains(q);
      return matchCat && matchSearch;
    }).toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(8),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _posSearchCtrl,
                  decoration: const InputDecoration(hintText: 'Scan barcode / search...', prefixIcon: Icon(Icons.search), isDense: true, border: OutlineInputBorder()),
                  onChanged: (v) => setState(() => _searchQuery = v),
                ),
              ),
              const SizedBox(width: 6),
              IconButton.filled(
                onPressed: _scanBarcodeForSale,
                icon: const Icon(Icons.qr_code_scanner),
                tooltip: 'Camera Barcode Scan',
              ),
              const SizedBox(width: 6),
              DropdownButton<int?>(
                value: _selectedCategoryId,
                hint: const Text('All'),
                items: [
                  const DropdownMenuItem<int?>(value: null, child: Text('All')),
                  ..._categories.map((c) => DropdownMenuItem<int?>(value: c['Id'], child: Text(c['Name']))),
                ],
                onChanged: (v) => setState(() => _selectedCategoryId = v),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            itemCount: filtered.length,
            itemBuilder: (_, i) {
              final p = filtered[i];
              return Card(
                margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                elevation: 1,
                child: ListTile(
                  dense: true,
                  leading: _buildProductThumb(p, onAdd: () => _addToCart(p)),
                  title: Text(p['Name'] ?? '', style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text('${p['CategoryName']} • Code: ${p['Barcode']} • Stock: ${p['CurrentStock']}'),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('৳ ${p['SellingPrice']}', style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.blue)),
                      const SizedBox(width: 6),
                      IconButton.filled(onPressed: () => _addToCart(p), icon: const Icon(Icons.add, size: 18)),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        if (_cart.isNotEmpty)
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: Colors.blue.shade50, border: Border(top: BorderSide(color: Colors.blue.shade200))),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  height: _cart.length > 2 ? 110 : (_cart.length * 46.0),
                  child: ListView.builder(
                    itemCount: _cart.length,
                    itemBuilder: (_, idx) {
                      final it = _cart[idx];
                      final lineTot = (it['Quantity'] * it['UnitPrice']) - it['DiscountAmount'];
                      return InkWell(
                        onTap: () => _editCartItemDialog(idx),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: [
                              Expanded(child: Text('${it['Name']} (x${it['Quantity']})', overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13))),
                              Text('৳${lineTot.toStringAsFixed(2)} ', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                              const Icon(Icons.edit, size: 16, color: Colors.blue),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const Divider(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<int>(
                        value: _customers.any((c) => c['Id'] == _selectedCustomerId) ? _selectedCustomerId : null,
                        decoration: const InputDecoration(labelText: 'Customer', isDense: true, border: OutlineInputBorder()),
                        items: _customers.map((c) => DropdownMenuItem<int>(value: c['Id'], child: Text(c['Name'] ?? '', overflow: TextOverflow.ellipsis))).toList(),
                        onChanged: (v) => setState(() => _selectedCustomerId = v ?? 1),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: _paymentMethod,
                        decoration: const InputDecoration(labelText: 'Payment', isDense: true, border: OutlineInputBorder()),
                        items: const [
                          DropdownMenuItem(value: 'Cash', child: Text('Cash')),
                          DropdownMenuItem(value: 'Card', child: Text('Card')),
                          DropdownMenuItem(value: 'Mobile', child: Text('Mobile')),
                        ],
                        onChanged: (v) => setState(() => _paymentMethod = v ?? 'Cash'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _extraDiscCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Extra Disc', isDense: true, border: OutlineInputBorder()),
                        onChanged: (_) => setState(() => _paidCtrl.text = _cartPayable.toStringAsFixed(2)),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: TextField(
                        controller: _paidCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Paid Amt', isDense: true, border: OutlineInputBorder()),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text('Net:\n৳${_cartPayable.toStringAsFixed(2)}', style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF1B3B6F))),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => _submitSale(isPosted: false),
                        child: Text(_editingSaleId == null ? 'Save Draft' : 'Update Draft'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 2,
                      child: FilledButton.icon(
                        onPressed: () => _submitSale(isPosted: true),
                        icon: const Icon(Icons.check_circle),
                        label: Text(_editingSaleId == null ? 'Complete & Post' : 'Update & Post'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildSalesListTab() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Total Sales: ${_sales.length}', style: const TextStyle(fontWeight: FontWeight.bold)),
              FilledButton.icon(
                onPressed: () => setState(() {
                  _editingSaleId = null;
                  _cart.clear();
                  _currentMenu = 'pos';
                }),
                icon: const Icon(Icons.add),
                label: const Text('New Sale'),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.separated(
            itemCount: _sales.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (_, i) {
              final s = _sales[i];
              final posted = s['IsPosted'] == true;
              return ListTile(
                title: Row(
                  children: [
                    Text(s['InvoiceNumber'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold)),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(color: posted ? Colors.green.shade100 : Colors.orange.shade100, borderRadius: BorderRadius.circular(4)),
                      child: Text(posted ? 'Posted' : 'Unposted', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: posted ? Colors.green.shade900 : Colors.orange.shade900)),
                    ),
                  ],
                ),
                subtitle: Text('${s['CustomerName']} • ${s['PaymentMethod']} • ৳${s['FinalPayable']}'),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (!posted) ...[
                      IconButton(icon: const Icon(Icons.edit, color: Colors.blue), onPressed: () => _loadSaleForEdit(s['Id'])),
                      IconButton(
                        icon: const Icon(Icons.check_circle, color: Colors.green),
                        onPressed: () async {
                          final msg = await ApiService.postSale(s['Id']);
                          if (!mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg), backgroundColor: Colors.green));
                          _loadAll();
                        },
                      ),
                    ],
                    const Icon(Icons.chevron_right),
                  ],
                ),
                onTap: () => _showSaleDetail(s['Id']),
              );
            },
          ),
        ),
      ],
    );
  }

  Future<void> _showSaleDetail(int id) async {
    try {
      final d = await ApiService.getSaleDetail(id);
      if (!mounted) return;
      final items = (d['Items'] as List<dynamic>? ?? []);
      showDialog(
        context: context,
        builder: (_) => AlertDialog(
          title: Text(d['InvoiceNumber'] ?? 'Invoice'),
          content: SizedBox(
            width: double.maxFinite,
            child: ListView(
              shrinkWrap: true,
              children: [
                Text('Customer: ${d['CustomerName']}'),
                Text('Payment: ${d['PaymentMethod']}'),
                const Divider(),
                ...items.map((it) => ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(it['ProductName'] ?? ''),
                      subtitle: Text('Qty: ${it['Quantity']} x ৳${it['UnitPrice']} (Disc: ৳${it['DiscountAmount']})'),
                      trailing: Text('৳${it['TotalAmount']}'),
                    )),
                const Divider(),
                Text('Payable: ৳ ${d['FinalPayable']}', style: const TextStyle(fontWeight: FontWeight.bold)),
                Text('Paid: ৳ ${d['PaidAmount']} | Dues: ৳ ${d['DuesAmount']}'),
              ],
            ),
          ),
          actions: [
            FilledButton.icon(onPressed: () => PdfReportService.printSaleInvoice(_company, d), icon: const Icon(Icons.print), label: const Text('Print / PDF')),
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close')),
          ],
        ),
      );
    } catch (_) {}
  }

  // -------------------- PURCHASES LIST & ENTRY --------------------
  Widget _buildPurchasesListTab() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Total Purchases: ${_purchases.length}', style: const TextStyle(fontWeight: FontWeight.bold)),
              FilledButton.icon(
                onPressed: () => setState(() {
                  _editingPurchaseId = null;
                  _purchaseCart.clear();
                  _currentMenu = 'purchase_entry';
                }),
                icon: const Icon(Icons.add),
                label: const Text('New Purchase'),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.separated(
            itemCount: _purchases.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (_, i) {
              final p = _purchases[i];
              final posted = p['IsPosted'] == true;
              return ListTile(
                title: Row(
                  children: [
                    Text(p['PurchaseNo'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold)),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(color: posted ? Colors.green.shade100 : Colors.orange.shade100, borderRadius: BorderRadius.circular(4)),
                      child: Text(posted ? 'Posted' : 'Unposted', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: posted ? Colors.green.shade900 : Colors.orange.shade900)),
                    ),
                  ],
                ),
                subtitle: Text('${p['SupplierName']} • Qty: ${p['TotalQty']} • ৳${p['TotalAmount']}'),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (!posted) ...[
                      IconButton(icon: const Icon(Icons.edit, color: Colors.blue), onPressed: () => _loadPurchaseForEdit(p['Id'])),
                      IconButton(
                        icon: const Icon(Icons.check_circle, color: Colors.green),
                        onPressed: () async {
                          final msg = await ApiService.postPurchase(p['Id']);
                          if (!mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg), backgroundColor: Colors.green));
                          _loadAll();
                        },
                      ),
                    ],
                    const Icon(Icons.chevron_right),
                  ],
                ),
                onTap: () => _showPurchaseDetail(p['Id']),
              );
            },
          ),
        ),
      ],
    );
  }

  Future<void> _showPurchaseDetail(int id) async {
    try {
      final d = await ApiService.getPurchaseDetail(id);
      if (!mounted) return;
      final items = (d['Items'] as List<dynamic>? ?? []);
      showDialog(
        context: context,
        builder: (_) => AlertDialog(
          title: Text(d['PurchaseNo'] ?? 'Purchase'),
          content: SizedBox(
            width: double.maxFinite,
            child: ListView(
              shrinkWrap: true,
              children: [
                Text('Supplier: ${d['SupplierName']}'),
                const Divider(),
                ...items.map((it) => ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(it['ProductName'] ?? ''),
                      subtitle: Text('Qty: ${it['Quantity']} x ৳${it['UnitPrice']}'),
                      trailing: Text('৳${it['TotalAmount']}'),
                    )),
                const Divider(),
                Text('Total: ৳ ${d['TotalAmount']}', style: const TextStyle(fontWeight: FontWeight.bold)),
                Text('Paid: ৳ ${d['PaidAmount']} | Due: ৳ ${d['DueAmount']}'),
              ],
            ),
          ),
          actions: [
            FilledButton.icon(onPressed: () => PdfReportService.printPurchaseInvoice(_company, d), icon: const Icon(Icons.print), label: const Text('Print / PDF')),
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close')),
          ],
        ),
      );
    } catch (_) {}
  }

  Widget _buildPurchaseEntryTab() {
    final filtered = _products.where((p) {
      final q = _purSearchQuery.toLowerCase();
      return q.isEmpty ||
          (p['Name'] ?? '').toString().toLowerCase().contains(q) ||
          (p['SKU'] ?? '').toString().toLowerCase().contains(q) ||
          (p['Barcode'] ?? '').toString().toLowerCase().contains(q);
    }).toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(8),
          child: Column(
            children: [
              DropdownButtonFormField<int>(
                value: _suppliers.any((s) => s['Id'] == _selectedSupplierId) ? _selectedSupplierId : null,
                decoration: const InputDecoration(labelText: 'Select Supplier', border: OutlineInputBorder(), isDense: true),
                items: _suppliers.map((s) => DropdownMenuItem<int>(value: s['Id'], child: Text(s['Name'] ?? ''))).toList(),
                onChanged: (v) => setState(() => _selectedSupplierId = v ?? 1),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      decoration: const InputDecoration(hintText: 'Search product or barcode...', prefixIcon: Icon(Icons.search), isDense: true, border: OutlineInputBorder()),
                      onChanged: (v) => setState(() => _purSearchQuery = v),
                    ),
                  ),
                  const SizedBox(width: 6),
                  IconButton.filled(onPressed: _scanBarcodeForPurchase, icon: const Icon(Icons.qr_code_scanner)),
                ],
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            itemCount: filtered.length,
            itemBuilder: (_, i) {
              final p = filtered[i];
              return Card(
                margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                elevation: 1,
                child: ListTile(
                  dense: true,
                  leading: _buildProductThumb(p, onAdd: () => _addToPurchaseCart(p)),
                  title: Text(p['Name'] ?? '', style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text('Cost: ৳${p['CostPrice']} • Stock: ${p['CurrentStock']}'),
                  trailing: IconButton.filled(onPressed: () => _addToPurchaseCart(p), icon: const Icon(Icons.add, size: 18)),
                ),
              );
            },
          ),
        ),
        if (_purchaseCart.isNotEmpty)
          Container(
            padding: const EdgeInsets.all(10),
            color: Colors.teal.shade50,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  height: _purchaseCart.length > 2 ? 100 : (_purchaseCart.length * 42.0),
                  child: ListView.builder(
                    itemCount: _purchaseCart.length,
                    itemBuilder: (_, idx) {
                      final it = _purchaseCart[idx];
                      final tot = it['Quantity'] * it['UnitPrice'];
                      return InkWell(
                        onTap: () => _editPurchaseItemDialog(idx),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: [
                              Expanded(child: Text('${it['Name']} (x${it['Quantity']})', overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13))),
                              Text('৳${tot.toStringAsFixed(2)} ', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                              const Icon(Icons.edit, size: 16, color: Colors.teal),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const Divider(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _purDiscCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Discount', isDense: true, border: OutlineInputBorder()),
                        onChanged: (_) => setState(() => _purPaidCtrl.text = _purchasePayable.toStringAsFixed(2)),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: TextField(
                        controller: _purPaidCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Paid Amt', isDense: true, border: OutlineInputBorder()),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text('Total:\n৳${_purchasePayable.toStringAsFixed(2)}', style: const TextStyle(fontWeight: FontWeight.bold)),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => _submitPurchase(isPosted: false),
                        child: Text(_editingPurchaseId == null ? 'Save Draft' : 'Update Draft'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 2,
                      child: FilledButton.icon(
                        onPressed: () => _submitPurchase(isPosted: true),
                        icon: const Icon(Icons.check),
                        label: Text(_editingPurchaseId == null ? 'Post & Add Stock' : 'Update & Post'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
      ],
    );
  }

  // -------------------- STOCK OVERVIEW --------------------
  Widget _buildStockTab() {
    final list = _lowStockOnly
        ? _products.where((p) => (p['CurrentStock'] ?? 0) <= (p['MinAlertStock'] ?? 10)).toList()
        : _products;
    return Column(
      children: [
        SwitchListTile(
          title: const Text('Show Low / Out of Stock Only', style: TextStyle(fontWeight: FontWeight.bold)),
          value: _lowStockOnly,
          onChanged: (v) => setState(() => _lowStockOnly = v),
          secondary: IconButton(
            icon: const Icon(Icons.picture_as_pdf, color: Colors.red),
            tooltip: 'Print / PDF Stock Report',
            onPressed: () => PdfReportService.printStockReport(_company, list, _lowStockOnly ? 'Low_Stock' : 'All_Categories'),
          ),
        ),
        Expanded(
          child: ListView.separated(
            itemCount: list.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (_, i) {
              final p = list[i];
              final stock = (p['CurrentStock'] ?? 0) as int;
              return ListTile(
                title: Text(p['Name'] ?? ''),
                subtitle: Text('${p['CategoryName']} • SKU: ${p['SKU']}'),
                trailing: Chip(
                  label: Text('$stock ${p['UnitShortCode'] ?? 'PCS'}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                  backgroundColor: stock <= 0 ? Colors.red : stock <= (p['MinAlertStock'] ?? 10) ? Colors.orange : Colors.green,
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  // -------------------- PRODUCTS (ADD & EDIT) --------------------
  Widget _buildProductsTab() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Total Products: ${_products.length}', style: const TextStyle(fontWeight: FontWeight.bold)),
              FilledButton.icon(onPressed: () => _showProductDialog(), icon: const Icon(Icons.add), label: const Text('Add Product')),
            ],
          ),
        ),
        Expanded(
          child: ListView.separated(
            itemCount: _products.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (_, i) {
              final p = _products[i];
              final stock = (p['CurrentStock'] ?? 0) as int;
              return ListTile(
                leading: _buildProductThumb(p),
                title: Text(p['Name'] ?? '', style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text('${p['CategoryName']} | SKU: ${p['SKU']} | MRP: ৳${p['MRP']}'),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text('৳ ${p['SellingPrice']}', style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.blue)),
                        Text('Stock: $stock', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: stock > 0 ? Colors.green : Colors.red)),
                      ],
                    ),
                    IconButton(icon: const Icon(Icons.edit, color: Colors.blue), onPressed: () => _showProductDialog(product: p)),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  void _showProductDialog({Map<String, dynamic>? product}) {
    final isEdit = product != null;
    final nameCtrl = TextEditingController(text: product?['Name'] ?? '');
    final skuCtrl = TextEditingController(text: product?['SKU'] ?? '');
    final barcodeCtrl = TextEditingController(text: product?['Barcode'] ?? '');
    final costCtrl = TextEditingController(text: '${product?['CostPrice'] ?? 0}');
    final sellCtrl = TextEditingController(text: '${product?['SellingPrice'] ?? 0}');
    final mrpCtrl = TextEditingController(text: '${product?['MRP'] ?? 0}');
    final stockCtrl = TextEditingController(text: '${product?['CurrentStock'] ?? 0}');
    int catId = product?['CategoryId'] ?? (_categories.isNotEmpty ? _categories.first['Id'] : 1);
    int unitId = _units.isNotEmpty ? _units.first['Id'] : 1;
    String? uploadedImageUrl = product?['ImageUrl'];
    bool uploadingImg = false;

    showDialog(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: Text(isEdit ? 'Edit Product' : 'Add Product'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (uploadedImageUrl != null && !uploadedImageUrl!.toLowerCase().endsWith('.svg'))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.network('$_baseUrl$uploadedImageUrl', height: 80, width: 80, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const Icon(Icons.image, size: 50)),
                    ),
                  ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    OutlinedButton.icon(
                      onPressed: uploadingImg
                          ? null
                          : () async {
                              final picked = await ImagePicker().pickImage(source: ImageSource.camera, imageQuality: 75);
                              if (picked != null) {
                                setDlgState(() => uploadingImg = true);
                                try {
                                  final url = await ApiService.uploadProductImage(picked.path);
                                  setDlgState(() => uploadedImageUrl = url);
                                } finally {
                                  setDlgState(() => uploadingImg = false);
                                }
                              }
                            },
                      icon: const Icon(Icons.camera_alt, size: 16),
                      label: const Text('Camera', style: TextStyle(fontSize: 12)),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      onPressed: uploadingImg
                          ? null
                          : () async {
                              final picked = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 75);
                              if (picked != null) {
                                setDlgState(() => uploadingImg = true);
                                try {
                                  final url = await ApiService.uploadProductImage(picked.path);
                                  setDlgState(() => uploadedImageUrl = url);
                                } finally {
                                  setDlgState(() => uploadingImg = false);
                                }
                              }
                            },
                      icon: const Icon(Icons.photo_library, size: 16),
                      label: const Text('Gallery', style: TextStyle(fontSize: 12)),
                    ),
                  ],
                ),
                if (uploadingImg) const Padding(padding: EdgeInsets.all(6), child: LinearProgressIndicator()),
                TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Product Name *')),
                TextField(controller: skuCtrl, decoration: const InputDecoration(labelText: 'SKU / Code')),
                TextField(controller: barcodeCtrl, decoration: const InputDecoration(labelText: 'Barcode')),
                DropdownButtonFormField<int>(
                  value: _categories.any((c) => c['Id'] == catId) ? catId : null,
                  decoration: const InputDecoration(labelText: 'Category'),
                  items: _categories.map((c) => DropdownMenuItem<int>(value: c['Id'], child: Text(c['Name']))).toList(),
                  onChanged: (v) => catId = v ?? catId,
                ),
                TextField(controller: costCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Cost Price')),
                TextField(controller: sellCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Selling Price')),
                TextField(controller: mrpCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'MRP')),
                if (!isEdit)
                  TextField(controller: stockCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Opening Stock')),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: uploadingImg
                  ? null
                  : () async {
                      final payload = {
                        'Name': nameCtrl.text,
                        'SKU': skuCtrl.text,
                        'Barcode': barcodeCtrl.text,
                        'CategoryId': catId,
                        'UnitId': unitId,
                        'CostPrice': double.tryParse(costCtrl.text) ?? 0,
                        'SellingPrice': double.tryParse(sellCtrl.text) ?? 0,
                        'MRP': double.tryParse(mrpCtrl.text) ?? 0,
                        'CurrentStock': int.tryParse(stockCtrl.text) ?? 0,
                        'ImageUrl': uploadedImageUrl,
                      };
                      if (isEdit) {
                        await ApiService.updateProduct(product['Id'], payload);
                      } else {
                        await ApiService.createProduct(payload);
                      }
                      if (!mounted) return;
                      Navigator.pop(ctx);
                      _loadAll();
                    },
              child: Text(isEdit ? 'Update' : 'Save'),
            ),
          ],
        ),
      ),
    );
  }

  // -------------------- CATEGORIES (ADD & EDIT) --------------------
  Widget _buildCategoriesTab() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Categories (${_categories.length})', style: const TextStyle(fontWeight: FontWeight.bold)),
              FilledButton.icon(onPressed: () => _showCategoryDialog(), icon: const Icon(Icons.add), label: const Text('Add Category')),
            ],
          ),
        ),
        Expanded(
          child: ListView.separated(
            itemCount: _categories.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (_, i) {
              final c = _categories[i];
              return ListTile(
                leading: const Icon(Icons.category, color: Colors.amber),
                title: Text(c['Name'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text('${c['ProductCount']} products'),
                trailing: IconButton(icon: const Icon(Icons.edit, color: Colors.blue), onPressed: () => _showCategoryDialog(cat: c)),
              );
            },
          ),
        ),
      ],
    );
  }

  void _showCategoryDialog({Map<String, dynamic>? cat}) {
    final isEdit = cat != null;
    final nameCtrl = TextEditingController(text: cat?['Name'] ?? '');
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(isEdit ? 'Edit Category' : 'Add Category'),
        content: TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Category Name')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              if (isEdit) {
                await ApiService.updateCategory(cat['Id'], nameCtrl.text, null);
              } else {
                await ApiService.createCategory(nameCtrl.text, null);
              }
              if (!mounted) return;
              Navigator.pop(context);
              _loadAll();
            },
            child: Text(isEdit ? 'Update' : 'Save'),
          ),
        ],
      ),
    );
  }

  // -------------------- SUPPLIERS & CUSTOMERS (ADD & EDIT) --------------------
  Widget _buildContactsTab({required bool isSupplier}) {
    final list = isSupplier ? _suppliers : _customers;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('${isSupplier ? 'Suppliers' : 'Customers'} (${list.length})', style: const TextStyle(fontWeight: FontWeight.bold)),
              FilledButton.icon(onPressed: () => _showContactDialog(isSupplier: isSupplier), icon: const Icon(Icons.add), label: Text('Add ${isSupplier ? 'Supplier' : 'Customer'}')),
            ],
          ),
        ),
        Expanded(
          child: ListView.separated(
            itemCount: list.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (_, i) {
              final item = list[i];
              return ListTile(
                leading: Icon(isSupplier ? Icons.local_shipping : Icons.person, color: Colors.blue),
                title: Text(item['Name'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text('${item['Phone'] ?? ''} • ${item['Address'] ?? ''}'),
                trailing: IconButton(icon: const Icon(Icons.edit, color: Colors.blue), onPressed: () => _showContactDialog(isSupplier: isSupplier, contact: item)),
              );
            },
          ),
        ),
      ],
    );
  }

  void _showContactDialog({required bool isSupplier, Map<String, dynamic>? contact}) {
    final isEdit = contact != null;
    final n = TextEditingController(text: contact?['Name'] ?? '');
    final p = TextEditingController(text: contact?['Phone'] ?? '');
    final a = TextEditingController(text: contact?['Address'] ?? '');
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: Text('${isEdit ? 'Edit' : 'Add'} ${isSupplier ? 'Supplier' : 'Customer'}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: n, decoration: const InputDecoration(labelText: 'Name *')),
            TextField(controller: p, decoration: const InputDecoration(labelText: 'Phone')),
            TextField(controller: a, decoration: const InputDecoration(labelText: 'Address')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              if (isEdit) {
                if (isSupplier) {
                  await ApiService.updateSupplier(contact['Id'], n.text, p.text, a.text);
                } else {
                  await ApiService.updateCustomer(contact['Id'], n.text, p.text, a.text);
                }
              } else {
                if (isSupplier) {
                  await ApiService.createSupplier(n.text, p.text, a.text);
                } else {
                  await ApiService.createCustomer(n.text, p.text, a.text);
                }
              }
              if (!mounted) return;
              Navigator.pop(context);
              _loadAll();
            },
            child: Text(isEdit ? 'Update' : 'Save'),
          ),
        ],
      ),
    );
  }

  Widget _buildCompanyTab() {
    final codeCtrl = TextEditingController(text: _company?['CompanyCode'] ?? '');
    final nameCtrl = TextEditingController(text: _company?['CompanyName'] ?? '');
    final addrCtrl = TextEditingController(text: _company?['Address'] ?? '');
    final phoneCtrl = TextEditingController(text: _company?['Phone'] ?? '');
    final emailCtrl = TextEditingController(text: _company?['Email'] ?? '');
    final webCtrl = TextEditingController(text: _company?['Website'] ?? '');
    final noteCtrl = TextEditingController(text: _company?['InvoiceFooterNote'] ?? '');

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        TextField(controller: codeCtrl, decoration: const InputDecoration(labelText: 'Company Code', border: OutlineInputBorder())),
        const SizedBox(height: 10),
        TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Company Name', border: OutlineInputBorder())),
        const SizedBox(height: 10),
        TextField(controller: addrCtrl, decoration: const InputDecoration(labelText: 'Address', border: OutlineInputBorder())),
        const SizedBox(height: 10),
        TextField(controller: phoneCtrl, decoration: const InputDecoration(labelText: 'Phone', border: OutlineInputBorder())),
        const SizedBox(height: 10),
        TextField(controller: emailCtrl, decoration: const InputDecoration(labelText: 'Email', border: OutlineInputBorder())),
        const SizedBox(height: 10),
        TextField(controller: webCtrl, decoration: const InputDecoration(labelText: 'Website', border: OutlineInputBorder())),
        const SizedBox(height: 10),
        TextField(controller: noteCtrl, maxLines: 2, decoration: const InputDecoration(labelText: 'Invoice Footer Note', border: OutlineInputBorder())),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: () async {
            await ApiService.updateCompany({
              'Id': _company?['Id'] ?? 1,
              'CompanyCode': codeCtrl.text,
              'CompanyName': nameCtrl.text,
              'Address': addrCtrl.text,
              'Phone': phoneCtrl.text,
              'Email': emailCtrl.text,
              'Website': webCtrl.text,
              'InvoiceFooterNote': noteCtrl.text,
            });
            if (!mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Company updated!'), backgroundColor: Colors.green));
            _loadAll();
          },
          icon: const Icon(Icons.save),
          label: const Text('Update Company Profile'),
        ),
      ],
    );
  }

  Widget _buildReportsTab() {
    final stockProducts = _reportCategoryId == null ? _products : _products.where((p) => p['CategoryId'] == _reportCategoryId).toList();
    final catName = _reportCategoryId == null
        ? 'All Categories'
        : (_categories.firstWhere((c) => c['Id'] == _reportCategoryId, orElse: () => {'Name': 'Category'})['Name'] ?? 'Category');

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        Card(
          elevation: 2,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('1. Sales Summary Report (Date Range)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          final picked = await showDatePicker(context: context, initialDate: _reportStart, firstDate: DateTime(2020), lastDate: DateTime(2030));
                          if (picked != null) setState(() => _reportStart = picked);
                        },
                        icon: const Icon(Icons.date_range, size: 16),
                        label: Text('From: ${_reportStart.toString().substring(0, 10)}', style: const TextStyle(fontSize: 12)),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          final picked = await showDatePicker(context: context, initialDate: _reportEnd, firstDate: DateTime(2020), lastDate: DateTime(2030));
                          if (picked != null) setState(() => _reportEnd = picked);
                        },
                        icon: const Icon(Icons.date_range, size: 16),
                        label: Text('To: ${_reportEnd.toString().substring(0, 10)}', style: const TextStyle(fontSize: 12)),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () async {
                          final res = await ApiService.getSalesReport(_reportStart, _reportEnd);
                          setState(() => _salesReport = res);
                        },
                        icon: const Icon(Icons.analytics),
                        label: const Text('Load Sales Report'),
                      ),
                    ),
                    if (_salesReport != null) ...[
                      const SizedBox(width: 8),
                      IconButton.filled(onPressed: () => PdfReportService.printSalesSummaryReport(_company, _salesReport!), icon: const Icon(Icons.print)),
                    ],
                  ],
                ),
                if (_salesReport != null) ...[
                  const Divider(height: 20),
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    children: [
                      Chip(label: Text('Orders: ${_salesReport!['TotalOrders']}')),
                      Chip(label: Text('Net Sales: ৳${_salesReport!['TotalSales']}')),
                      Chip(label: Text('Discount: ৳${_salesReport!['TotalDiscount']}')),
                      Chip(label: Text('Paid: ৳${_salesReport!['TotalPaid']}')),
                      Chip(label: Text('Dues: ৳${_salesReport!['TotalDues']}')),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Card(
          elevation: 2,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('2. Purchase Summary Report (Date Range)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () async {
                          final res = await ApiService.getPurchaseReport(_reportStart, _reportEnd);
                          setState(() => _purchaseReport = res);
                        },
                        icon: const Icon(Icons.shopping_bag),
                        label: const Text('Load Purchase Report'),
                      ),
                    ),
                    if (_purchaseReport != null) ...[
                      const SizedBox(width: 8),
                      IconButton.filled(onPressed: () => PdfReportService.printPurchaseSummaryReport(_company, _purchaseReport!), icon: const Icon(Icons.print)),
                    ],
                  ],
                ),
                if (_purchaseReport != null) ...[
                  const Divider(height: 20),
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    children: [
                      Chip(label: Text('Orders: ${_purchaseReport!['TotalOrders']}')),
                      Chip(label: Text('Qty: ${_purchaseReport!['TotalQty']}')),
                      Chip(label: Text('Net Total: ৳${_purchaseReport!['TotalAmount']}')),
                      Chip(label: Text('Discount: ৳${_purchaseReport!['TotalDiscount']}')),
                      Chip(label: Text('Paid: ৳${_purchaseReport!['TotalPaid']}')),
                      Chip(label: Text('Due: ৳${_purchaseReport!['TotalDue']}')),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Card(
          elevation: 2,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('3. Category-Wise Current Stock Report', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                const SizedBox(height: 10),
                DropdownButtonFormField<int?>(
                  value: _reportCategoryId,
                  decoration: const InputDecoration(labelText: 'Select Category', border: OutlineInputBorder(), isDense: true),
                  items: [
                    const DropdownMenuItem<int?>(value: null, child: Text('All Categories')),
                    ..._categories.map((c) => DropdownMenuItem<int?>(value: c['Id'], child: Text(c['Name']))),
                  ],
                  onChanged: (v) => setState(() => _reportCategoryId = v),
                ),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Products: ${stockProducts.length}', style: const TextStyle(fontWeight: FontWeight.bold)),
                    FilledButton.icon(
                      onPressed: () => PdfReportService.printStockReport(_company, stockProducts, catName),
                      icon: const Icon(Icons.picture_as_pdf),
                      label: const Text('Print / Save PDF'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildProductThumb(dynamic p, {VoidCallback? onAdd}) {
    final rawUrl = (p['ImageUrl'] ?? '').toString();
    final isRaster = rawUrl.isNotEmpty && !rawUrl.toLowerCase().endsWith('.svg');
    final fullUrl = isRaster ? (rawUrl.startsWith('http') ? rawUrl : '$_baseUrl$rawUrl') : null;

    return GestureDetector(
      onTap: () {
        showDialog(
          context: context,
          builder: (_) => AlertDialog(
            title: Text(p['Name'] ?? 'Product'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  height: 180,
                  width: double.infinity,
                  decoration: BoxDecoration(color: Colors.grey.shade100, borderRadius: BorderRadius.circular(10)),
                  child: fullUrl != null
                      ? ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Image.network(fullUrl, fit: BoxFit.contain, errorBuilder: (_, __, ___) => const Icon(Icons.inventory_2, size: 70, color: Colors.blueGrey)),
                        )
                      : const Icon(Icons.inventory_2, size: 70, color: Colors.blueGrey),
                ),
                const SizedBox(height: 10),
                Text('Category: ${p['CategoryName']} | Code: ${p['Barcode']}'),
                Text('Selling: ৳${p['SellingPrice']} | MRP: ৳${p['MRP']} | Stock: ${p['CurrentStock']}',
                    style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF1B3B6F))),
              ],
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close')),
              if (onAdd != null)
                FilledButton.icon(
                  onPressed: () {
                    Navigator.pop(context);
                    onAdd();
                  },
                  icon: const Icon(Icons.add_shopping_cart),
                  label: const Text('Add'),
                ),
            ],
          ),
        );
      },
      child: Container(
        width: 46,
        height: 46,
        decoration: BoxDecoration(
          color: Colors.blue.shade50,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Colors.blue.shade100),
        ),
        child: fullUrl != null
            ? ClipRRect(
                borderRadius: BorderRadius.circular(7),
                child: Image.network(fullUrl, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const Icon(Icons.inventory_2, color: Color(0xFF1B3B6F), size: 24)),
              )
            : const Icon(Icons.inventory_2, color: Color(0xFF1B3B6F), size: 24),
      ),
    );
  }

  Future<void> _loadPermissions(int? roleId) async {
    setState(() => _permLoading = true);
    try {
      final res = await ApiService.getPermissions(roleId);
      setState(() {
        _permRoleId = res['RoleId'];
        _permRows = (res['Rows'] as List<dynamic>? ?? []).map((e) => Map<String, dynamic>.from(e)).toList();
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red));
      }
    } finally {
      if (mounted) setState(() => _permLoading = false);
    }
  }

  Widget _buildPermissionsTab() {
    if (_permRows.isEmpty && !_permLoading) {
      Future.microtask(() => _loadPermissions(_permRoleId));
    }
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<int>(
                  value: _roles.any((r) => r['Id'] == _permRoleId) ? _permRoleId : (_roles.isNotEmpty ? _roles.first['Id'] : null),
                  decoration: const InputDecoration(labelText: 'Select Role', border: OutlineInputBorder(), isDense: true),
                  items: _roles.map((r) => DropdownMenuItem<int>(value: r['Id'], child: Text(r['RoleName'] ?? ''))).toList(),
                  onChanged: (v) => _loadPermissions(v),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                onPressed: _permRoleId == null
                    ? null
                    : () async {
                        final payload = _permRows
                            .map((r) => {
                                  'AppModulePageId': r['AppModulePageId'],
                                  'CanView': r['CanView'] == true,
                                  'CanCreate': r['CanCreate'] == true,
                                  'CanEdit': r['CanEdit'] == true,
                                  'CanDelete': r['CanDelete'] == true,
                                })
                            .toList();
                        await ApiService.savePermissions(_permRoleId!, payload);
                        if (!mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Permissions saved!'), backgroundColor: Colors.green));
                      },
                icon: const Icon(Icons.save),
                label: const Text('Save'),
              ),
            ],
          ),
        ),
        Expanded(
          child: _permLoading
              ? const Center(child: CircularProgressIndicator())
              : ListView.builder(
                  itemCount: _permRows.length,
                  itemBuilder: (_, i) {
                    final r = _permRows[i];
                    return Card(
                      margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('${r['DisplayName']} (${r['ModuleName']})', style: const TextStyle(fontWeight: FontWeight.bold)),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 6,
                              children: [
                                FilterChip(
                                  label: const Text('View'),
                                  selected: r['CanView'] == true,
                                  onSelected: (v) => setState(() => r['CanView'] = v),
                                ),
                                FilterChip(
                                  label: const Text('Create'),
                                  selected: r['CanCreate'] == true,
                                  onSelected: (v) => setState(() => r['CanCreate'] = v),
                                ),
                                FilterChip(
                                  label: const Text('Edit'),
                                  selected: r['CanEdit'] == true,
                                  onSelected: (v) => setState(() => r['CanEdit'] = v),
                                ),
                                FilterChip(
                                  label: const Text('Delete'),
                                  selected: r['CanDelete'] == true,
                                  onSelected: (v) => setState(() => r['CanDelete'] = v),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildUsersTab() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Users (${_users.length})', style: const TextStyle(fontWeight: FontWeight.bold)),
              FilledButton.icon(onPressed: () => _showUserDialog(), icon: const Icon(Icons.person_add), label: const Text('Add User')),
            ],
          ),
        ),
        Expanded(
          child: ListView.separated(
            itemCount: _users.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (_, i) {
              final u = _users[i];
              final active = u['IsActive'] == true;
              return ListTile(
                leading: CircleAvatar(backgroundColor: active ? Colors.blue.shade100 : Colors.grey.shade300, child: const Icon(Icons.person)),
                title: Text('${u['FullName']} (${u['Username']})', style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text('${u['RoleName'] ?? 'User'} • ${u['Phone'] ?? u['Email'] ?? ''}'),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Chip(
                      label: Text(active ? 'Active' : 'Inactive', style: const TextStyle(fontSize: 11)),
                      backgroundColor: active ? Colors.green.shade50 : Colors.grey.shade200,
                    ),
                    IconButton(icon: const Icon(Icons.edit, color: Colors.blue), onPressed: () => _showUserDialog(user: u)),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  void _showUserDialog({Map<String, dynamic>? user}) {
    final isEdit = user != null;
    final userCtrl = TextEditingController(text: user?['Username'] ?? '');
    final nameCtrl = TextEditingController(text: user?['FullName'] ?? '');
    final emailCtrl = TextEditingController(text: user?['Email'] ?? '');
    final phoneCtrl = TextEditingController(text: user?['Phone'] ?? '');
    final passCtrl = TextEditingController();
    int roleId = user?['RoleId'] ?? (_roles.isNotEmpty ? _roles.first['Id'] : 1);
    bool isActive = user?['IsActive'] ?? true;

    showDialog(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: Text(isEdit ? 'Edit User' : 'Create New User'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: userCtrl,
                  enabled: !isEdit,
                  decoration: const InputDecoration(labelText: 'Username *'),
                ),
                TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Full Name *')),
                TextField(controller: emailCtrl, decoration: const InputDecoration(labelText: 'Email')),
                TextField(controller: phoneCtrl, decoration: const InputDecoration(labelText: 'Phone')),
                TextField(
                  controller: passCtrl,
                  obscureText: true,
                  decoration: InputDecoration(labelText: isEdit ? 'New Password (optional)' : 'Password *'),
                ),
                if (_roles.isNotEmpty)
                  DropdownButtonFormField<int>(
                    value: _roles.any((r) => r['Id'] == roleId) ? roleId : _roles.first['Id'],
                    decoration: const InputDecoration(labelText: 'Assigned Role *'),
                    items: _roles.map((r) => DropdownMenuItem<int>(value: r['Id'], child: Text(r['RoleName'] ?? ''))).toList(),
                    onChanged: (v) => setDlgState(() => roleId = v ?? roleId),
                  ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Account Active'),
                  value: isActive,
                  onChanged: (v) => setDlgState(() => isActive = v),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                try {
                  if (isEdit) {
                    await ApiService.updateUser(user['Id'], {
                      'FullName': nameCtrl.text,
                      'Email': emailCtrl.text,
                      'Phone': phoneCtrl.text,
                      'Password': passCtrl.text,
                      'RoleId': roleId,
                      'IsActive': isActive,
                    });
                  } else {
                    await ApiService.createUser({
                      'Username': userCtrl.text,
                      'FullName': nameCtrl.text,
                      'Email': emailCtrl.text,
                      'Phone': phoneCtrl.text,
                      'Password': passCtrl.text,
                      'RoleId': roleId,
                      'IsActive': isActive,
                    });
                  }
                  if (!mounted) return;
                  Navigator.pop(ctx);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(isEdit ? 'User updated!' : 'User created!'), backgroundColor: Colors.green),
                  );
                  _loadAll();
                } catch (e) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(e.toString().replaceFirst('Exception: ', '')), backgroundColor: Colors.red),
                  );
                }
              },
              child: Text(isEdit ? 'Update User' : 'Create User Account'),
            ),
          ],
        ),
      ),
    );
  }
}
