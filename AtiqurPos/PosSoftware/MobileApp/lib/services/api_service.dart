import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class ApiService {
  static const String _tokenKey = 'jwt_token';
  static const String _baseUrlKey = 'api_base_url';
  static const String _userKey = 'user_info';
  static const String _companyKey = 'company_info';

  static String defaultBaseUrl = 'http://103.159.73.66:1100'; // Live Server URL

  static Future<String> getBaseUrl() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_baseUrlKey) ?? defaultBaseUrl;
  }

  static Future<void> setBaseUrl(String url) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_baseUrlKey, url.trim().replaceAll(RegExp(r'/+$'), ''));
  }

  static Future<String?> getToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_tokenKey);
  }

  static Future<void> logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_tokenKey);
    await prefs.remove(_userKey);
  }

  static Future<Map<String, String>> _headers() async {
    final token = await getToken();
    return {
      'Content-Type': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
    };
  }

  static Future<Map<String, dynamic>> login(String username, String password) async {
    final baseUrl = await getBaseUrl();
    final res = await http
        .post(
          Uri.parse('$baseUrl/api/auth/login'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'Username': username, 'Password': password}),
        )
        .timeout(const Duration(seconds: 15));

    if (res.body.isEmpty) {
      throw Exception('Server returned empty response (HTTP ${res.statusCode}). Please ensure the latest PosSoftware is deployed to $baseUrl.');
    }
    dynamic data;
    try {
      data = jsonDecode(res.body);
    } catch (_) {
      throw Exception('Invalid server response (HTTP ${res.statusCode}). Please check server deployment.');
    }
    if (res.statusCode == 200) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_tokenKey, data['Token']);
      await prefs.setString(_userKey, jsonEncode(data['User']));
      await prefs.setString(_companyKey, jsonEncode(data['Company']));
      return data;
    }
    throw Exception(data['message'] ?? 'Login failed (${res.statusCode})');
  }

  static Future<Map<String, dynamic>> getDashboard() async {
    final baseUrl = await getBaseUrl();
    final res = await http.get(Uri.parse('$baseUrl/api/dashboard'), headers: await _headers());
    if (res.statusCode == 200) return jsonDecode(res.body);
    throw Exception('Failed to load dashboard (${res.statusCode})');
  }

  static Future<List<dynamic>> getCategories() async {
    final baseUrl = await getBaseUrl();
    final res = await http.get(Uri.parse('$baseUrl/api/categories'), headers: await _headers());
    if (res.statusCode == 200) return jsonDecode(res.body);
    throw Exception('Failed to load categories');
  }

  static Future<List<dynamic>> getProducts({int? categoryId, String? search}) async {
    final baseUrl = await getBaseUrl();
    final params = <String, String>{};
    if (categoryId != null && categoryId > 0) params['categoryId'] = categoryId.toString();
    if (search != null && search.isNotEmpty) params['search'] = search;
    final uri = Uri.parse('$baseUrl/api/products').replace(queryParameters: params.isEmpty ? null : params);
    final res = await http.get(uri, headers: await _headers());
    if (res.statusCode == 200) return jsonDecode(res.body);
    throw Exception('Failed to load products');
  }

  static Future<List<dynamic>> getCustomers() async {
    final baseUrl = await getBaseUrl();
    final res = await http.get(Uri.parse('$baseUrl/api/customers'), headers: await _headers());
    if (res.statusCode == 200) return jsonDecode(res.body);
    throw Exception('Failed to load customers');
  }

  static Future<List<dynamic>> getSales({String? search}) async {
    final baseUrl = await getBaseUrl();
    final uri = Uri.parse('$baseUrl/api/sales').replace(
      queryParameters: (search != null && search.isNotEmpty) ? {'search': search} : null,
    );
    final res = await http.get(uri, headers: await _headers());
    if (res.statusCode == 200) return jsonDecode(res.body);
    throw Exception('Failed to load sales');
  }

  static Future<Map<String, dynamic>> createSale({
    required int customerId,
    required String paymentMethod,
    required double paidAmount,
    required double extraDiscount,
    bool isPosted = true,
    required List<Map<String, dynamic>> items,
  }) async {
    final baseUrl = await getBaseUrl();
    final res = await http.post(
      Uri.parse('$baseUrl/api/sales'),
      headers: await _headers(),
      body: jsonEncode({
        'CustomerId': customerId,
        'PaymentMethod': paymentMethod,
        'PaidAmount': paidAmount,
        'ExtraDiscount': extraDiscount,
        'IsPosted': isPosted,
        'Items': items,
      }),
    );
    final data = jsonDecode(res.body);
    if (res.statusCode == 200) return data;
    throw Exception(data['message'] ?? 'Failed to create sale');
  }

  static Future<Map<String, dynamic>> updateSale({
    required int id,
    required int customerId,
    required String paymentMethod,
    required double paidAmount,
    required double extraDiscount,
    bool isPosted = true,
    required List<Map<String, dynamic>> items,
  }) async {
    final baseUrl = await getBaseUrl();
    final res = await http.put(
      Uri.parse('$baseUrl/api/sales/$id'),
      headers: await _headers(),
      body: jsonEncode({
        'CustomerId': customerId,
        'PaymentMethod': paymentMethod,
        'PaidAmount': paidAmount,
        'ExtraDiscount': extraDiscount,
        'IsPosted': isPosted,
        'Items': items,
      }),
    );
    final data = jsonDecode(res.body);
    if (res.statusCode == 200) return data;
    throw Exception(data['message'] ?? 'Failed to update sale');
  }

  static Future<String> postSale(int id) async {
    final baseUrl = await getBaseUrl();
    final res = await http.post(Uri.parse('$baseUrl/api/sales/$id/post'), headers: await _headers());
    final data = jsonDecode(res.body);
    if (res.statusCode == 200) return data['Message'] ?? 'Posted!';
    throw Exception(data['message'] ?? 'Failed to post sale');
  }

  static Future<List<dynamic>> getSuppliers() async {
    final baseUrl = await getBaseUrl();
    final res = await http.get(Uri.parse('$baseUrl/api/suppliers'), headers: await _headers());
    if (res.statusCode == 200) return jsonDecode(res.body);
    throw Exception('Failed to load suppliers');
  }

  static Future<List<dynamic>> getPurchases({String? search}) async {
    final baseUrl = await getBaseUrl();
    final uri = Uri.parse('$baseUrl/api/purchases').replace(
      queryParameters: (search != null && search.isNotEmpty) ? {'search': search} : null,
    );
    final res = await http.get(uri, headers: await _headers());
    if (res.statusCode == 200) return jsonDecode(res.body);
    throw Exception('Failed to load purchases');
  }

  static Future<Map<String, dynamic>> createPurchase({
    required int supplierId,
    required double discountAmount,
    required double paidAmount,
    String? notes,
    bool isPosted = true,
    required List<Map<String, dynamic>> items,
  }) async {
    final baseUrl = await getBaseUrl();
    final res = await http.post(
      Uri.parse('$baseUrl/api/purchases'),
      headers: await _headers(),
      body: jsonEncode({
        'SupplierId': supplierId,
        'DiscountAmount': discountAmount,
        'PaidAmount': paidAmount,
        'Notes': notes,
        'IsPosted': isPosted,
        'Items': items,
      }),
    );
    final data = jsonDecode(res.body);
    if (res.statusCode == 200) return data;
    throw Exception(data['message'] ?? 'Failed to create purchase');
  }

  static Future<Map<String, dynamic>> getPurchaseDetail(int id) async {
    final baseUrl = await getBaseUrl();
    final res = await http.get(Uri.parse('$baseUrl/api/purchases/$id'), headers: await _headers());
    if (res.statusCode == 200) return jsonDecode(res.body);
    throw Exception('Failed to load purchase detail');
  }

  static Future<Map<String, dynamic>> updatePurchase({
    required int id,
    required int supplierId,
    required double discountAmount,
    required double paidAmount,
    String? notes,
    bool isPosted = true,
    required List<Map<String, dynamic>> items,
  }) async {
    final baseUrl = await getBaseUrl();
    final res = await http.put(
      Uri.parse('$baseUrl/api/purchases/$id'),
      headers: await _headers(),
      body: jsonEncode({
        'SupplierId': supplierId,
        'DiscountAmount': discountAmount,
        'PaidAmount': paidAmount,
        'Notes': notes,
        'IsPosted': isPosted,
        'Items': items,
      }),
    );
    final data = jsonDecode(res.body);
    if (res.statusCode == 200) return data;
    throw Exception(data['message'] ?? 'Failed to update purchase');
  }

  static Future<String> postPurchase(int id) async {
    final baseUrl = await getBaseUrl();
    final res = await http.post(Uri.parse('$baseUrl/api/purchases/$id/post'), headers: await _headers());
    final data = jsonDecode(res.body);
    if (res.statusCode == 200) return data['Message'] ?? 'Posted!';
    throw Exception(data['message'] ?? 'Failed to post purchase');
  }

  static Future<Map<String, dynamic>> getSaleDetail(int id) async {
    final baseUrl = await getBaseUrl();
    final res = await http.get(Uri.parse('$baseUrl/api/sales/$id'), headers: await _headers());
    if (res.statusCode == 200) return jsonDecode(res.body);
    throw Exception('Failed to load sale detail');
  }

  static Future<List<dynamic>> getUnits() async {
    final baseUrl = await getBaseUrl();
    final res = await http.get(Uri.parse('$baseUrl/api/units'), headers: await _headers());
    if (res.statusCode == 200) return jsonDecode(res.body);
    throw Exception('Failed to load units');
  }

  static Future<void> createCategory(String name, String? desc) async {
    final baseUrl = await getBaseUrl();
    final res = await http.post(
      Uri.parse('$baseUrl/api/categories'),
      headers: await _headers(),
      body: jsonEncode({'Name': name, 'Description': desc}),
    );
    if (res.statusCode != 200) throw Exception('Failed to create category');
  }

  static Future<void> updateCategory(int id, String name, String? desc) async {
    final baseUrl = await getBaseUrl();
    final res = await http.put(
      Uri.parse('$baseUrl/api/categories/$id'),
      headers: await _headers(),
      body: jsonEncode({'Name': name, 'Description': desc}),
    );
    if (res.statusCode != 200) throw Exception('Failed to update category');
  }

  static Future<String> uploadProductImage(String filePath) async {
    final baseUrl = await getBaseUrl();
    final token = await getToken();
    final req = http.MultipartRequest('POST', Uri.parse('$baseUrl/api/products/upload-image'));
    if (token != null) req.headers['Authorization'] = 'Bearer $token';
    req.files.add(await http.MultipartFile.fromPath('file', filePath));
    final streamed = await req.send();
    final res = await http.Response.fromStream(streamed);
    if (res.statusCode == 200) {
      final data = jsonDecode(res.body);
      return data['ImageUrl'] ?? '';
    }
    throw Exception('Failed to upload image');
  }

  static Future<void> createProduct(Map<String, dynamic> payload) async {
    final baseUrl = await getBaseUrl();
    final res = await http.post(
      Uri.parse('$baseUrl/api/products'),
      headers: await _headers(),
      body: jsonEncode(payload),
    );
    if (res.statusCode != 200) throw Exception('Failed to create product');
  }

  static Future<void> updateProduct(int id, Map<String, dynamic> payload) async {
    final baseUrl = await getBaseUrl();
    final res = await http.put(
      Uri.parse('$baseUrl/api/products/$id'),
      headers: await _headers(),
      body: jsonEncode(payload),
    );
    if (res.statusCode != 200) throw Exception('Failed to update product');
  }

  static Future<void> createCustomer(String name, String? phone, String? address) async {
    final baseUrl = await getBaseUrl();
    final res = await http.post(
      Uri.parse('$baseUrl/api/customers'),
      headers: await _headers(),
      body: jsonEncode({'Name': name, 'Phone': phone, 'Address': address}),
    );
    if (res.statusCode != 200) throw Exception('Failed to create customer');
  }

  static Future<void> updateCustomer(int id, String name, String? phone, String? address) async {
    final baseUrl = await getBaseUrl();
    final res = await http.put(
      Uri.parse('$baseUrl/api/customers/$id'),
      headers: await _headers(),
      body: jsonEncode({'Name': name, 'Phone': phone, 'Address': address}),
    );
    if (res.statusCode != 200) throw Exception('Failed to update customer');
  }

  static Future<void> createSupplier(String name, String? phone, String? address) async {
    final baseUrl = await getBaseUrl();
    final res = await http.post(
      Uri.parse('$baseUrl/api/suppliers'),
      headers: await _headers(),
      body: jsonEncode({'Name': name, 'Phone': phone, 'Address': address}),
    );
    if (res.statusCode != 200) throw Exception('Failed to create supplier');
  }

  static Future<void> updateSupplier(int id, String name, String? phone, String? address) async {
    final baseUrl = await getBaseUrl();
    final res = await http.put(
      Uri.parse('$baseUrl/api/suppliers/$id'),
      headers: await _headers(),
      body: jsonEncode({'Name': name, 'Phone': phone, 'Address': address}),
    );
    if (res.statusCode != 200) throw Exception('Failed to update supplier');
  }

  static Future<Map<String, dynamic>> getCompany() async {
    final baseUrl = await getBaseUrl();
    final res = await http.get(Uri.parse('$baseUrl/api/company'), headers: await _headers());
    if (res.statusCode == 200) return jsonDecode(res.body);
    throw Exception('Failed to load company');
  }

  static Future<void> updateCompany(Map<String, dynamic> payload) async {
    final baseUrl = await getBaseUrl();
    final res = await http.put(
      Uri.parse('$baseUrl/api/company'),
      headers: await _headers(),
      body: jsonEncode(payload),
    );
    if (res.statusCode != 200) throw Exception('Failed to update company');
  }

  static Future<List<dynamic>> getUsers() async {
    final baseUrl = await getBaseUrl();
    final res = await http.get(Uri.parse('$baseUrl/api/users'), headers: await _headers());
    if (res.statusCode == 200) return jsonDecode(res.body);
    throw Exception('Failed to load users');
  }

  static Future<void> createUser(Map<String, dynamic> payload) async {
    final baseUrl = await getBaseUrl();
    final res = await http.post(
      Uri.parse('$baseUrl/api/users'),
      headers: await _headers(),
      body: jsonEncode(payload),
    );
    if (res.statusCode != 200) {
      final d = jsonDecode(res.body);
      throw Exception(d['message'] ?? 'Failed to create user');
    }
  }

  static Future<void> updateUser(int id, Map<String, dynamic> payload) async {
    final baseUrl = await getBaseUrl();
    final res = await http.put(
      Uri.parse('$baseUrl/api/users/$id'),
      headers: await _headers(),
      body: jsonEncode(payload),
    );
    if (res.statusCode != 200) {
      final d = jsonDecode(res.body);
      throw Exception(d['message'] ?? 'Failed to update user');
    }
  }

  static Future<Map<String, dynamic>> getSalesReport(DateTime startDate, DateTime endDate) async {
    final baseUrl = await getBaseUrl();
    final uri = Uri.parse('$baseUrl/api/reports/sales').replace(queryParameters: {
      'startDate': startDate.toIso8601String().substring(0, 10),
      'endDate': endDate.toIso8601String().substring(0, 10),
    });
    final res = await http.get(uri, headers: await _headers());
    if (res.statusCode == 200) return jsonDecode(res.body);
    throw Exception('Failed to load sales report');
  }

  static Future<Map<String, dynamic>> getPurchaseReport(DateTime startDate, DateTime endDate) async {
    final baseUrl = await getBaseUrl();
    final uri = Uri.parse('$baseUrl/api/reports/purchases').replace(queryParameters: {
      'startDate': startDate.toIso8601String().substring(0, 10),
      'endDate': endDate.toIso8601String().substring(0, 10),
    });
    final res = await http.get(uri, headers: await _headers());
    if (res.statusCode == 200) return jsonDecode(res.body);
    throw Exception('Failed to load purchase report');
  }

  static Future<Map<String, dynamic>> getPermissions(int? roleId) async {
    final baseUrl = await getBaseUrl();
    final uri = Uri.parse('$baseUrl/api/permissions').replace(
      queryParameters: roleId != null ? {'roleId': '$roleId'} : null,
    );
    final res = await http.get(uri, headers: await _headers());
    if (res.statusCode == 200) return jsonDecode(res.body);
    throw Exception('Failed to load permissions');
  }

  static Future<void> savePermissions(int roleId, List<Map<String, dynamic>> permissions) async {
    final baseUrl = await getBaseUrl();
    final res = await http.post(
      Uri.parse('$baseUrl/api/permissions'),
      headers: await _headers(),
      body: jsonEncode({'RoleId': roleId, 'Permissions': permissions}),
    );
    if (res.statusCode != 200) throw Exception('Failed to save permissions');
  }

  static Future<Map<String, dynamic>?> getCachedBootstrap() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('bootstrap_cache');
    if (raw != null && raw.isNotEmpty) return jsonDecode(raw);
    return null;
  }

  static Future<Map<String, dynamic>> getBootstrap() async {
    final baseUrl = await getBaseUrl();
    final res = await http.get(Uri.parse('$baseUrl/api/bootstrap'), headers: await _headers()).timeout(const Duration(seconds: 15));
    if (res.statusCode == 200) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('bootstrap_cache', res.body);
      return jsonDecode(res.body);
    }
    throw Exception('Failed to sync (${res.statusCode})');
  }
}
