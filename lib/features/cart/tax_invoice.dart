import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';

import '../../core/models/cart_item.dart';
import '../../core/theme.dart';
import '../../core/widgets/app_toast.dart';
import '../../core/widgets/atmospheric_background.dart';
import '../../core/widgets/circle_action_button.dart';
import '../orders/providers/orders_provider.dart';
import '../profile/providers/profile_notifier.dart';
import 'providers/cart_notifier.dart';

String _formatInvoiceDate(DateTime dt) {
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  final hour = dt.hour > 12 ? dt.hour - 12 : (dt.hour == 0 ? 12 : dt.hour);
  return '${dt.day.toString().padLeft(2, '0')} ${months[dt.month - 1]} ${dt.year}, $hour:${dt.minute.toString().padLeft(2, '0')} ${dt.hour >= 12 ? 'PM' : 'AM'}';
}

String _money(int paise) => '₹${(paise / 100).toStringAsFixed(2)}';

Future<File> generateAndSaveInvoicePdf({
  required String invoiceNumber,
  required String storeName,
  required String storeAddress,
  required String storeGstin,
  required String storeMobile,
  required String customerName,
  required String customerMobile,
  required String customerAddress,
  required String paymentMethod,
  required DateTime orderDate,
  required List<OrderItemModel> items,
  required int itemsTotalPaise,
  required int discountPaise,
  required int deliveryFeePaise,
  required int taxPaise,
  required int totalPaise,
}) async {
  final pdf = pw.Document();
  pdf.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(32),
      build: (_) => [
        pw.Center(
          child: pw.Text(
            storeName,
            style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold),
          ),
        ),
        if (storeAddress.isNotEmpty) pw.Center(child: pw.Text(storeAddress)),
        if (storeMobile.isNotEmpty)
          pw.Center(child: pw.Text('Phone: $storeMobile')),
        if (storeGstin.isNotEmpty)
          pw.Center(child: pw.Text('GSTIN: $storeGstin')),
        pw.SizedBox(height: 12),
        pw.Center(
          child: pw.Text(
            'TAX INVOICE',
            style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold),
          ),
        ),
        pw.Divider(),
        pw.Text('Patient Name: $customerName'),
        if (customerMobile.isNotEmpty) pw.Text('Contact No.: $customerMobile'),
        if (customerAddress.isNotEmpty)
          pw.Text('Patient Address: $customerAddress'),
        pw.Text('Invoice No.: $invoiceNumber'),
        pw.Text('Invoice Date & Time: ${_formatInvoiceDate(orderDate)}'),
        pw.Text('Payment Mode: $paymentMethod'),
        pw.SizedBox(height: 14),
        // ignore: deprecated_member_use
        pw.Table.fromTextArray(
          headers: [
            'S.No',
            'Medicine / Item Description',
            'Batch No.',
            'Qty',
            'MRP',
            'Amount',
          ],
          data: [
            for (var i = 0; i < items.length; i++)
              [
                '${i + 1}',
                items[i].name,
                items[i].batchNumber ?? '',
                '${items[i].quantity}',
                (items[i].mrpPaise / 100).toStringAsFixed(2),
                (items[i].lineTotalPaise / 100).toStringAsFixed(2),
              ],
          ],
          headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
          headerDecoration: const pw.BoxDecoration(color: PdfColors.grey300),
          cellPadding: const pw.EdgeInsets.all(5),
        ),
        pw.SizedBox(height: 14),
        pw.Align(
          alignment: pw.Alignment.centerRight,
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            children: [
              _pdfTotal('Gross Amount', itemsTotalPaise),
              if (discountPaise > 0)
                _pdfTotal('Less: Discount', -discountPaise),
              if (deliveryFeePaise > 0)
                _pdfTotal('Delivery Fee', deliveryFeePaise),
              _pdfTotal('Tax (as returned by order API)', taxPaise),
              pw.Divider(),
              _pdfTotal('Net Payable', totalPaise, bold: true),
            ],
          ),
        ),
      ],
    ),
  );

  final bytes = await pdf.save();
  final dir = await getApplicationDocumentsDirectory();
  final cleanInvoice = invoiceNumber.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
  final file = File('${dir.path}/Invoice_$cleanInvoice.pdf');
  await file.writeAsBytes(bytes);
  await Printing.sharePdf(bytes: bytes, filename: 'Invoice_$cleanInvoice.pdf');
  return file;
}

