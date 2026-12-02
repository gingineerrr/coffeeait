import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/cupertino.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:connectivity_plus/connectivity_plus.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Supabase.initialize(
    url: 'https://qrweduoycguhpwkzobdu.supabase.co',
    anonKey: 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InFyd2VkdW95Y2d1aHB3a3pvYmR1Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3NTc3MjU0ODgsImV4cCI6MjA3MzMwMTQ4OH0.09SAT1OhKGcDkESpu_KOen4snrQItV9vCeVS-fNzpHM',
  );

  // Initialize network monitoring
  NetworkHelper.initialize();

  runApp(const MyApp());
}

final supabase = Supabase.instance.client;

class NetworkHelper {
  static bool _isConnected = true;
  static final List<VoidCallback> _reconnectionCallbacks = [];
  static bool _isMonitoring = false;

  // Initialize network monitoring
  static void initialize() {
    if (!_isMonitoring) {
      _isMonitoring = true;
      _startMonitoring();
    }
  }

  static void _startMonitoring() async {
    while (_isMonitoring) {
      bool wasConnected = _isConnected;
      _isConnected = await hasInternetConnection();

      // If we were disconnected and now connected, trigger reconnection callbacks
      if (!wasConnected && _isConnected) {
        print('Network reconnected - triggering callbacks');
        for (final callback in _reconnectionCallbacks) {
          try {
            callback();
          } catch (e) {
            print('Error in reconnection callback: $e');
          }
        }
      }

      // Wait 3 seconds before next check
      await Future.delayed(const Duration(seconds: 3));
    }
  }

  // Dispose of the network monitoring
  static void dispose() {
    _isMonitoring = false;
    _reconnectionCallbacks.clear();
  }

  // Register a callback to be called when network reconnects
  static void registerReconnectionCallback(VoidCallback callback) {
    if (!_reconnectionCallbacks.contains(callback)) {
      _reconnectionCallbacks.add(callback);
    }
  }

  // Unregister a callback
  static void unregisterReconnectionCallback(VoidCallback callback) {
    _reconnectionCallbacks.remove(callback);
  }

  // Replace the entire hasInternetConnection method with this simpler version:

