import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

class InvoiceHelper {
  static Future<void> shareOrDownloadInvoice(Map order, Map user) async {
    final pdf = pw.Document();
    int total = (order['price'] ?? 0) as int;
    int deposit = (order['deposit_amount'] ?? 0) as int;
    int base = total - deposit;
    String mode = (order['mode'] ?? '').toString().replaceAll('•', '|');
    String status = (order['return_status'] == 'Purchased' && mode.startsWith('Rent')) ? 'Active' : '${order['return_status'] ?? 'Confirmed'}';
    final teal = PdfColor.fromHex('#00796B');
    final border = pw.TableBorder.all(color: PdfColor.fromHex('#CCCCCC'));

    pw.Widget cell(String t, {bool bold = false, bool white = false, pw.TextAlign align = pw.TextAlign.left}) => pw.Padding(
      padding: const pw.EdgeInsets.all(6),
      child: pw.Text(t, textAlign: align, style: pw.TextStyle(fontSize: 9.5, fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal, color: white ? PdfColors.white : PdfColors.black)),
    );

    pdf.addPage(
      pw.Page(
        margin: const pw.EdgeInsets.all(28),
        build: (_) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Center(
              child: pw.Column(children: [
                pw.Text('FLEXIHOME STORE', style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold, color: teal)),
                pw.Text('Buy & Rent Furniture & Appliances | Mumbai, Maharashtra', style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700)),
                pw.SizedBox(height: 10),
                pw.Container(
                  padding: const pw.EdgeInsets.symmetric(horizontal: 16, vertical: 5),
                  decoration: pw.BoxDecoration(border: pw.Border.all(color: teal, width: 1.5)),
                  child: pw.Text('TAX INVOICE / RENTAL BILL', style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
                ),
              ]),
            ),
            pw.SizedBox(height: 16),
            pw.Table(border: border, children: [
              pw.TableRow(children: [
                cell('Invoice No: FH/2026/${order['id']}\nOrder Date: ${order['order_date'] ?? ''}\nOrder Status: $status'),
                cell('Billed To: ${user['name']}\nMobile: +91 ${user['mobile']} | ${user['email']}\nAddress: ${order['address'] ?? ''}'),
              ]),
            ]),
            pw.SizedBox(height: 14),
            pw.Table(
              border: border,
              columnWidths: {0: const pw.FixedColumnWidth(42), 1: const pw.FlexColumnWidth(3), 2: const pw.FixedColumnWidth(72), 3: const pw.FixedColumnWidth(68), 4: const pw.FixedColumnWidth(78)},
              children: [
                pw.TableRow(decoration: pw.BoxDecoration(color: teal), children: [
                  cell('S.No', bold: true, white: true, align: pw.TextAlign.center),
                  cell('Item & Plan Details', bold: true, white: true),
                  cell('Base Charge', bold: true, white: true, align: pw.TextAlign.right),
                  cell('Deposit', bold: true, white: true, align: pw.TextAlign.right),
                  cell('Total (Rs.)', bold: true, white: true, align: pw.TextAlign.right),
                ]),
                pw.TableRow(children: [
                  cell('1', align: pw.TextAlign.center),
                  cell('${order['title']}\n($mode)'),
                  cell('Rs. $base', align: pw.TextAlign.right),
                  cell('Rs. $deposit', align: pw.TextAlign.right),
                  cell('Rs. $total', bold: true, align: pw.TextAlign.right),
                ]),
              ],
            ),
            pw.SizedBox(height: 12),
            pw.Align(
              alignment: pw.Alignment.centerRight,
              child: pw.SizedBox(
                width: 230,
                child: pw.Table(border: border, children: [
                  pw.TableRow(children: [cell('Gross Amount:'), cell('Rs. $base', align: pw.TextAlign.right)]),
                  pw.TableRow(children: [cell('Security Deposit:'), cell('Rs. $deposit', align: pw.TextAlign.right)]),
                  pw.TableRow(decoration: pw.BoxDecoration(color: teal), children: [cell('GRAND TOTAL:', bold: true, white: true), cell('Rs. $total', bold: true, white: true, align: pw.TextAlign.right)]),
                ]),
              ),
            ),
            pw.Spacer(),
            pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
              pw.Container(
                width: 300,
                decoration: pw.BoxDecoration(color: PdfColor.fromHex('#F4F6F8')),
                child: cell('Terms & Conditions:\n1. Security deposit is 100% refundable upon item return.\n2. Extended rental days are billed at standard daily rates.'),
              ),
              pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
                pw.Text('For FLEXIHOME STORE', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 10)),
                pw.SizedBox(height: 20),
                pw.Text('Authorized Signatory', style: const pw.TextStyle(fontSize: 9.5, color: PdfColors.grey700)),
              ]),
            ]),
            pw.Divider(color: PdfColor.fromHex('#CCCCCC')),
            pw.Center(child: pw.Text('Thank you for shopping & renting with FlexiHome! Computer generated invoice.', style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey600))),
          ],
        ),
      ),
    );

    await Printing.sharePdf(bytes: await pdf.save(), filename: 'FlexiHome_Invoice_${order['id']}.pdf');
  }
}