pw.Widget _pdfTotal(String label, int paise, {bool bold = false}) => pw.Padding(
  padding: const pw.EdgeInsets.symmetric(vertical: 2),
  child: pw.Row(
    mainAxisSize: pw.MainAxisSize.min,
    children: [
      pw.Text(
        '$label: ',
        style: pw.TextStyle(
          fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
        ),
      ),
      pw.Text(
        _money(paise),
        style: pw.TextStyle(
          fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
        ),
      ),
    ],
  ),
);

class TaxInvoice extends StatelessWidget {
  final String? orderId;
  final List<CartItem>? items;
  final double? totalPaid;
  final DateTime? orderDate;
  final double? itemsTotal;
  final double? discount;
  final double? deliveryFee;
  final String? couponCode;
  final String? allocatedStore;

  const TaxInvoice({
    super.key,
    this.orderId,
    this.items,
    this.totalPaid,
    this.orderDate,
    this.itemsTotal,
    this.discount,
    this.deliveryFee,
    this.couponCode,
    this.allocatedStore,
  });

  @override
  Widget build(BuildContext context) {
    final profile = context.watch<ProfileNotifier>();
    final orders =
        context.watch<OrdersProvider?>()?.orders ?? const <OrderModel>[];
    final cart = context.watch<CartNotifier>();
    final order =
        orders.cast<OrderModel?>().firstWhere(
          (o) => o != null && (o.orderId == orderId || o.id == orderId),
          orElse: () => null,
        ) ??
        (orderId == null && orders.isNotEmpty ? orders.first : null);

    final invoiceNumber = order?.orderId ?? orderId ?? 'N/A';
    final invoiceDate = order?.createdAt ?? orderDate ?? DateTime.now();
    final storeName = order?.storeName ?? '';
    final storeAddress = order?.storeAddress ?? '';
    final storeGstin = order?.storeGstin ?? '';
    final storeMobile = order?.storeMobile ?? '';
    final customerName =
        order?.contactName ?? (profile.name.isNotEmpty ? profile.name : '');
    final customerMobile = order?.contactMobile ?? '';
    final customerAddress = order?.deliveryAddressText ?? profile.address;

    final invoiceItems = order != null
        ? order.items
        : (items ?? cart.items)
              .map(
                (item) => OrderItemModel(
                  medicineId: item.id,
                  name: item.name,
                  quantity: item.quantity,
                  pricePaise: (item.price * 100).round(),
                  mrpPaise: (item.price * 100).round(),
                  lineTotalPaise: (item.total * 100).round(),
                  isPrescriptionRequired: item.requiresPrescription,
                  pack: item.pack,
                ),
              )
              .toList();

    final itemsPaise =
        order?.itemsTotalPaise ??
        ((itemsTotal ?? cart.itemsTotalPaise / 100) * 100).round();
    final discountAmountPaise =
        order?.discountPaise ?? ((discount ?? 0) * 100).round();
    final deliveryPaise =
        order?.deliveryFeePaise ?? ((deliveryFee ?? 0) * 100).round();
    final taxPaise = order?.taxPaise ?? 0;
    final totalPaise =
        order?.totalPayablePaise ??
        ((totalPaid ?? cart.totalPrice) * 100).round();
    final paymentMethod = order?.paymentMethod ?? '';

    Future<void> download() async {
      try {
        final file = await generateAndSaveInvoicePdf(
          invoiceNumber: invoiceNumber,
          storeName: storeName,
          storeAddress: storeAddress,
          storeGstin: storeGstin,
          storeMobile: storeMobile,
          customerName: customerName,
          customerMobile: customerMobile,
          customerAddress: customerAddress,
          paymentMethod: paymentMethod,
          orderDate: invoiceDate,
          items: invoiceItems,
          itemsTotalPaise: itemsPaise,
          discountPaise: discountAmountPaise,
          deliveryFeePaise: deliveryPaise,
          taxPaise: taxPaise,
          totalPaise: totalPaise,
        );
        if (context.mounted)
          AppToast.success(context, 'Invoice saved to ${file.path}');
      } catch (e) {
        if (context.mounted)
          AppToast.error(context, 'Failed to save invoice: $e');
      }
    }

    return Scaffold(
      backgroundColor: AppTheme.background,
      body: Column(
        children: [
          PharmaSubpageHeader(
            title: 'Tax Invoice',
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircleActionButton(
                  icon: Icons.share_outlined,
                  tooltip: 'Share Invoice',
                  size: 38,
                  iconSize: 19,
                  onTap: download,
                ),
                const SizedBox(width: 8),
                CircleActionButton(
                  icon: Icons.picture_as_pdf_outlined,
                  tooltip: 'Download PDF',
                  size: 38,
                  iconSize: 19,
                  iconColor: AppTheme.primaryDark,
                  onTap: download,
                ),
              ],
            ),
          ),
          Expanded(
            child: AppTheme.constrainWidth(
              ListView(
                padding: EdgeInsets.fromLTRB(
                  AppTheme.horizontalPadding(context),
                  8,
                  AppTheme.horizontalPadding(context),
                  20,
                ),
                children: [
                  Card(
                    color: Colors.white,
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Center(
                            child: Text(
                              storeName,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 19,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          if (storeAddress.isNotEmpty)
                            Center(
                              child: Text(storeAddress, textAlign: TextAlign.center),
                            ),
                          if (storeMobile.isNotEmpty)
                            Center(child: Text('Phone: $storeMobile')),
                          if (storeGstin.isNotEmpty)
                            Center(child: Text('GSTIN: $storeGstin')),
                          const Divider(height: 28),
                          const Center(
                            child: Text(
                              'TAX INVOICE',
                              style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  _invoiceDetail('Patient Name', customerName),
                  if (customerMobile.isNotEmpty)
                    _invoiceDetail('Contact No.', customerMobile),
                  if (customerAddress.isNotEmpty)
                    _invoiceDetail('Patient Address', customerAddress),
                  _invoiceDetail('Invoice No.', invoiceNumber),
                  _invoiceDetail(
                    'Invoice Date & Time',
                    _formatInvoiceDate(invoiceDate),
                  ),
                  _invoiceDetail('Payment Mode', paymentMethod),
                  const Divider(height: 26),
                  const Text(
                    'Medicine / Item Details',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                  const SizedBox(height: 8),
                  for (var i = 0; i < invoiceItems.length; i++)
                    _invoiceItem(i + 1, invoiceItems[i]),
                  const Divider(height: 20),
                  _invoiceTotal('Gross Amount', itemsPaise),
                  if (discountAmountPaise > 0)
                    _invoiceTotal('Less: Discount', -discountAmountPaise),
                  if (deliveryPaise > 0)
                    _invoiceTotal('Delivery Fee', deliveryPaise),
                  _invoiceTotal('Tax', taxPaise),
                  const Divider(height: 14),
                  _invoiceTotal('Net Payable', totalPaise, bold: true),
                ],
              ),
            ),
          ),
                ],
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: PharmaFloatingBottomBar(
        child: SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            onPressed: download,
            style: ElevatedButton.styleFrom(
              minimumSize: const Size(double.infinity, 52),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(26),
              ),
            ),
            icon: const Icon(Icons.download_outlined),
            label: const Text('Download Invoice'),
          ),
        ),
      ),
    );
  }
}

Widget _invoiceDetail(String label, String value) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 2),
  child: Text('$label: $value'),
);

Widget _invoiceItem(int index, OrderItemModel item) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 6),
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        '$index. ${item.name}',
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      Text(
        'Batch: ${item.batchNumber ?? '—'}  |  Qty: ${item.quantity}  |  MRP: ${_money(item.mrpPaise)}  |  Amount: ${_money(item.lineTotalPaise)}',
      ),
    ],
  ),
);

Widget _invoiceTotal(String label, int paise, {bool bold = false}) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 3),
  child: Row(
    mainAxisAlignment: MainAxisAlignment.spaceBetween,
    children: [
      Text(
        label,
        style: TextStyle(
          fontWeight: bold ? FontWeight.bold : FontWeight.normal,
        ),
      ),
      Text(
        _money(paise),
        style: TextStyle(
          fontWeight: bold ? FontWeight.bold : FontWeight.normal,
        ),
      ),
    ],
  ),
);