  static Future<bool> hasInternetConnection() async {
    try {
      // First, check basic connectivity
      final connectivityResult = await Connectivity().checkConnectivity();
      final resultString = connectivityResult.toString();

      // If connectivity shows none, definitely no internet
      if (resultString.contains('none')) {
        return false;
      }

      // If we have wifi, mobile, or ethernet connection, assume we have internet
      // This avoids false negatives from slow DNS lookups
      if (resultString.contains('wifi') ||
          resultString.contains('mobile') ||
          resultString.contains('ethernet')) {
        return true;
      }

      // As a fallback, try a quick DNS lookup (but don't rely on it heavily)
      try {
        final result = await InternetAddress.lookup('google.com')
            .timeout(const Duration(seconds: 2));
        return result.isNotEmpty;
      } catch (_) {
        // If DNS fails but we have connectivity, assume internet is available
        // This prevents false negatives from DNS issues
        return true;
      }

    } catch (_) {
      // If everything fails, assume we have internet to avoid blocking the user
      return true;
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
          content: const Text('Please check your internet connection. The app will automatically retry when connection is restored.'),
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

  // Get current connection status
  static bool get isConnected => _isConnected;
}

// ------------------- NETWORK AWARE MIXIN -------------------
mixin NetworkAware<T extends StatefulWidget> on State<T> {
  late VoidCallback _reconnectionCallback;

  @override
  void initState() {
    super.initState();
    _reconnectionCallback = () {
      if (mounted) {
        onNetworkReconnected();
      }
    };
    NetworkHelper.registerReconnectionCallback(_reconnectionCallback);
  }

  @override
  void dispose() {
    NetworkHelper.unregisterReconnectionCallback(_reconnectionCallback);
    super.dispose();
  }

  // Override this method in your widgets to handle reconnection
  void onNetworkReconnected() {
    // Default implementation - override in your widgets
    print('Network reconnected in ${widget.runtimeType}');
  }
}

// ------------------- CONNECTION STATUS WIDGET -------------------
class ConnectionStatusWidget extends StatefulWidget {
  final bool isDarkMode;

  const ConnectionStatusWidget({
    super.key,
    required this.isDarkMode,
  });

  @override
  State<ConnectionStatusWidget> createState() => _ConnectionStatusWidgetState();
}

class _ConnectionStatusWidgetState extends State<ConnectionStatusWidget> with NetworkAware<ConnectionStatusWidget> {
  bool _isConnected = true;
  bool _showStatus = false;

  @override
  void initState() {
    super.initState();
    _checkInitialConnection();
  }

  Future<void> _checkInitialConnection() async {
    final connected = await NetworkHelper.hasInternetConnection();
    if (mounted) {
      setState(() {
        _isConnected = connected;
        _showStatus = !connected; // Only show when disconnected initially
      });
    }
  }

  @override
  void onNetworkReconnected() {
    super.onNetworkReconnected();
    setState(() {
      _isConnected = true;
      _showStatus = true; // Show reconnection message
    });

    // Hide the status after 3 seconds
    Future.delayed(const Duration(seconds: 3), () {
      if (mounted) {
        setState(() {
          _showStatus = false;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!_showStatus) return const SizedBox.shrink();

    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      color: _isConnected
          ? CupertinoColors.systemGreen.withOpacity(0.9)
          : CupertinoColors.systemRed.withOpacity(0.9),
      child: SafeArea(
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              _isConnected
                  ? CupertinoIcons.wifi
                  : CupertinoIcons.wifi_slash,
              color: CupertinoColors.white,
              size: 16,
            ),
            const SizedBox(width: 8),
            Text(
              _isConnected
                  ? 'Connection restored'
                  : 'No internet connection',
              style: const TextStyle(
                color: CupertinoColors.white,
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
            ),
            if (!_isConnected) ...[
              const SizedBox(width: 8),
              const CupertinoActivityIndicator(
                color: CupertinoColors.white,
                radius: 8,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ------------------- APP ROOT -------------------
class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  bool isDarkMode = false;
  bool isLoading = true;
  bool isLoggedIn = false;

  @override
  void initState() {
    super.initState();
    _checkAuthState();
    _setupAuthListener();
  }

  @override
  void dispose() {
    NetworkHelper.dispose(); // Clean up network monitoring
    super.dispose();
  }

  void _checkAuthState() {
    final session = supabase.auth.currentSession;
    setState(() {
      isLoggedIn = session != null;
      isLoading = false;
    });
  }

  void _setupAuthListener() {
    supabase.auth.onAuthStateChange.listen((data) {
      setState(() {
        isLoggedIn = data.session != null;
      });
    });
  }

  void toggleTheme() {
    setState(() => isDarkMode = !isDarkMode);
  }

  @override
  Widget build(BuildContext context) {
    return CupertinoApp(
      debugShowCheckedModeBanner: false,
      theme: CupertinoThemeData(
        brightness: isDarkMode ? Brightness.dark : Brightness.light,
        primaryColor: isDarkMode ? CupertinoColors.white : const Color(0xFF14452F),
        scaffoldBackgroundColor: isDarkMode ? const Color(0xFF18392B) : CupertinoColors.systemBackground,
      ),
      home: isLoading
          ? const CupertinoPageScaffold(
          child: Center(child: CupertinoActivityIndicator())
      )
          : isLoggedIn
          ? HomeTabBar(
        isDarkMode: isDarkMode,
        toggleTheme: toggleTheme,
        user: supabase.auth.currentUser!,
      )
          : SupabaseAuthPage(
        isDarkMode: isDarkMode,
        toggleTheme: toggleTheme,
      ),
    );
  }
}

// ------------------- SUPABASE AUTH PAGE -------------------
class SupabaseAuthPage extends StatefulWidget {
  final VoidCallback toggleTheme;
  final bool isDarkMode;

  const SupabaseAuthPage({
    super.key,
    required this.toggleTheme,
    required this.isDarkMode,
  });

  @override
  State<SupabaseAuthPage> createState() => _SupabaseAuthPageState();
}

class _SupabaseAuthPageState extends State<SupabaseAuthPage> with NetworkAware<SupabaseAuthPage> {
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  String errorMessage = '';
  bool isLogin = true;
  bool isLoading = false;

  @override
  void onNetworkReconnected() {
    super.onNetworkReconnected();
    // Clear error message if it was network-related
    if (errorMessage.contains('network') || errorMessage.contains('connection')) {
      setState(() {
        errorMessage = '';
      });
    }
  }

  Future<void> _authenticate() async {
    final hasInternet = await NetworkHelper.hasInternetConnection();
    if (!hasInternet && mounted) {
      NetworkHelper.showNoInternetDialog(context, widget.isDarkMode);
      return;
    }

    final email = _emailController.text.trim();
    final password = _passwordController.text.trim();

    if (email.isEmpty || password.isEmpty) {
      setState(() => errorMessage = "Please enter both email and password");
      return;
    }

    setState(() {
      isLoading = true;
      errorMessage = '';
    });

    try {
      if (isLogin) {
        await supabase.auth.signInWithPassword(
          email: email,
          password: password,
        );
      } else {
        await supabase.auth.signUp(
          email: email,
          password: password,
        );
        _showSuccessDialog("Account Created",
            "Please check your email to verify your account before signing in.");
        setState(() => isLogin = true);
      }
    } on AuthException catch (error) {
      setState(() => errorMessage = error.message);
    } catch (error) {
      setState(() => errorMessage = "An unexpected error occurred");
    } finally {
      setState(() => isLoading = false);
    }
  }

  void _showSuccessDialog(String title, String message) {
    showCupertinoDialog(
      context: context,
      builder: (_) => CupertinoAlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          CupertinoDialogAction(
            child: const Text('OK'),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const backgroundColor = Color(0xFF1D2E28);
    final textColor = widget.isDarkMode ? CupertinoColors.white : CupertinoColors.black;

    return CupertinoPageScaffold(
      backgroundColor: backgroundColor,
      child: Column(
        children: [
          ConnectionStatusWidget(isDarkMode: widget.isDarkMode),
          Expanded(
            child: SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Image.asset(
                        "assets/logo.png",
                        width: 220,
                        height: 220,
                        fit: BoxFit.contain,
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        "Coffeeait Shop",
                        style: TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFFFFFFFF),
                        ),
                      ),
                      const SizedBox(height: 30),

                      CupertinoTextField(
                        controller: _emailController,
                        placeholder: "Email",
                        keyboardType: TextInputType.emailAddress,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: widget.isDarkMode ? CupertinoColors.systemGrey : CupertinoColors.systemGrey6,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        style: TextStyle(color: textColor),
                      ),
                      const SizedBox(height: 16),

                      CupertinoTextField(
                        controller: _passwordController,
                        placeholder: "Password",
                        obscureText: true,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: widget.isDarkMode ? CupertinoColors.systemGrey : CupertinoColors.systemGrey6,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        style: TextStyle(color: textColor),
                      ),
                      const SizedBox(height: 20),

                      CupertinoButton(
                        color: const Color(0xFF1B5E20),
                        borderRadius: BorderRadius.circular(10),
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                        child: isLoading
                            ? const CupertinoActivityIndicator(color: CupertinoColors.white)
                            : Text(
                          isLogin ? "Sign In" : "Sign Up",
                          style: const TextStyle(
                            color: CupertinoColors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        onPressed: isLoading ? null : _authenticate,
                      ),

                      const SizedBox(height: 16),

                      CupertinoButton(
                        child: Text(
                          isLogin
                              ? "Don't have an account? Sign Up"
                              : "Already have an account? Sign In",
                          style: const TextStyle(color: CupertinoColors.white),
                        ),
                        onPressed: () => setState(() => isLogin = !isLogin),
                      ),

                      if (errorMessage.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 10),
                          child: Text(
                            errorMessage,
                            style: const TextStyle(color: CupertinoColors.systemRed),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ------------------- HOME TAB BAR -------------------
class HomeTabBar extends StatefulWidget {
  final bool isDarkMode;
  final VoidCallback toggleTheme;
  final User user;

  const HomeTabBar({
    super.key,
    required this.isDarkMode,
    required this.toggleTheme,
    required this.user,
  });

  @override
  State<HomeTabBar> createState() => _HomeTabBarState();
}

class _HomeTabBarState extends State<HomeTabBar> {
  final GlobalKey<_ProductPageState> _productPageKey = GlobalKey<_ProductPageState>();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        ConnectionStatusWidget(isDarkMode: widget.isDarkMode),
        Expanded(
          child: CupertinoTabScaffold(
            tabBar: CupertinoTabBar(
              backgroundColor: const Color(0xFF1D2E28),
              activeColor: CupertinoColors.white,
              inactiveColor: CupertinoColors.systemGrey,
              items: const [
                BottomNavigationBarItem(
                  icon: Icon(CupertinoIcons.cube_box),
                  label: "Products",
                ),
                BottomNavigationBarItem(
                  icon: Icon(CupertinoIcons.chart_bar),
                  label: "Reports",
                ),
                BottomNavigationBarItem(
                  icon: Icon(CupertinoIcons.refresh_bold),
                  label: "Restock",
                ),
              ],
            ),
            tabBuilder: (context, index) {
              switch (index) {
                case 0:
                  return ProductPage(
                    key: _productPageKey,
                    toggleTheme: widget.toggleTheme,
                    isDarkMode: widget.isDarkMode,
                  );
                case 1:
                  return SalesReportPage(
                    isDarkMode: widget.isDarkMode,
                  );
                case 2:
                  return RestockPage(
                    isDarkMode: widget.isDarkMode,
                    onRestocked: () {
                      _productPageKey.currentState?._fetchProducts();
                    },
                  );
                default:
                  return const SizedBox.shrink();
              }
            },
          ),
        ),
      ],
    );
  }
}

// ------------------- CART ITEM CLASS -------------------
class CartItem {
  final int productId;
  final String name;
  final String variant;
  int quantity;
  double unitPrice;

  CartItem({
    required this.productId,
    required this.name,
    required this.variant,
    required this.quantity,
    required this.unitPrice,
  });

  double get total => unitPrice * quantity;

  Map<String, dynamic> toJson() => {
    'product_id': productId,
    'product_name': name,
    'size': variant,
    'quantity': quantity,
    'unit_price': unitPrice,
    'price': total,
  };
}

// ------------------- CUPERTINO LIST TILE -------------------
class CupertinoListTile extends StatelessWidget {
  final Widget title;
  final Widget? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;

  const CupertinoListTile({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  title,
                  if (subtitle != null) subtitle!,
                ],
              ),
            ),
            if (trailing != null) trailing!,
          ],
        ),
      ),
    );
  }
}

// ------------------- SALES REPORT PAGE -------------------
class SalesReportPage extends StatefulWidget {
  final bool isDarkMode;

  const SalesReportPage({
    super.key,
    required this.isDarkMode,
  });

  @override
  State<SalesReportPage> createState() => _SalesReportPageState();
}

class _SalesReportPageState extends State<SalesReportPage> {
  List<Map<String, dynamic>> reports = [];
  bool loading = true;
  DateTime selectedDate = DateTime.now();
  double overallTotal = 0.0;

  @override
  void initState() {
    super.initState();
    _initializeReports();
  }

  Future<void> _initializeReports() async {
    final hasInternet = await NetworkHelper.hasInternetConnection();
    if (!hasInternet && mounted) {
      setState(() => loading = false);
      NetworkHelper.showNoInternetDialog(context, widget.isDarkMode);
      return;
    }
    fetchReports();
    fetchOverall();
  }

  Future<void> fetchReports() async {
    final hasInternet = await NetworkHelper.hasInternetConnection();
    if (!hasInternet && mounted) {
      setState(() => loading = false);
      NetworkHelper.showNoInternetDialog(context, widget.isDarkMode);
      return;
    }

    setState(() => loading = true);
    try {
      final startOfDay = DateTime(selectedDate.year, selectedDate.month, selectedDate.day);
      final endOfDay = DateTime(selectedDate.year, selectedDate.month, selectedDate.day, 23, 59, 59);

      final ordersResponse = await supabase
          .from('coffee_orders')
          .select('id, total, order_date')
          .gte('order_date', startOfDay.toIso8601String())
          .lte('order_date', endOfDay.toIso8601String())
          .order('order_date', ascending: false);

      List<Map<String, dynamic>> ordersWithItems = [];

      for (final order in ordersResponse) {
        final itemsResponse = await supabase
            .from('order_item')
            .select('product_name, quantity, unit_price, price')
            .eq('order_id', order['id']);

        ordersWithItems.add({
          'id': order['id'],
          'date': _formatDateTime(order['order_date']),
          'total': (order['total'] as num).toDouble(),
          'items': itemsResponse,
        });
      }

      setState(() {
        reports = ordersWithItems;
        loading = false;
      });
    } catch (e) {
      setState(() => loading = false);
      _showError('Failed to fetch reports: ${e.toString()}');
    }
  }

  Future<void> fetchOverall() async {
    try {
      final response = await supabase
          .from('coffee_orders')
          .select('total');

      double total = 0.0;
      for (final order in response) {
        total += (order['total'] as num).toDouble();
      }

      setState(() {
        overallTotal = total;
      });
    } catch (e) {
      print("Fetch overall failed: $e");
    }
  }

  String _formatDateTime(String isoDateTime) {
    final DateTime dateTime = DateTime.parse(isoDateTime);
    return '${dateTime.month}/${dateTime.day}/${dateTime.year} ${dateTime.hour}:${dateTime.minute.toString().padLeft(2, '0')}';
  }

  void _showError(String message) {
    showCupertinoDialog(
      context: context,
      builder: (_) => CupertinoAlertDialog(
        title: const Text('Error'),
        content: Text(message),
        actions: [
          CupertinoDialogAction(
            child: const Text('OK'),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    );
  }

  double get totalSales => reports.fold(0, (sum, r) => sum + r["total"]);

  void _pickDate() {
    showCupertinoModalPopup(
      context: context,
      builder: (_) => Container(
        height: 250,
        decoration: BoxDecoration(
          color: widget.isDarkMode ? const Color(0xFF2C2C2E) : CupertinoColors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
        ),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    color: widget.isDarkMode ? const Color(0xFF38383A) : CupertinoColors.separator,
                    width: 0.5,
                  ),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const SizedBox(width: 60),
                  Text(
                    "Select Date",
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: widget.isDarkMode ? CupertinoColors.white : CupertinoColors.black,
                    ),
                  ),
                  CupertinoButton(
                    padding: EdgeInsets.zero,
                    child: const Text(
                      "Done",
                      style: TextStyle(
                        color: Color(0xFF18392B),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    onPressed: () {
                      Navigator.pop(context);
                      _initializeReports();
                    },
                  ),
                ],
              ),
            ),
            Expanded(
              child: CupertinoTheme(
                data: CupertinoThemeData(
                  brightness: widget.isDarkMode ? Brightness.dark : Brightness.light,
                ),
                child: CupertinoDatePicker(
                  mode: CupertinoDatePickerMode.date,
                  initialDateTime: selectedDate,
                  backgroundColor: widget.isDarkMode ? const Color(0xFF2C2C2E) : CupertinoColors.white,
                  onDateTimeChanged: (date) {
                    setState(() {
                      selectedDate = date;
                    });
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return CupertinoPageScaffold(
      backgroundColor: widget.isDarkMode ? const Color(0xFF18392B) : CupertinoColors.systemBackground,
      navigationBar: CupertinoNavigationBar(
        middle: const Text("Sales Reports"),
        trailing: CupertinoButton(
          padding: EdgeInsets.zero,
          child: Text(
            "${selectedDate.month}/${selectedDate.day}/${selectedDate.year}",
            style: const TextStyle(fontSize: 14),
          ),
          onPressed: _pickDate,
        ),
      ),
      child: loading
          ? const Center(child: CupertinoActivityIndicator(radius: 15))
          : Column(
        children: [
          Expanded(
            child: ListView.builder(
                itemCount: reports.length,
                itemBuilder: (_, i) {
                  final r = reports[i];
                  final items = (r['items'] as List);

                  return CupertinoListSection.insetGrouped(
                    header: Text("Order #${r['id']} — ${r['date']}"),
                    children: [
                      ...items.map((item) {
                        return CupertinoListTile(
                          title: Text(item['product_name']),
                          subtitle: Text("Qty: ${item['quantity']} × ₱${item['unit_price']}"),
                          trailing: Text("₱${item['price']}"),
                        );
                      }),
                      CupertinoListTile(
                        title: const Text(
                          "Total",
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                        trailing: Text(
                          "₱${r['total'].toStringAsFixed(2)}",
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  );
                }
            ),
          ),
          Container(
            padding: const EdgeInsets.all(16),
            color: widget.isDarkMode ? CupertinoColors.systemGrey.darkColor : CupertinoColors.systemGrey,
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text("Daily Total", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: widget.isDarkMode ? CupertinoColors.white : CupertinoColors.black)),
                    Text("₱${totalSales.toStringAsFixed(2)}", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: widget.isDarkMode ? CupertinoColors.white : CupertinoColors.black)),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text("Overall Total", style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: widget.isDarkMode ? CupertinoColors.white : CupertinoColors.black)),
                    Text("₱${overallTotal.toStringAsFixed(2)}", style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: widget.isDarkMode ? CupertinoColors.white : CupertinoColors.black)),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ------------------- ADD PRODUCT PAGE -------------------
class AddProductPage extends StatefulWidget {
  final bool isDarkMode;
  final VoidCallback toggleTheme;

  const AddProductPage({
    super.key,
    required this.isDarkMode,
    required this.toggleTheme,
  });

  @override
  State<AddProductPage> createState() => _AddProductPageState();
}

class _AddProductPageState extends State<AddProductPage> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _priceController = TextEditingController();
  final TextEditingController _stockController = TextEditingController();
  File? _image;

  final Map<String, List<String>> categories = {
    "Drinks": ["Hot Coffee", "Cold Coffee", "Hot Tea", "Cold Tea", "Frappuccino", "Bottled Beverages"],
    "Foods": ["Treats", "Bakery"]
  };

  String selectedSection = "Drinks";
  String selectedCategory = "Hot Coffee";

  Future<void> _pickImage() async {
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (picked != null) setState(() => _image = File(picked.path));
  }

  Future<void> _addProduct() async {
    final name = _nameController.text.trim();
    final price = _priceController.text.trim();
    final stock = _stockController.text.trim();

    if (name.isEmpty || price.isEmpty || stock.isEmpty) {
      _showDialog("Missing Fields", "Please fill in all fields before saving.");
      return;
    }

    final isDuplicate = await _isDuplicateName(name);
    if (isDuplicate) {
      _showDialog("Duplicate Product", "A product with the name \"$name\" already exists.");
      return;
    }

    try {
      String? imageUrl;
      if (_image != null) {
        final fileName = '${DateTime.now().millisecondsSinceEpoch}_${_image!.path.split('/').last}';
        final imageBytes = await _image!.readAsBytes();

        await supabase.storage
            .from('product-images')
            .uploadBinary(fileName, imageBytes);

        imageUrl = supabase.storage
            .from('product-images')
            .getPublicUrl(fileName);
      }

      await supabase.from('product').insert({
        'name': name,
        'price': double.parse(price),
        'stock': int.parse(stock),
        'category': selectedCategory,
        'image': imageUrl,
        'created_at': DateTime.now().toIso8601String(),
      });

      _showDialog("Success", "Product added successfully!", () {
        Navigator.pop(context, true);
      });
    } catch (e) {
      _showDialog("Error", "Failed to add product: ${e.toString()}");
    }
  }

  Future<bool> _isDuplicateName(String name) async {
    try {
      final response = await supabase
          .from('product')
          .select('name')
          .ilike('name', name);

      return response.isNotEmpty;
    } catch (e) {
      return false;
    }
  }

  void _showDialog(String title, String message, [VoidCallback? onOk]) {
    showCupertinoDialog(
      context: context,
      builder: (_) => CupertinoAlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          CupertinoDialogAction(
            child: const Text("OK"),
            onPressed: () {
              Navigator.pop(context);
              onOk?.call();
            },
          )
        ],
      ),
    );
  }

  void _showCategoryPicker() {
    showCupertinoModalPopup(
      context: context,
      builder: (_) {
        return Container(
          height: 250,
          color: widget.isDarkMode ? CupertinoColors.systemGrey.darkColor : CupertinoColors.systemBackground,
          child: Column(
            children: [
              Expanded(
                child: CupertinoPicker(
                  backgroundColor: widget.isDarkMode ? CupertinoColors.systemGrey.darkColor : CupertinoColors.systemBackground,
                  itemExtent: 40,
                  scrollController: FixedExtentScrollController(
                    initialItem: categories[selectedSection]!.indexOf(selectedCategory),
                  ),
                  onSelectedItemChanged: (index) {
                    setState(() {
                      selectedCategory = categories[selectedSection]![index];
                    });
                  },
                  children: categories[selectedSection]!.map(
                        (c) => Center(
                      child: Text(
                        c,
                        style: TextStyle(
                          color: widget.isDarkMode ? CupertinoColors.white : CupertinoColors.black,
                        ),
                      ),
                    ),
                  ).toList(),
                ),
              ),
              CupertinoButton(
                child: const Text(
                  "Done",
                  style: TextStyle(color: CupertinoColors.white),
                ),
                color: const Color(0xFF0A5C36),
                onPressed: () => Navigator.pop(context),
              )
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return CupertinoPageScaffold(
      backgroundColor: widget.isDarkMode ? CupertinoColors.darkBackgroundGray : CupertinoColors.systemBackground,
      navigationBar: CupertinoNavigationBar(
        middle: Text(
          "Add Product",
          style: TextStyle(color: widget.isDarkMode ? CupertinoColors.white : CupertinoColors.label),
        ),
        backgroundColor: const Color(0xFF18392B),
      ),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              CupertinoTextField(
                controller: _nameController,
                placeholder: "Product Name",
                placeholderStyle: const TextStyle(color: CupertinoColors.systemGrey),
              ),
              const SizedBox(height: 12),
              CupertinoTextField(
                controller: _priceController,
                placeholder: "Price",
                keyboardType: TextInputType.number,
                placeholderStyle: const TextStyle(color: CupertinoColors.systemGrey),
              ),
              const SizedBox(height: 12),
              CupertinoTextField(
                controller: _stockController,
                placeholder: "Stock",
                keyboardType: TextInputType.number,
                placeholderStyle: const TextStyle(color: CupertinoColors.systemGrey),
              ),
              const SizedBox(height: 12),

              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: categories.keys.map((section) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: CupertinoButton(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      color: selectedSection == section ? const Color(0xFF0A5C36) : CupertinoColors.systemGrey,
                      child: Text(
                        section,
                        style: const TextStyle(color: CupertinoColors.white),
                      ),
                      onPressed: () {
                        setState(() {
                          selectedSection = section;
                          selectedCategory = categories[section]!.first;
                        });
                      },
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 12),

              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text("Category:", style: TextStyle(fontSize: 16, color: widget.isDarkMode ? CupertinoColors.white : CupertinoColors.black)),
                  CupertinoButton(
                    color: const Color(0xFF0A5C36),
                    child: Text(selectedCategory, style: const TextStyle(color: CupertinoColors.white)),
                    onPressed: _showCategoryPicker,
                  ),
                ],
              ),
              const SizedBox(height: 12),

              const SizedBox(height: 20),
              CupertinoButton(
                color: const Color(0xFF0A5C36),
                child: const Text("Add Product", style: TextStyle(color: CupertinoColors.white)),
                onPressed: _addProduct,
              ),
            ],
          ),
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
  List<Map<String, dynamic>> products = []; // Fixed type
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
      navigationBar: CupertinoNavigationBar(
        middle: const Text("Restock Page"),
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
            ? const Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                CupertinoIcons.checkmark_circle,
                size: 64,
                color: CupertinoColors.systemGreen,
              ),
              SizedBox(height: 16),
              Text(
                "All products are stocked!",
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                ),
              ),
              SizedBox(height: 8),
              Text(
                "No products need restocking at the moment.",
                style: TextStyle(
                  color: CupertinoColors.systemGrey,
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
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      ...list.map((product) {
                        final id = product['id'] as int;
                        final name = product['name'] as String;
                        final price = product['price'] as double;
                        final stock = product['stock'] as int;

                        return CupertinoListTile(
                          title: Text(name.isNotEmpty ? name : "Unnamed"),
                          subtitle: Text("Stock: $stock    ₱${price.toStringAsFixed(2)}"),
                          trailing: CupertinoButton(
                            padding: EdgeInsets.zero,
                            child: const Icon(
                              CupertinoIcons.add_circled,
                              color: CupertinoColors.systemGreen,
                            ),
                            onPressed: id > 0 ? () =>
                                showRestockDialog(id, name) : null,
                          ),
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


// ------------------- PRODUCT PAGE -------------------
class ProductPage extends StatefulWidget {
  final VoidCallback toggleTheme;
  final bool isDarkMode;

  const ProductPage({
    super.key,
    required this.toggleTheme,
    required this.isDarkMode,
  });

  @override
  State<ProductPage> createState() => _ProductPageState();
}

class _ProductPageState extends State<ProductPage> {
  List<Map<String, dynamic>> products = [];
  bool isLoading = true;
  String selectedSection = "Drinks";
  String? selectedSubCategory;
  final List<CartItem> cart = [];

  final Map<String, double> sizeMultiplier = {
    'Short': 1.00,
    'Tall': 1.10,
    'Grande': 1.25,
    'Venti': 1.40,
  };

  final Map<String, double> sliceOptions = {
    'Half': 0.5,
    'Whole': 1.0,
  };

  final Map<String, List<Map<String, dynamic>>> categories = {
    "Drinks": [
      {"name": "Hot Coffee", "image": "assets/categories/hot_coffee.png", "color": Color(0xFF2F5233)},
      {"name": "Cold Coffee", "image": "assets/categories/cold_coffee.png", "color": Color(0xFF2F5233)},
      {"name": "Hot Tea", "image": "assets/categories/hot_tea.png", "color": Color(0xFF2F5233)},
      {"name": "Cold Tea", "image": "assets/categories/cold_tea.png", "color": Color(0xFF2F5233)},
      {"name": "Frappuccino", "image": "assets/categories/frappuccino.png", "color": Color(0xFF2F5233)},
      {"name": "Bottled Beverages", "image": "assets/categories/bottle_beverages.png", "color": Color(0xFF2F5233)},
    ],
    "Foods": [
      {"name": "Treats", "image": "assets/categories/treats.png", "color": Color(0xFF2F5233)},
      {"name": "Bakery", "image": "assets/categories/bakery.png", "color": Color(0xFF2F5233)},
    ]
  };

  @override
  void initState() {
    super.initState();
    _fetchProducts();
  }

  bool _isFoodCategory(String category) {
    return categories["Foods"]!.any((food) => food["name"] == category);
  }

  // Add this method to calculate total quantity in cart for a product
  int _getTotalQuantityInCart(int productId) {
    return cart
        .where((item) => item.productId == productId)
        .fold(0, (sum, item) => sum + item.quantity);
  }

  // Add this method to get current available stock for a product
  int _getAvailableStock(int productId) {
    final product = products.firstWhere((p) => p['id'] == productId);
    final currentStock = product['stock'] as int;
    final cartQuantity = _getTotalQuantityInCart(productId);
    return currentStock - cartQuantity;
  }

  Future<void> _fetchProducts() async {
    setState(() => isLoading = true);
    try {
      final response = await supabase
          .from('product')
          .select()
          .gt('stock', 0);

      setState(() {
        products = response.map<Map<String, dynamic>>((item) => {
          'id': item['id'],
          'name': item['name'],
          'price': (item['price'] as num).toDouble(),
          'stock': item['stock'] as int,
          'image': item['image'] ?? '',
          'category': item['category'] ?? '',
        }).toList();
        isLoading = false;
      });
    } catch (e) {
      setState(() => isLoading = false);
      _showDialog('Error', 'Failed to load products: ${e.toString()}');
    }
  }

  void _navigateToAddProduct() async {
    final added = await Navigator.push(
      context,
      CupertinoPageRoute(
        builder: (_) => AddProductPage(
          isDarkMode: widget.isDarkMode,
          toggleTheme: widget.toggleTheme,
        ),
      ),
    );
    if (added == true) _fetchProducts();
  }

  Color get bgColor =>
      widget.isDarkMode ? CupertinoColors.darkBackgroundGray : CupertinoColors.systemBackground;
  Color get textColor =>
      widget.isDarkMode ? CupertinoColors.white : CupertinoColors.black;
  Color get subTextColor =>
      widget.isDarkMode ? CupertinoColors.systemGrey : CupertinoColors.systemGrey2;

  Widget _buildCategoryItem(Map<String, dynamic> category) {
    final isSelected = selectedSubCategory == category["name"];
    final categoryBg = widget.isDarkMode
        ? CupertinoColors.systemGrey2
        : (isSelected ? CupertinoColors.systemGrey2 : category["color"]);
    final categoryText = isSelected ? CupertinoColors.activeBlue : textColor;

    return GestureDetector(
      onTap: () {
        setState(() {
          selectedSubCategory = category["name"];
        });
      },
      child: SizedBox(
        width: 100,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: categoryBg,
                border: isSelected
                    ? Border.all(color: CupertinoColors.activeBlue, width: 3)
                    : null,
                boxShadow: [
                  BoxShadow(
                    color: CupertinoColors.systemGrey.withOpacity(0.3),
                    blurRadius: 4,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: ClipOval(
                child: Padding(
                  padding: const EdgeInsets.all(12.0),
                  child: Image.asset(
                    category["image"],
                    fit: BoxFit.contain,
                    errorBuilder: (context, error, stackTrace) {
                      return Image.asset(
                        "assets/default_product.png",
                        fit: BoxFit.contain,
                        errorBuilder: (context, error, stackTrace) {
                          return Icon(
                            CupertinoIcons.square,
                            color: CupertinoColors.white,
                            size: 32,
                          );
                        },
                      );
                    },
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              category["name"],
              style: TextStyle(
                fontSize: 14,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                color: categoryText,
              ),
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  void _addToCart(int productId, String name, String variant, int qty, double unitPrice) async {
    final hasInternet = await NetworkHelper.hasInternetConnection();
    if (!hasInternet && mounted) {
      NetworkHelper.showNoInternetDialog(context, widget.isDarkMode);
      return;
    }

    setState(() {
      final existing = cart.indexWhere((c) => c.productId == productId && c.variant == variant);
      if (existing >= 0) {
        cart[existing].quantity += qty;
      } else {
        cart.add(CartItem(productId: productId, name: name, variant: variant, quantity: qty, unitPrice: unitPrice));
      }
    });
  }

  double get cartTotal => cart.fold(0.0, (sum, item) => sum + item.total);

  // Updated _showProductSelector method with stock validation
  void _showProductSelector(Map<String, dynamic> product) {
    final int productId = product['id'] as int;
    final int totalStock = product['stock'] as int;
    final int cartQuantity = _getTotalQuantityInCart(productId);
    final int availableStock = totalStock - cartQuantity;

    if (availableStock <= 0) {
      _showDialog('Out of Stock', 'This product is currently out of stock or all available stock is in your cart.');
      return;
    }

    final double basePrice = (product['price'] as num).toDouble();
    final bool isFood = _isFoodCategory(product['category']);

    String selectedVariant = isFood ? 'Half' : 'Short';
    int qty = 1;
    double unitPrice = isFood
        ? basePrice * (sliceOptions[selectedVariant] ?? 0.5)
        : basePrice * (sizeMultiplier[selectedVariant] ?? 1.0);

    showCupertinoModalPopup(
      context: context,
      builder: (context) {
        return StatefulBuilder(builder: (context, setModalState) {
          unitPrice = isFood
              ? basePrice * (sliceOptions[selectedVariant] ?? 0.5)
              : basePrice * (sizeMultiplier[selectedVariant] ?? 1.0);

          Map<String, double> availableOptions = isFood ? sliceOptions : sizeMultiplier;
          String variantLabel = isFood ? 'Slice' : 'Size';

          return Container(
            color: widget.isDarkMode ? const Color(0xFF18392B) : CupertinoColors.systemBackground,
            padding: const EdgeInsets.all(16),
            child: SafeArea(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(product['name'],
                      style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: widget.isDarkMode ? CupertinoColors.white : CupertinoColors.black)),
                  const SizedBox(height: 8),

                  Text('$variantLabel:', style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: widget.isDarkMode ? CupertinoColors.white : CupertinoColors.black)),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: availableOptions.keys.map((variant) {
                      final isSelected = variant == selectedVariant;
                      return CupertinoButton(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        color: isSelected ? const Color(0xFF0A5C36) : CupertinoColors.systemGrey,
                        child: Text(variant, style: const TextStyle(color: CupertinoColors.white)),
                        onPressed: () {
                          setModalState(() => selectedVariant = variant);
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 12),

                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      CupertinoButton(
                        padding: EdgeInsets.zero,
                        child: Icon(CupertinoIcons.minus_circle,
                            color: widget.isDarkMode ? CupertinoColors.white : CupertinoColors.black),
                        onPressed: qty > 1 ? () => setModalState(() => qty--) : null,
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Text('$qty', style: TextStyle(fontSize: 18,
                            color: widget.isDarkMode ? CupertinoColors.white : CupertinoColors.black)),
                      ),
                      CupertinoButton(
                        padding: EdgeInsets.zero,
                        child: Icon(CupertinoIcons.add_circled,
                            color: widget.isDarkMode ? CupertinoColors.white : CupertinoColors.black),
                        onPressed: qty < availableStock ? () => setModalState(() => qty++) : null,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Total Stock: $totalStock', style: TextStyle(
                              color: widget.isDarkMode ? CupertinoColors.white : CupertinoColors.black)),
                          Text('In Cart: $cartQuantity', style: TextStyle(
                              color: widget.isDarkMode ? CupertinoColors.systemGrey : CupertinoColors.systemGrey2)),
                          Text('Available: $availableStock', style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: availableStock <= 5 ? CupertinoColors.systemRed :
                              (widget.isDarkMode ? CupertinoColors.white : CupertinoColors.black))),
                        ],
                      ),
                      Text('₱${unitPrice.toStringAsFixed(2)} each', style: TextStyle(
                          color: widget.isDarkMode ? CupertinoColors.white : CupertinoColors.black)),
                    ],
                  ),
                  const SizedBox(height: 12),

                  CupertinoButton(
                    color: (qty > availableStock) ? CupertinoColors.systemGrey : const Color(0xFF0A5C36),
                    child: Text(
                        (qty > availableStock)
                            ? 'Not enough stock'
                            : 'Add $qty to Cart — ₱${(unitPrice * qty).toStringAsFixed(2)}',
                        style: const TextStyle(color: CupertinoColors.white)
                    ),
                    onPressed: (qty > availableStock) ? null : () {
                      Navigator.pop(context);
                      _addToCart(product['id'], product['name'], selectedVariant, qty, unitPrice);
                    },
                  ),
                  const SizedBox(height: 8),
                  CupertinoButton(
                    child: Text('Cancel', style: TextStyle(
                        color: widget.isDarkMode ? CupertinoColors.systemBlue : CupertinoColors.activeBlue)),
                    onPressed: () => Navigator.pop(context),
                  )
                ],
              ),
            ),
          );
        });
      },
    );
  }

  // Updated _confirmTransaction method with proper stock validation and deduction
  Future<void> _confirmTransaction() async {
    if (cart.isEmpty) {
      _showDialog('Cart Empty', 'Please add items to the cart before confirming.');
      return;
    }

    // Check internet connection before confirming order
    final hasInternet = await NetworkHelper.hasInternetConnection();
    if (!hasInternet && mounted) {
      NetworkHelper.showNoInternetDialog(context, widget.isDarkMode);
      return;
    }

    // Validate stock before confirming
    List<String> stockErrors = [];
    for (final item in cart) {
      final product = products.firstWhere((p) => p['id'] == item.productId);
      final currentStock = product['stock'] as int;
      final totalCartQuantity = _getTotalQuantityInCart(item.productId);

      if (totalCartQuantity > currentStock) {
        stockErrors.add('${product['name']}: Need $totalCartQuantity but only $currentStock available');
      }
    }

    if (stockErrors.isNotEmpty) {
      _showDialog('Insufficient Stock',
          'Cannot complete order due to stock limitations:\n\n${stockErrors.join('\n')}\n\nPlease adjust quantities.');
      return;
    }

    final confirmed = await _showConfirmationDialog();
    if (!confirmed) return;

    _showLoadingDialog();

    try {
      final orderResponse = await supabase
          .from('coffee_orders')
          .insert({
        'total': cartTotal,
        'order_date': DateTime.now().toIso8601String(),
      })
          .select()
          .single();

      final orderId = orderResponse['id'];

      final orderItems = cart.map((item) => {
        'order_id': orderId,
        'product_id': item.productId,
        'product_name': item.name,
        'quantity': item.quantity,
        'unit_price': item.unitPrice,
        'price': item.total,
        'size': item.variant,
      }).toList();

      await supabase.from('order_item').insert(orderItems);

      // Group cart items by product_id to handle total deduction per product
      Map<int, int> productDeductions = {};
      for (final item in cart) {
        productDeductions[item.productId] =
            (productDeductions[item.productId] ?? 0) + item.quantity;
      }

      // Update stock for each product once with total deduction
      for (final entry in productDeductions.entries) {
        final productId = entry.key;
        final totalDeduction = entry.value;

        final product = products.firstWhere((p) => p['id'] == productId);
        final newStock = (product['stock'] as int) - totalDeduction;

        await supabase
            .from('product')
            .update({'stock': newStock})
            .eq('id', productId);
      }

      Navigator.pop(context);
      setState(() => cart.clear());
      _showDialog('Success', 'Order #$orderId submitted successfully!');
      _fetchProducts();

    } catch (e) {
      Navigator.pop(context);
      _showDialog('Error', 'Failed to process order: ${e.toString()}');
    }
  }

  void _showDialog(String title, String message) {
    showCupertinoDialog(
      context: context,
      builder: (_) => CupertinoTheme(
        data: CupertinoThemeData(
          brightness: widget.isDarkMode ? Brightness.dark : Brightness.light,
        ),
        child: CupertinoAlertDialog(
          title: Text(title),
          content: Text(message),
          actions: [
            CupertinoDialogAction(
              child: Text('OK', style: TextStyle(color: const Color(0xFF1B5E20))),
              onPressed: () => Navigator.pop(context),
            ),
          ],
        ),
      ),
    );
  }

  Future<bool> _showConfirmationDialog() async {
    return await showCupertinoDialog<bool>(
      context: context,
      builder: (_) => CupertinoTheme(
        data: CupertinoThemeData(
          brightness: widget.isDarkMode ? Brightness.dark : Brightness.light,
        ),
        child: CupertinoAlertDialog(
          title: const Text('Confirm Order'),
          content: Text('Total: ₱${cartTotal.toStringAsFixed(2)}\n${cart.length} item(s)\n\nProceed with this order?'),
          actions: [
            CupertinoDialogAction(
              child: const Text('Cancel'),
              onPressed: () => Navigator.pop(context, false),
            ),
            CupertinoDialogAction(
              child: Text('Confirm', style: TextStyle(color: const Color(0xFF1B5E20), fontWeight: FontWeight.bold)),
              onPressed: () => Navigator.pop(context, true),
            ),
          ],
        ),
      ),
    ) ?? false;
  }

  void _showLoadingDialog() {
    showCupertinoDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => CupertinoTheme(
        data: CupertinoThemeData(
          brightness: widget.isDarkMode ? Brightness.dark : Brightness.light,
        ),
        child: CupertinoAlertDialog(
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CupertinoActivityIndicator(color: widget.isDarkMode ? CupertinoColors.white : CupertinoColors.black),
              const SizedBox(height: 16),
              const Text('Processing order...'),
            ],
          ),
        ),
      ),
    );
  }

  // Updated _openCart method with stock validation
  void _openCart() {
    showCupertinoModalPopup(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setModalState) => Container(
          color: widget.isDarkMode ? const Color(0xFF18392B) : CupertinoColors.systemBackground,
          height: MediaQuery.of(context).size.height * 0.7,
          child: SafeArea(
            child: Column(
              children: [
                const SizedBox(height: 8),
                Text('Cart', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold,
                    color: widget.isDarkMode ? CupertinoColors.white : CupertinoColors.black)),
                const SizedBox(height: 8),
                Expanded(
                  child: cart.isEmpty
                      ? Center(child: Text('Cart is empty',
                      style: TextStyle(color: widget.isDarkMode ? CupertinoColors.white : CupertinoColors.black)))
                      : ListView.builder(
                    itemCount: cart.length,
                    itemBuilder: (context, i) {
                      final item = cart[i];
                      final availableStock = _getAvailableStock(item.productId);
                      final totalInCart = _getTotalQuantityInCart(item.productId);
                      final product = products.firstWhere((p) => p['id'] == item.productId);
                      final totalStock = product['stock'] as int;

                      return Column(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text('${item.name} — ${item.variant}',
                                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600,
                                              color: widget.isDarkMode ? CupertinoColors.white : CupertinoColors.black)),
                                      Text('₱${item.unitPrice.toStringAsFixed(2)} x ${item.quantity}',
                                          style: const TextStyle(color: CupertinoColors.systemGrey)),
                                      if (totalInCart > totalStock)
                                        Text('⚠️ Exceeds stock ($totalStock available)',
                                            style: const TextStyle(color: CupertinoColors.systemRed, fontSize: 12)),
                                    ],
                                  ),
                                ),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text('₱${item.total.toStringAsFixed(2)}',
                                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold,
                                            color: widget.isDarkMode ? CupertinoColors.white : CupertinoColors.black)),
                                    const SizedBox(height: 6),
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        CupertinoButton(
                                          padding: EdgeInsets.zero,
                                          child: Icon(CupertinoIcons.minus_circle,
                                              color: widget.isDarkMode ? CupertinoColors.white : CupertinoColors.black),
                                          onPressed: item.quantity > 1 ? () => setModalState(() => item.quantity--) : null,
                                        ),
                                        CupertinoButton(
                                          padding: EdgeInsets.zero,
                                          child: const Icon(CupertinoIcons.clear_circled_solid, color: CupertinoColors.systemRed),
                                          onPressed: () => setModalState(() => cart.removeAt(i)),
                                        ),
                                        CupertinoButton(
                                          padding: EdgeInsets.zero,
                                          child: Icon(CupertinoIcons.add_circled,
                                              color: (totalInCart >= totalStock) ? CupertinoColors.systemGrey :
                                              (widget.isDarkMode ? CupertinoColors.white : CupertinoColors.black)),
                                          onPressed: (totalInCart >= totalStock) ? null : () => setModalState(() => item.quantity++),
                                        ),
                                      ],
                                    )
                                  ],
                                ),
                              ],
                            ),
                          ),
                          Container(height: 1, color: CupertinoColors.separator)
                        ],
                      );
                    },
                  ),
                ),
                Container(
                  padding: const EdgeInsets.all(12),
                  color: widget.isDarkMode ? CupertinoColors.systemGrey.darkColor : CupertinoColors.systemGrey6,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Total: ₱${cartTotal.toStringAsFixed(2)}',
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold,
                              color: widget.isDarkMode ? CupertinoColors.white : CupertinoColors.black)),
                      Row(
                        children: [
                          CupertinoButton(
                            child: Text('Clear', style: TextStyle(
                                color: widget.isDarkMode ? CupertinoColors.white : CupertinoColors.activeBlue)),
                            onPressed: cart.isEmpty ? null : () => setModalState(() => cart.clear()),
                          ),
                          CupertinoButton(
                            color: const Color(0xFF0A5C36),
                            child: const Text('Confirm', style: TextStyle(color: CupertinoColors.white)),
                            onPressed: cart.isEmpty ? null : () {
                              Navigator.pop(context);
                              _confirmTransaction();
                            },
                          ),
                        ],
                      )
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _stockBadge(int stock) {
    if (stock <= 0) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(color: CupertinoColors.systemRed.resolveFrom(context), borderRadius: BorderRadius.circular(8)),
        child: const Text('Out of stock', style: TextStyle(color: CupertinoColors.white, fontSize: 12)),
      );
    } else if (stock <= 5) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(color: CupertinoColors.systemYellow.resolveFrom(context), borderRadius: BorderRadius.circular(8)),
        child: const Text('Low stock', style: TextStyle(color: CupertinoColors.black, fontSize: 12)),
      );
    } else {
      return Container();
    }
  }

  void _showSettings() {
    showCupertinoModalPopup<void>(
      context: context,
      builder: (BuildContext context) => CupertinoTheme(
        data: CupertinoThemeData(
          brightness: widget.isDarkMode ? Brightness.dark : Brightness.light,
        ),
        child: CupertinoActionSheet(
          title: const Text("Settings"),
          actions: [
            CupertinoActionSheetAction(
              onPressed: () {
                Navigator.pop(context);
                widget.toggleTheme();
              },
              child: Text(widget.isDarkMode ? "Switch to Light Theme" : "Switch to Dark Theme"),
            ),
            CupertinoActionSheetAction(
              onPressed: () {
                Navigator.pop(context);
                _showDevelopersInfo();
              },
              child: const Text("About Developers"),
            ),
            CupertinoActionSheetAction(
              isDestructiveAction: true,
              onPressed: () {
                Navigator.pop(context);
                _showLogoutConfirmation();
              },
              child: const Text("Log Out"),
            ),
          ],
          cancelButton: CupertinoActionSheetAction(
            onPressed: () => Navigator.pop(context),
            child: const Text("Cancel"),
          ),
        ),
      ),
    );
  }

  void _showDevelopersInfo() {
    showCupertinoModalPopup<void>(
      context: context,
      builder: (BuildContext context) => CupertinoTheme(
        data: CupertinoThemeData(
          brightness: widget.isDarkMode ? Brightness.dark : Brightness.light,
        ),
        child: CupertinoActionSheet(
          title: const Text("Developers"),
          message: const Text("Ann Mariel Mallari\nAldrin Bartolome\nJhon Paul Nucum\nEanna Baldwin Eamilao"),
          actions: [
            CupertinoActionSheetAction(
              onPressed: () => Navigator.pop(context),
              child: const Text("Close"),
            ),
          ],
        ),
      ),
    );
  }

  void _showLogoutConfirmation() {
    showCupertinoDialog<void>(
      context: context,
      builder: (BuildContext context) => CupertinoTheme(
        data: CupertinoThemeData(
          brightness: widget.isDarkMode ? Brightness.dark : Brightness.light,
        ),
        child: CupertinoAlertDialog(
          title: const Text("Log Out"),
          content: const Text("Are you sure you want to log out?"),
          actions: [
            CupertinoDialogAction(
              child: const Text("Cancel"),
              onPressed: () => Navigator.pop(context),
            ),
            CupertinoDialogAction(
              isDestructiveAction: true,
              onPressed: () async {
                Navigator.pop(context);
                await supabase.auth.signOut();
              },
              child: const Text("Log Out"),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    List<Map<String, dynamic>> filtered = products.where((p) {
      if (selectedSubCategory != null) {
        return p['category'] == selectedSubCategory;
      }
      return false;
    }).toList();

    return CupertinoPageScaffold(
      navigationBar: CupertinoNavigationBar(
        middle: const Text("Products"),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
              alignment: Alignment.topRight,
              children: [
                CupertinoButton(
                  padding: EdgeInsets.zero,
                  child: const Icon(CupertinoIcons.cart),
                  onPressed: _openCart,
                ),
                if (cart.isNotEmpty)
                  Positioned(
                    right: 6,
                    top: 4,
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: const BoxDecoration(color: CupertinoColors.systemRed, shape: BoxShape.circle),
                      child: Text('${cart.length}', style: const TextStyle(color: CupertinoColors.white, fontSize: 12)),
                    ),
                  ),
              ],
            ),
            CupertinoButton(
              padding: EdgeInsets.zero,
              child: const Icon(CupertinoIcons.add),
              onPressed: _navigateToAddProduct,
            ),
            CupertinoButton(
              padding: EdgeInsets.zero,
              child: const Icon(CupertinoIcons.settings),
              onPressed: _showSettings,
            ),
          ],
        ),
      ),
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: categories.keys.map((section) {
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: CupertinoButton(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    color: selectedSection == section ? CupertinoColors.activeGreen : CupertinoColors.systemGrey,
                    child: Text(section),
                    onPressed: () {
                      setState(() {
                        selectedSection = section;
                        selectedSubCategory = null;
                      });
                    },
                  ),
                );
              }).toList(),
            ),

            Padding(
              padding: const EdgeInsets.only(left: 20, top: 16, bottom: 12),
              child: Text(
                selectedSection,
                style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: CupertinoColors.label),
              ),
            ),

            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              height: 120,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                itemCount: categories[selectedSection]!.length,
                itemBuilder: (context, index) {
                  return Padding(
                    padding: const EdgeInsets.only(right: 16),
                    child: _buildCategoryItem(categories[selectedSection]![index]),
                  );
                },
              ),
            ),

            const SizedBox(height: 16),

            Expanded(
              child: isLoading
                  ? const Center(child: CupertinoActivityIndicator())
                  : selectedSubCategory == null
                  ? const Center(
                child: Text(
                  "Select a category to view products",
                  style: TextStyle(fontSize: 16, color: CupertinoColors.systemGrey),
                ),
              )
                  : filtered.isEmpty
                  ? const Center(child: Text("No products found"))
                  : GridView.builder(
                padding: const EdgeInsets.all(12),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                  childAspectRatio: 0.8,
                ),
                itemCount: filtered.length,
                itemBuilder: (context, index) {
                  final product = filtered[index];
                  final imageUrl = product['image'] ?? '';
                  final stock = product['stock'] as int;
                  final availableStock = _getAvailableStock(product['id']);

                  return GestureDetector(
                    onTap: availableStock > 0 ? () => _showProductSelector(product) : null,
                    child: Container(
                      decoration: BoxDecoration(
                        color: CupertinoColors.systemGrey6,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            child: Stack(
                              children: [
                                ClipRRect(
                                  borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
                                  child: imageUrl.isNotEmpty
                                      ? Image.network(
                                    imageUrl,
                                    fit: BoxFit.cover,
                                    width: double.infinity,
                                    errorBuilder: (_, __, ___) => Image.asset(
                                      "assets/default_product.png",
                                      fit: BoxFit.cover,
                                      width: double.infinity,
                                      errorBuilder: (_, __, ___) => const Icon(CupertinoIcons.photo, size: 50),
                                    ),
                                  )
                                      : Image.asset(
                                    "assets/default_product.png",
                                    fit: BoxFit.cover,
                                    width: double.infinity,
                                    errorBuilder: (_, __, ___) => const Icon(CupertinoIcons.photo, size: 50),
                                  ),
                                ),
                                Positioned(
                                  left: 8,
                                  top: 8,
                                  child: _stockBadge(availableStock),
                                )
                              ],
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.all(8.0),
                            child: Column(
                              children: [
                                Text(product['name'], style: const TextStyle(fontWeight: FontWeight.bold), overflow: TextOverflow.ellipsis),
                                const SizedBox(height: 4),
                                Text("₱${(product['price'] as double).toStringAsFixed(2)}", style: const TextStyle(color: CupertinoColors.activeGreen)),
                                const SizedBox(height: 4),
                                Text("Available: $availableStock", style: const TextStyle(fontSize: 12)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}