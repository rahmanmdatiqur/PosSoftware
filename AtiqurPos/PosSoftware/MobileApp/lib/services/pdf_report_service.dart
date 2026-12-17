import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

class PdfReportService {
  static final _dateFmt = DateFormat('yyyy-MM-dd hh:mm a');

  static pw.Widget _buildHeader(Map<String, dynamic>? company, String title, String subtitle) {
    final name = company?['CompanyName'] ?? 'ASM ENTERPRISE';
    final addr = company?['Address'] ?? '';
    final phone = company?['Phone'] ?? '';
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(name, style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold, color: PdfColors.blue900)),
                if (addr.toString().isNotEmpty) pw.Text(addr, style: const pw.TextStyle(fontSize: 9)),
                if (phone.toString().isNotEmpty) pw.Text('Phone: $phone', style: const pw.TextStyle(fontSize: 9)),
              ],
            ),
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                pw.Text(title, style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
                pw.Text(subtitle, style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
              ],
            ),
          ],
        ),
        pw.SizedBox(height: 6),
        pw.Divider(thickness: 1.5, color: PdfColors.black),
        pw.SizedBox(height: 6),
      ],
    );
  }

  static pw.Widget _buildFooter(Map<String, dynamic>? company) {
    final name = company?['CompanyName'] ?? 'ASM ENTERPRISE';
    return pw.Column(
      children: [
        pw.Divider(thickness: 1, color: PdfColors.grey600),
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text('Imported By: Sordar Enterprise', style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold)),
            pw.Text(name, style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold)),
          ],
        ),
      ],
    );
  }

  static Future<void> printSaleInvoice(Map<String, dynamic>? company, Map<String, dynamic> sale) async {
    final doc = pw.Document();
    final items = (sale['Items'] as List<dynamic>? ?? []);
    final invNo = sale['InvoiceNumber'] ?? 'Invoice';

    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(18),
        build: (ctx) => pw.Container(
          decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.black, width: 1.2)),
          padding: const pw.EdgeInsets.all(16),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              _buildHeader(company, 'INVOICE: $invNo', 'Date: ${sale['SaleDate']?.toString().substring(0, 10) ?? ''}'),
              pw.Text('Customer: ${sale['CustomerName'] ?? 'Walk-in'}   |   Payment: ${sale['PaymentMethod'] ?? 'Cash'}',
                  style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold)),
              pw.SizedBox(height: 10),
              pw.TableHelper.fromTextArray(
                headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9, color: PdfColors.white),
                headerDecoration: const pw.BoxDecoration(color: PdfColors.blue900),
                cellStyle: const pw.TextStyle(fontSize: 9),
                headers: ['SL', 'Item', 'Qty', 'Rate', 'Disc', 'Total'],
                data: List.generate(items.length, (i) {
                  final it = items[i];
                  return [
                    '${i + 1}',
                    '${it['ProductName']}',
                    '${it['Quantity']}',
                    '${it['UnitPrice']}',
                    '${it['DiscountAmount']}',
                    '${it['TotalAmount']}',
                  ];
                }),
              ),
              pw.SizedBox(height: 12),
              pw.Align(
                alignment: pw.Alignment.centerRight,
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Text('SubTotal: ${sale['SubTotal']}', style: const pw.TextStyle(fontSize: 10)),
                    pw.SizedBox(height: 2),
                    pw.Text('Discount: ${sale['DiscountAmount']}', style: const pw.TextStyle(fontSize: 10)),
                    pw.SizedBox(height: 2),
                    pw.Text('Payable: ${sale['FinalPayable']}', style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
                    pw.SizedBox(height: 2),
                    pw.Text('Paid: ${sale['PaidAmount']}', style: const pw.TextStyle(fontSize: 10)),
                    pw.SizedBox(height: 2),
                    pw.Text('Dues: ${sale['DuesAmount']}', style: const pw.TextStyle(fontSize: 10)),
                  ],
                ),
              ),
              pw.Spacer(),
              _buildFooter(company),
            ],
          ),
        ),
      ),
    );

    await Printing.layoutPdf(name: '$invNo.pdf', onLayout: (_) => doc.save());
  }

  static Future<void> printStockReport(Map<String, dynamic>? company, List<dynamic> products, String categoryName) async {
    final doc = pw.Document();
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(18),
        header: (_) => _buildHeader(company, 'CURRENT STOCK REPORT', 'Category: $categoryName'),
        footer: (_) => _buildFooter(company),
        build: (_) => [
          pw.TableHelper.fromTextArray(
            headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 8, color: PdfColors.white),
            headerDecoration: const pw.BoxDecoration(color: PdfColors.blue900),
            cellStyle: const pw.TextStyle(fontSize: 8),
            headers: ['SL', 'Code', 'Product Name', 'Category', 'Cost', 'Sell', 'MRP', 'Stock'],
            data: List.generate(products.length, (i) {
              final p = products[i];
              return [
                '${i + 1}',
                '${p['SKU']}',
                '${p['Name']}',
                '${p['CategoryName']}',
                '${p['CostPrice']}',
                '${p['SellingPrice']}',
                '${p['MRP']}',
                '${p['CurrentStock']}',
              ];
            }),
          ),
        ],
      ),
    );

    await Printing.layoutPdf(name: 'StockReport_$categoryName.pdf', onLayout: (_) => doc.save());
  }

  static Future<void> printSalesSummaryReport(Map<String, dynamic>? company, Map<String, dynamic> report) async {
    final doc = pw.Document();
    final sales = (report['Sales'] as List<dynamic>? ?? []);
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(18),
        header: (_) => _buildHeader(company, 'SALES SUMMARY REPORT', 'Total Orders: ${report['TotalOrders']} | Net Sales: ${report['TotalSales']}'),
        footer: (_) => _buildFooter(company),
        build: (_) => [
          pw.TableHelper.fromTextArray(
            headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 8, color: PdfColors.white),
            headerDecoration: const pw.BoxDecoration(color: PdfColors.blue900),
            cellStyle: const pw.TextStyle(fontSize: 8),
            headers: ['SL', 'Invoice No', 'Date', 'Customer', 'Method', 'Disc', 'Payable', 'Paid'],
            data: List.generate(sales.length, (i) {
              final s = sales[i];
              return [
                '${i + 1}',
                '${s['InvoiceNumber']}',
                '${s['SaleDate']?.toString().substring(0, 10) ?? ''}',
                '${s['CustomerName']}',
                '${s['PaymentMethod']}',
                '${s['DiscountAmount']}',
                '${s['FinalPayable']}',
                '${s['PaidAmount']}',
              ];
            }),
          ),
        ],
      ),
    );

    await Printing.layoutPdf(name: 'SalesReport.pdf', onLayout: (_) => doc.save());
  }

  static Future<void> printPurchaseInvoice(Map<String, dynamic>? company, Map<String, dynamic> purchase) async {
    final doc = pw.Document();
    final items = (purchase['Items'] as List<dynamic>? ?? []);
    final purNo = purchase['PurchaseNo'] ?? 'Purchase';

    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(18),
        build: (ctx) => pw.Container(
          decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.black, width: 1.2)),
          padding: const pw.EdgeInsets.all(16),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              _buildHeader(company, 'PURCHASE: $purNo', 'Date: ${purchase['PurchaseDate']?.toString().substring(0, 10) ?? ''}'),
              pw.Text('Supplier: ${purchase['SupplierName'] ?? 'Supplier'}',
                  style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold)),
              pw.SizedBox(height: 10),
              pw.TableHelper.fromTextArray(
                headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9, color: PdfColors.white),
                headerDecoration: const pw.BoxDecoration(color: PdfColors.blue900),
                cellStyle: const pw.TextStyle(fontSize: 9),
                headers: ['SL', 'Item', 'Qty', 'Cost', 'Total'],
                data: List.generate(items.length, (i) {
                  final it = items[i];
                  return [
                    '${i + 1}',
                    '${it['ProductName']}',
                    '${it['Quantity']}',
                    '${it['UnitPrice']}',
                    '${it['TotalAmount']}',
                  ];
                }),
              ),
              pw.SizedBox(height: 12),
              pw.Align(
                alignment: pw.Alignment.centerRight,
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Text('SubTotal: ${purchase['SubTotal']}', style: const pw.TextStyle(fontSize: 10)),
                    pw.SizedBox(height: 2),
                    pw.Text('Discount: ${purchase['DiscountAmount']}', style: const pw.TextStyle(fontSize: 10)),
                    pw.SizedBox(height: 2),
                    pw.Text('Net Total: ${purchase['TotalAmount']}', style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
                    pw.SizedBox(height: 2),
                    pw.Text('Paid: ${purchase['PaidAmount']}', style: const pw.TextStyle(fontSize: 10)),
                    pw.SizedBox(height: 2),
                    pw.Text('Due: ${purchase['DueAmount']}', style: const pw.TextStyle(fontSize: 10)),
                  ],
                ),
              ),
              pw.Spacer(),
              _buildFooter(company),
            ],
          ),
        ),
      ),
    );

    await Printing.layoutPdf(name: '$purNo.pdf', onLayout: (_) => doc.save());
  }

  static Future<void> printPurchaseSummaryReport(Map<String, dynamic>? company, Map<String, dynamic> report) async {
    final doc = pw.Document();
    final purchases = (report['Purchases'] as List<dynamic>? ?? []);
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(18),
        header: (_) => _buildHeader(company, 'PURCHASE SUMMARY REPORT', 'Total Orders: ${report['TotalOrders']} | Net Purchase: ${report['TotalAmount']}'),
        footer: (_) => _buildFooter(company),
        build: (_) => [
          pw.TableHelper.fromTextArray(
            headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 8, color: PdfColors.white),
            headerDecoration: const pw.BoxDecoration(color: PdfColors.blue900),
            cellStyle: const pw.TextStyle(fontSize: 8),
            headers: ['SL', 'Purchase No', 'Date', 'Supplier', 'Qty', 'Disc', 'Total', 'Paid'],
            data: List.generate(purchases.length, (i) {
              final p = purchases[i];
              return [
                '${i + 1}',
                '${p['PurchaseNo']}',
                '${p['PurchaseDate']?.toString().substring(0, 10) ?? ''}',
                '${p['SupplierName']}',
                '${p['TotalQty']}',
                '${p['DiscountAmount']}',
                '${p['TotalAmount']}',
                '${p['PaidAmount']}',
              ];
            }),
          ),
        ],
      ),
    );

    await Printing.layoutPdf(name: 'PurchaseReport.pdf', onLayout: (_) => doc.save());
  }
}
