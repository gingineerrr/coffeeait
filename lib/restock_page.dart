import 'dart:convert';
import 'dart:io';
import 'package:flutter/cupertino.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:connectivity_plus/connectivity_plus.dart';

// Network Helper Class
class NetworkHelper {
  static Future<bool> hasInternetConnection() async {
    try {
      final connectivityResult = await Connectivity().checkConnectivity();
      if (connectivityResult == ConnectivityResult.none) {
        return false;
      }

      // Additional check by trying to reach a reliable host
      final result = await InternetAddress.lookup('google.com');
      return result.isNotEmpty && result[0].rawAddress.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  static void showNoInternetDialog(BuildContext context, bool isDarkMode) {
    showCupertinoDialog(
      context: context,
      builder: (_) => CupertinoTheme(
        data: CupertinoThemeData(
          brightness: isDarkMode ? Brightness.dark : Brightness.light,
        ),
        child: CupertinoAlertDialog(
          title: const Text('No Internet Connection'),
          content: const Text('Please check your internet connection and try again.'),
          actions: [
            CupertinoDialogAction(
              child: const Text('OK'),
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      ),
    );
  }
}

class RestockPage extends StatefulWidget {
  final bool isDarkMode;
  final String? serverIP; // Made optional since you're using Supabase

  /// Optional callback invoked after a successful restock so parent pages can refresh.
  final VoidCallback? onRestocked;

  const RestockPage({
    super.key,
    required this.isDarkMode,
    this.serverIP, // Made optional
    this.onRestocked,
  });

  @override
  State<RestockPage> createState() => _RestockPageState();
}

class _RestockPageState extends State<RestockPage> {
  List<Map<String, dynamic>> products = [];
  bool isLoading = true;

  @override
  void initState() {
    super.initState();
    _initializeRestock();
  }

  Future<void> _initializeRestock() async {
    final hasInternet = await NetworkHelper.hasInternetConnection();
    if (!hasInternet && mounted) {
      setState(() => isLoading = false);
      NetworkHelper.showNoInternetDialog(context, widget.isDarkMode);
      return;
    }
    fetchOutOfStockProducts();
  }

  Future<void> fetchOutOfStockProducts() async {
    final hasInternet = await NetworkHelper.hasInternetConnection();
    if (!hasInternet && mounted) {
      setState(() => isLoading = false);
      NetworkHelper.showNoInternetDialog(context, widget.isDarkMode);
      return;
    }

    setState(() => isLoading = true);
    try {
      // Query for products with stock = 0 (changed from quantity to stock)
      final response = await Supabase.instance.client
          .from('product')
          .select('*')
          .eq('stock', 0); // Changed from 'quantity' to 'stock'

      setState(() {
        // Properly map the response to ensure correct data types
        products = response.map<Map<String, dynamic>>((item) => {
          'id': item['id'],
          'name': item['name'] ?? '',
          'price': (item['price'] as num?)?.toDouble() ?? 0.0,
          'stock': item['stock'] as int? ?? 0, // Use 'stock' consistently
          'category': item['category'] ?? 'Uncategorized',
        }).toList();
      });
    } catch (e) {
      debugPrint("Error fetching products: $e");
    }
    setState(() => isLoading = false);
  }

  Future<void> restockProduct(int productId, int quantity) async {
    final hasInternet = await NetworkHelper.hasInternetConnection();
    if (!hasInternet && mounted) {
      NetworkHelper.showNoInternetDialog(context, widget.isDarkMode);
      return;
    }

    try {
      // Get current stock first (changed from quantity to stock)
      final currentProduct = await Supabase.instance.client
          .from('product')
          .select('stock') // Changed from 'quantity' to 'stock'
          .eq('id', productId)
          .single();

      final currentStock = currentProduct['stock'] as int;
      final newStock = currentStock + quantity;

      // Update stock (changed from quantity to stock)
      await Supabase.instance.client
          .from('product')
          .update({'stock': newStock}) // Changed from 'quantity' to 'stock'
          .eq('id', productId);

      // Show success message using Cupertino dialog instead of SnackBar
      _showSuccess('Product restocked successfully!');

      // Call the callback to refresh ProductPage (with null check)
      widget.onRestocked?.call();

      // Refresh the restock page data
      await fetchOutOfStockProducts();

      setState(() {});
    } catch (e) {
      // Handle error
      debugPrint('Restock error: $e');
      _showError('Network error occurred. Please try again.');
    }
  }

  void _showSuccess(String message) {
    if (!mounted) return;
    showCupertinoDialog(
      context: context,
      builder: (_) => CupertinoTheme(
        data: CupertinoThemeData(
          brightness: widget.isDarkMode ? Brightness.dark : Brightness.light,
        ),
        child: CupertinoAlertDialog(
          title: const Text("Success"),
          content: Text(message),
          actions: [
            CupertinoDialogAction(
              child: const Text("OK"),
              onPressed: () => Navigator.pop(context),
            ),
          ],
        ),
      ),
    );
  }

  void _showError(String message) {
    if (!mounted) return;
    showCupertinoDialog(
      context: context,
      builder: (_) => CupertinoTheme(
        data: CupertinoThemeData(
          brightness: widget.isDarkMode ? Brightness.dark : Brightness.light,
        ),
        child: CupertinoAlertDialog(
          title: const Text("Error"),
          content: Text(message),
          actions: [
            CupertinoDialogAction(
              child: const Text("OK"),
              onPressed: () => Navigator.pop(context),
            ),
          ],
        ),
      ),
    );
  }

  void showRestockDialog(int productId, String productName) {
    final controller = TextEditingController();
    showCupertinoDialog(
      context: context,
      builder: (_) => CupertinoTheme(
        data: CupertinoThemeData(
          brightness: widget.isDarkMode ? Brightness.dark : Brightness.light,
        ),
        child: CupertinoAlertDialog(
          title: Text("Restock ${productName.isNotEmpty ? productName : 'Product'}"),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text("Enter quantity to add:"),
              const SizedBox(height: 8),
              CupertinoTextField(
                controller: controller,
                keyboardType: TextInputType.number,
                placeholder: "e.g. 10",
              ),
            ],
          ),
          actions: [
            CupertinoDialogAction(
              child: const Text("Cancel"),
              onPressed: () => Navigator.pop(context),
            ),
            CupertinoDialogAction(
              child: const Text("Restock"),
              onPressed: () {
                final qty = int.tryParse(controller.text) ?? 0;
                Navigator.pop(context);
                if (qty > 0) {
                  restockProduct(productId, qty);
                } else {
                  _showError("Please enter a valid quantity greater than 0");
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  Map<String, List<dynamic>> _groupOutOfStockByCategory() {
    final Map<String, List<dynamic>> grouped = {};

    // Filter products with stock = 0 (simplified logic)
    final filtered = products.where((p) => p['stock'] == 0).toList();

    for (var p in filtered) {
      final cat = p['category'] as String;
      grouped.putIfAbsent(cat, () => []).add(p);
    }
    return grouped;
  }

  @override
  Widget build(BuildContext context) {
    final grouped = _groupOutOfStockByCategory();
    final isEmpty = grouped.isEmpty;

    return CupertinoPageScaffold(
      backgroundColor: widget.isDarkMode ? const Color(0xFF18392B) : CupertinoColors.systemBackground,
      navigationBar: CupertinoNavigationBar(
        middle: const Text("Restock Page"),
        backgroundColor: const Color(0xFF18392B),
        trailing: CupertinoButton(
          padding: EdgeInsets.zero,
          child: const Icon(CupertinoIcons.refresh),
          onPressed: _initializeRestock,
        ),
      ),
      child: SafeArea(
        child: isLoading
            ? const Center(child: CupertinoActivityIndicator())
            : isEmpty
            ? Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                CupertinoIcons.checkmark_circle,
                size: 64,
                color: CupertinoColors.systemGreen,
              ),
              const SizedBox(height: 16),
              Text(
                "All products are stocked!",
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: widget.isDarkMode ? CupertinoColors.white : CupertinoColors.black,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                "No products need restocking at the moment.",
                style: TextStyle(
                  color: widget.isDarkMode ? CupertinoColors.systemGrey : CupertinoColors.systemGrey2,
                ),
              ),
            ],
          ),
        )
            : CustomScrollView(
          slivers: [
            CupertinoSliverRefreshControl(
              onRefresh: _initializeRestock,
            ),
            SliverList(
              delegate: SliverChildBuilderDelegate(
                    (context, index) {
                  final category = grouped.keys.elementAt(index);
                  final list = grouped[category]!;

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
                        child: Text(
                          category,
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: widget.isDarkMode ? CupertinoColors.white : CupertinoColors.black,
                          ),
                        ),
                      ),
                      ...list.map((product) {
                        final id = product['id'] as int;
                        final name = product['name'] as String;
                        final price = product['price'] as double;
                        final stock = product['stock'] as int;

                        return CupertinoListTile(
                          title: Text(
                            name.isNotEmpty ? name : "Unnamed",
                            style: TextStyle(
                              color: widget.isDarkMode ? CupertinoColors.white : CupertinoColors.black,
                            ),
                          ),
                          subtitle: Text(
                            "Stock: $stock    ₱${price.toStringAsFixed(2)}",
                            style: TextStyle(
                              color: widget.isDarkMode ? CupertinoColors.systemGrey : CupertinoColors.systemGrey2,
                            ),
                          ),
                          trailing: CupertinoButton(
                            padding: EdgeInsets.zero,
                            child: const Icon(
                              CupertinoIcons.add_circled,
                              color: CupertinoColors.systemGreen,
                            ),
                            onPressed: id > 0 ? () =>
                                showRestockDialog(id, name) : null,
                          ),
                          isDarkMode: widget.isDarkMode,
                        );
                      }).toList(),
                    ],
                  );
                },
                childCount: grouped.length,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Simple Cupertino-styled ListTile with dark mode support
class CupertinoListTile extends StatelessWidget {
  final Widget title;
  final Widget? subtitle;
  final Widget? trailing;
  final bool isDarkMode;

  const CupertinoListTile({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
    this.isDarkMode = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: isDarkMode ? CupertinoColors.systemGrey : CupertinoColors.systemGrey4,
            width: 0.5,
          ),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DefaultTextStyle(
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: isDarkMode ? CupertinoColors.white : CupertinoColors.black,
                  ),
                  child: title,
                ),
                if (subtitle != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: DefaultTextStyle(
                      style: TextStyle(
                        fontSize: 14,
                        color: isDarkMode ? CupertinoColors.systemGrey : CupertinoColors.systemGrey2,
                      ),
                      child: subtitle!,
                    ),
                  ),
              ],
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}