
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

void main() {
  runApp(const KopitiamApp());
}

class KopitiamApp extends StatelessWidget {
  const KopitiamApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Kopitiam Quick Order',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.brown,
        ),
        scaffoldBackgroundColor: Colors.grey[100],
        useMaterial3: true,
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.brown,
          foregroundColor: Colors.white,
        ),
      ),
      home: const MenuScreen(),
    );
  }
}

class MenuScreen extends StatefulWidget {
  const MenuScreen({super.key});

  @override
  State<MenuScreen> createState() => _MenuScreenState();
}


class _MenuScreenState extends State<MenuScreen> {
  final TextEditingController nameController =
    TextEditingController();
  // Android emulator address for your computer
  final String apiUrl = 'http://10.0.2.2:5000';

  List<dynamic> menuItems = [];

  // Menu item ID : Quantity
  Map<int, int> cart = {};

  bool isLoading = true;
  bool isSubmitting = false;

  String? errorMessage;

  @override
  void initState() {
    super.initState();
    fetchMenu();
  }

  @override
  void dispose() {
    nameController.dispose();
    super.dispose();
  }

  // Fetch menu from Flask API
  Future<void> fetchMenu() async {
    try {
      final response = await http.get(
        Uri.parse('$apiUrl/menu'),
      );

      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);

        if (!mounted) return;

        setState(() {
          menuItems = data;
          isLoading = false;
          errorMessage = null;

          // Remove cart quantities that exceed current stock
          for (final entry in cart.entries.toList()) {
            final item = data.firstWhere(
              (element) => element['id'] == entry.key,
              orElse: () => null,
            );

            if (item == null ||
                item['available'] != true ||
                ((item['stock_quantity'] as num?) ?? 0) <= 0) {
              cart.remove(entry.key);
            } else if (entry.value >
                ((item['stock_quantity'] as num?) ?? 0).toInt()) {
              cart[entry.key] =
                  ((item['stock_quantity'] as num?) ?? 0).toInt();
            }
          }
        });
      } else {
        throw Exception('Failed to load menu');
      }
    } catch (e) {
      if (!mounted) return;

      setState(() {
        isLoading = false;
        errorMessage = e.toString();
      });
    }
  }

  // Find menu item
  Map<String, dynamic>? findMenuItem(int itemId) {
    for (final item in menuItems) {
      if (item['id'] == itemId) {
        return Map<String, dynamic>.from(item);
      }
    }

    return null;
  }

  // Check availability using both database fields
  bool isItemAvailable(Map<String, dynamic> item) {
    final stock =
        ((item['stock_quantity'] as num?) ?? 0).toInt();

    return item['available'] == true && stock > 0;
  }

  // Calculate cart quantity
  int get totalCartItems {
    return cart.values.fold(0, (sum, quantity) => sum + quantity);
  }

  // Calculate total price
  double get cartTotal {
    double total = 0;

    for (final entry in cart.entries) {
      final item = findMenuItem(entry.key);

      if (item != null) {
        total +=
            ((item['price'] as num?) ?? 0).toDouble() * entry.value;
      }
    }

    return total;
  }

  // Add item to cart
  void addToCart(Map<String, dynamic> item) {
    final int id = item['id'];
    final int stock =
        ((item['stock_quantity'] as num?) ?? 0).toInt();

    if (!isItemAvailable(item)) {
      showMessage('This item is sold out.');
      return;
    }

    if ((cart[id] ?? 0) >= stock) {
      showMessage('Maximum available stock reached.');
      return;
    }

    setState(() {
      cart[id] = (cart[id] ?? 0) + 1;
    });
  }

  // Increase quantity
  void increaseQuantity(int itemId) {
    final item = findMenuItem(itemId);

    if (item == null || !isItemAvailable(item)) return;

    final int stock =
        ((item['stock_quantity'] as num?) ?? 0).toInt();

    if ((cart[itemId] ?? 0) >= stock) {
      showMessage('Maximum available stock reached.');
      return;
    }

    setState(() {
      cart[itemId] = (cart[itemId] ?? 0) + 1;
    });
  }

  // Decrease quantity
  void decreaseQuantity(int itemId) {
    if (!cart.containsKey(itemId)) return;

    setState(() {
      if (cart[itemId]! <= 1) {
        cart.remove(itemId);
      } else {
        cart[itemId] = cart[itemId]! - 1;
      }
    });
  }

  // Display snackbar
  void showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  // Format price
  String formatPrice(double price) {
    return 'RM ${price.toStringAsFixed(2)}';
  }

  // Display menu item card
  Widget buildMenuCard(Map<String, dynamic> item) {
    final int id = item['id'];

    final int stock =
        ((item['stock_quantity'] as num?) ?? 0).toInt();

    final double price =
        ((item['price'] as num?) ?? 0).toDouble();

    final bool available = isItemAvailable(item);

    final int quantity = cart[id] ?? 0;

    return Card(
      color: const Color(0xFFFFF0EB),
      elevation: 2,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            const CircleAvatar(
              radius: 23,
              backgroundColor: Color(0xFFFFE0B2),
              child: Icon(
                Icons.restaurant,
                color: Colors.brown,
              ),
            ),

            const SizedBox(width: 14),

            // Item information
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item['name'] ?? 'Unknown item',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(formatPrice(price)),
                  const SizedBox(height: 3),
                  Text('Stock: $stock'),
                ],
              ),
            ),

            // Availability and cart controls
            SizedBox(
              width: 120,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Text(
                    available ? 'Available' : 'Sold Out',
                    style: TextStyle(
                      color: available
                          ? Colors.green
                          : Colors.red,
                      fontWeight: FontWeight.bold,
                    ),
                  ),

                  const SizedBox(height: 12),

                  if (available && quantity > 0)
                    Row(
                      mainAxisAlignment:
                          MainAxisAlignment.center,
                      children: [
                        quantityButton(
                          Icons.remove,
                          () => decreaseQuantity(id),
                        ),

                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                          ),
                          child: Text(
                            '$quantity',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),

                        quantityButton(
                          Icons.add,
                          () => increaseQuantity(id),
                        ),
                      ],
                    )
                  else
                    SizedBox(
                      width: 88,
                      height: 38,
                      child: ElevatedButton(
                        onPressed: available
                            ? () => addToCart(item)
                            : null,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.brown,
                          foregroundColor: Colors.white,
                          disabledBackgroundColor:
                              Colors.grey[300],
                          disabledForegroundColor:
                              Colors.grey[600],
                        ),
                        child: Text(
                          available ? 'Add' : 'Sold Out',
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Quantity control button
  Widget quantityButton(
    IconData icon,
    VoidCallback onPressed,
  ) {
    return InkWell(
      onTap: onPressed,
      borderRadius: BorderRadius.circular(20),
      child: CircleAvatar(
        radius: 12,
        backgroundColor: Colors.brown,
        child: Icon(
          icon,
          size: 16,
          color: Colors.white,
        ),
      ),
    );
  }

  // Display cart bottom sheet
  void showCart() {
    if (cart.isEmpty) {
      showMessage('Your cart is empty.');
      return;
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(28),
        ),
      ),
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, updateSheet) {
            final entries = cart.entries.toList();

            return SafeArea(
              child: SizedBox(
                height: MediaQuery.of(context).size.height * 0.78,
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Your Cart',
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                        ),
                      ),

                      const SizedBox(height: 20),

                      Expanded(
                        child: entries.isEmpty
                            ? const Center(
                                child: Text('Your cart is empty'),
                              )
                            : ListView.builder(
                                itemCount: entries.length,
                                itemBuilder: (context, index) {
                                  final entry = entries[index];
                                  final item =
                                      findMenuItem(entry.key);

                                  if (item == null) {
                                    return const SizedBox.shrink();
                                  }

                                  final double price =
                                      ((item['price'] as num?) ?? 0)
                                          .toDouble();

                                  return Padding(
                                    padding: const EdgeInsets.only(
                                      bottom: 24,
                                    ),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                item['name'],
                                                style: const TextStyle(
                                                  fontWeight:
                                                      FontWeight.bold,
                                                  fontSize: 16,
                                                ),
                                              ),
                                              const SizedBox(height: 5),
                                              Text(formatPrice(price)),
                                            ],
                                          ),
                                        ),

                                        quantityButton(
                                          Icons.remove,
                                          () {
                                            decreaseQuantity(entry.key);
                                            updateSheet(() {});
                                          },
                                        ),

                                        Padding(
                                          padding:
                                              const EdgeInsets.symmetric(
                                            horizontal: 12,
                                          ),
                                          child: Text(
                                            '${cart[entry.key] ?? 0}',
                                          ),
                                        ),

                                        quantityButton(
                                          Icons.add,
                                          () {
                                            increaseQuantity(entry.key);
                                            updateSheet(() {});
                                          },
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              ),
                      ),

                      const Divider(),

                      Row(
                        mainAxisAlignment:
                            MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Total:',
                            style: TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.bold,
                            ),
                          ),

                          Text(
                            formatPrice(cartTotal),
                            style: const TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.bold,
                              color: Colors.brown,
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 18),

                      SizedBox(
                        width: double.infinity,
                        height: 52,
                        child: ElevatedButton(
                         onPressed: cart.isEmpty
                           ? null
                           : () {
                          Navigator.pop(sheetContext, true);
                           },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.brown,
                            foregroundColor: Colors.white,
                          ),
                          child: const Text(
                            'Proceed to Checkout',
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    ).then((proceedToCheckout) {
      if (!mounted) return;

      setState(() {});

      // Open checkout only after the cart sheet has closed.
      if (proceedToCheckout == true) {
        showCheckoutDialog();
      }
    });
  }

  // Display checkout dialog
  void showCheckoutDialog() {
    nameController.clear();

    DateTime pickupTime =
        DateTime.now().add(const Duration(minutes: 30));

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, updateDialog) {
            return AlertDialog(
              backgroundColor: const Color(0xFFFFF0E9),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
              ),
              title: const Text('Checkout'),

              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: nameController,
                      decoration: const InputDecoration(
                        labelText: 'Customer Name',
                        border: OutlineInputBorder(),
                      ),
                    ),

                    const SizedBox(height: 20),

                    const Text(
                      'Pickup Time',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                      ),
                    ),

                    const SizedBox(height: 8),

                    Text(
                      '${pickupTime.day}/'
                      '${pickupTime.month}/'
                      '${pickupTime.year} '
                      '${pickupTime.hour.toString().padLeft(2, '0')}:'
                      '${pickupTime.minute.toString().padLeft(2, '0')}',
                    ),

                    TextButton.icon(
                      onPressed: isSubmitting
                          ? null
                          : () async {
                              final date = await showDatePicker(
                                context: context,
                                initialDate: pickupTime,
                                firstDate: DateTime.now(),
                                lastDate: DateTime.now().add(
                                  const Duration(days: 30),
                                ),
                              );

                              if (!context.mounted || date == null) {
                                return;
                              }

                              final time = await showTimePicker(
                                context: context,
                                initialTime: TimeOfDay.fromDateTime(
                                  pickupTime,
                                ),
                              );

                              if (!context.mounted || time == null) {
                                return;
                              }

                              updateDialog(() {
                                pickupTime = DateTime(
                                  date.year,
                                  date.month,
                                  date.day,
                                  time.hour,
                                  time.minute,
                                );
                              });
                            },
                      icon: const Icon(Icons.access_time),
                      label: const Text('Select Pickup Time'),
                    ),
                  ],
                ),
              ),

              actions: [
                TextButton(
                  onPressed: isSubmitting
                      ? null
                      : () {
                          Navigator.pop(dialogContext);
                        },
                  child: const Text('Cancel'),
                ),

                ElevatedButton(
                  onPressed: isSubmitting
                      ? null
                      : () async {
                          if (nameController.text.trim().isEmpty) {
                            showMessage(
                              'Please enter your name.',
                            );
                            return;
                          }

                          if (pickupTime.isBefore(DateTime.now())) {
                            showMessage(
                              'Please select a future pickup time.',
                            );
                            return;
                          }

                          updateDialog(() {
                            isSubmitting = true;
                          });

                          final result = await submitOrder(
                            nameController.text.trim(),
                            pickupTime,
                          );

                          if (!dialogContext.mounted) return;

                          if (result != null) {
                            Navigator.pop(dialogContext);

                            // Show success dialog after checkout closes
                            WidgetsBinding.instance.addPostFrameCallback((_) {
                              if (mounted) {
                                showOrderSuccess(result);
                              }
                            });
                          } else {
                            updateDialog(() {
                              isSubmitting = false;
                            });
                          }
                        },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.brown,
                    foregroundColor: Colors.white,
                  ),
                  child: isSubmitting
                      ? const SizedBox(
                          height: 18,
                          width: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text('Place Order'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  // Submit order to Flask backend
  Future<Map<String, dynamic>?> submitOrder(
    String customerName,
    DateTime pickupTime,
  ) async {
    if (cart.isEmpty) {
      showMessage('Your cart is empty.');
      return null;
    }

    try {
      final orderItems = cart.entries.map((entry) {
        return {
          'menu_item_id': entry.key,
          'quantity': entry.value,
        };
      }).toList();

      final response = await http.post(
        Uri.parse('$apiUrl/orders'),
        headers: {
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'customer_name': customerName,
          'pickup_time': pickupTime.toIso8601String(),
          'items': orderItems,
        }),
      );

      final data = jsonDecode(response.body);

      if (response.statusCode == 201) {
        if (!mounted) return null;

        setState(() {
          cart.clear();

          // Reset checkout loading state
          isSubmitting = false;
        });

        await fetchMenu();

        return Map<String, dynamic>.from(data);
      }

      final message = data['error'] ?? 'Unable to place order';

      showMessage(message.toString());

      // Refresh stock if the order was rejected
      await fetchMenu();

      return null;
    } catch (e) {
      showMessage('Connection error: $e');
      return null;
    }
  }

  // Display successful order confirmation
  void showOrderSuccess(Map<String, dynamic> order) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return AlertDialog(
          backgroundColor: const Color(0xFFFFF0E9),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          title: const Center(
            child: Text('Order Successful!'),
          ),

          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Center(
                child: Icon(
                  Icons.check_circle,
                  color: Colors.green,
                  size: 55,
                ),
              ),

              const SizedBox(height: 16),

              Text('Order ID: #${order['order_id']}'),
              Text('Customer: ${order['customer_name']}'),

              Text(
                'Total: ${formatPrice(((order['total_amount'] as num?) ?? 0).toDouble())}',
              ),

              Text('Status: ${order['status']}'),
            ],
          ),

          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(context);
              },
              child: const Text(
                'Done',
                style: TextStyle(
                  color: Colors.brown,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Kopitiam Quick Order',
          style: TextStyle(
            fontWeight: FontWeight.bold,
          ),
        ),

        actions: [
          // Dashboard button
          IconButton(
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => DashboardScreen(
                    apiUrl: apiUrl,
                  ),
                ),
              );
            },
            icon: const Icon(Icons.dashboard),
            tooltip: 'Dashboard',
          ),

          // Order History button
          IconButton(
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => OrderHistoryScreen(
                    apiUrl: apiUrl,
                  ),
                ),
              );
            },
            icon: const Icon(Icons.receipt_long),
            tooltip: 'Order History',
          ),

          IconButton(
            onPressed: showCart,
            icon: Badge(
              label: Text('$totalCartItems'),
              isLabelVisible: totalCartItems > 0,
              child: const Icon(Icons.shopping_cart),
            ),
          ),
        ],
      ),

      body: isLoading
          ? const Center(
              child: CircularProgressIndicator(),
            )
          : errorMessage != null
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('Error: $errorMessage'),
                      const SizedBox(height: 12),

                      ElevatedButton(
                        onPressed: () {
                          setState(() {
                            isLoading = true;
                          });

                          fetchMenu();
                        },
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                )
              : RefreshIndicator(
                  onRefresh: fetchMenu,
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      const Text(
                        'Our Menu',
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                        ),
                      ),

                      const SizedBox(height: 18),

                      ...menuItems.map((item) {
                        return buildMenuCard(
                          Map<String, dynamic>.from(item),
                        );
                      }),

                      if (menuItems.isEmpty)
                        const Center(
                          child: Padding(
                            padding: EdgeInsets.all(30),
                            child: Text('No menu items available.'),
                          ),
                        ),

                      const SizedBox(height: 100),
                    ],
                  ),
                ),

      // Bottom cart button
      bottomNavigationBar: totalCartItems > 0
          ? SafeArea(
              minimum: const EdgeInsets.fromLTRB(
                16,
                8,
                16,
                12,
              ),
              child: SizedBox(
                height: 54,
                child: ElevatedButton(
                  onPressed: showCart,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.brown,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(30),
                    ),
                  ),
                  child: Text(
                    'View Cart ($totalCartItems items)  '
                    '${formatPrice(cartTotal)}',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            )
          : null,
    );
  }
}

// Order History Screen
class OrderHistoryScreen extends StatefulWidget {
  final String apiUrl;

  const OrderHistoryScreen({
    super.key,
    required this.apiUrl,
  });

  @override
  State<OrderHistoryScreen> createState() =>
      _OrderHistoryScreenState();
}

class _OrderHistoryScreenState extends State<OrderHistoryScreen> {
  List<dynamic> orders = [];

  bool isLoading = true;
  String? errorMessage;

  // Track orders that are currently being updated
  Set<int> updatingOrders = {};

  @override
  void initState() {
    super.initState();
    fetchOrders();
  }

  // Fetch all orders from Flask API
  Future<void> fetchOrders() async {
    try {
      final response = await http.get(
        Uri.parse('${widget.apiUrl}/orders'),
      );

      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);

        if (!mounted) return;

        setState(() {
          orders = data;
          isLoading = false;
          errorMessage = null;
        });
      } else {
        throw Exception('Failed to load order history');
      }
    } catch (e) {
      if (!mounted) return;

      setState(() {
        isLoading = false;
        errorMessage = e.toString();
      });
    }
  }

  // Get allowed next statuses based on current status
  List<String> getNextStatuses(String currentStatus) {
    switch (currentStatus) {
      case 'Pending':
        return ['Preparing', 'Cancelled'];

      case 'Preparing':
        return ['Ready', 'Cancelled'];

      case 'Ready':
        return ['Completed'];

      case 'Completed':
      case 'Cancelled':
        return [];

      default:
        return [];
    }
  }

  // Update order status through Flask API
  Future<void> updateOrderStatus(
    int orderId,
    String newStatus,
  ) async {
    setState(() {
      updatingOrders.add(orderId);
    });

    try {
      final response = await http.patch(
        Uri.parse(
          '${widget.apiUrl}/orders/$orderId/status',
        ),
        headers: {
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'status': newStatus,
        }),
      );

      final data = jsonDecode(response.body);

      if (response.statusCode == 200) {
        if (!mounted) return;

        setState(() {
          final index = orders.indexWhere(
            (order) => order['order_id'] == orderId,
          );

          if (index != -1) {
            orders[index]['status'] = newStatus;
          }
        });

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Order #$orderId status updated to $newStatus',
            ),
            duration: const Duration(seconds: 2),
          ),
        );
      } else {
        throw Exception(
          data['error'] ?? 'Unable to update order status',
        );
      }
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error: $e'),
          backgroundColor: Colors.red,
        ),
      );

      // Reload orders to ensure the displayed status is current
      await fetchOrders();
    } finally {
      if (mounted) {
        setState(() {
          updatingOrders.remove(orderId);
        });
      }
    }
  }

  // Format price
  String formatPrice(double price) {
    return 'RM ${price.toStringAsFixed(2)}';
  }

  // Format pickup time
  String formatDateTime(String dateTime) {
    final DateTime parsedDate = DateTime.parse(dateTime).toLocal();

    return '${parsedDate.day}/'
        '${parsedDate.month}/'
        '${parsedDate.year} '
        '${parsedDate.hour.toString().padLeft(2, '0')}:'
        '${parsedDate.minute.toString().padLeft(2, '0')}';
  }

  // Get status color
  Color getStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'completed':
        return Colors.green;

      case 'ready':
        return Colors.blue;

      case 'preparing':
        return Colors.orange;

      case 'cancelled':
        return Colors.red;

      default:
        return Colors.grey;
    }
  }

  // Display order card
  Widget buildOrderCard(Map<String, dynamic> order) {
    final int orderId = order['order_id'];

    final String status = order['status'] ?? 'Pending';

    final List<dynamic> items = order['items'] ?? [];

    final double totalAmount =
        ((order['total_amount'] as num?) ?? 0).toDouble();

    final bool isUpdating =
        updatingOrders.contains(orderId);

    final List<String> nextStatuses =
        getNextStatuses(status);

    return Card(
      color: const Color(0xFFFFF0EB),
      elevation: 2,
      margin: const EdgeInsets.only(bottom: 16),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Order ID and status
            Row(
              mainAxisAlignment:
                  MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Order #$orderId',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),

                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: getStatusColor(status)
                        .withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    status,
                    style: TextStyle(
                      color: getStatusColor(status),
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 12),

            // Customer information
            Row(
              children: [
                const Icon(
                  Icons.person,
                  size: 18,
                  color: Colors.brown,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    order['customer_name'] ?? 'Unknown',
                  ),
                ),
              ],
            ),

            const SizedBox(height: 8),

            // Pickup time
            Row(
              children: [
                const Icon(
                  Icons.access_time,
                  size: 18,
                  color: Colors.brown,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Pickup: ${formatDateTime(order['pickup_time'])}',
                  ),
                ),
              ],
            ),

            const SizedBox(height: 16),

            const Divider(),

            const SizedBox(height: 8),

            const Text(
              'Order Items',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 16,
              ),
            ),

            const SizedBox(height: 10),

            // Display ordered items
            ...items.map((item) {
              final String itemName =
                  item['name'] ?? 'Unknown item';

              final int quantity =
                  ((item['quantity'] as num?) ?? 0).toInt();

              // Backend returns unit_price, not price
              final double price =
                  ((item['unit_price'] as num?) ?? 0).toDouble();

              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  mainAxisAlignment:
                      MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        '$itemName x $quantity',
                      ),
                    ),

                    Text(
                      formatPrice(price * quantity),
                      style: const TextStyle(
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              );
            }),

            const Divider(),

            const SizedBox(height: 8),

            // Total amount
            Row(
              mainAxisAlignment:
                  MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Total Amount',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                  ),
                ),

                Text(
                  formatPrice(totalAmount),
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    color: Colors.brown,
                  ),
                ),
              ],
            ),

            const SizedBox(height: 16),

            const Divider(),

            const SizedBox(height: 8),

            // Update order status
            const Text(
              'Update Order Status',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 16,
              ),
            ),

            const SizedBox(height: 10),

            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    key: ValueKey('$orderId-$status'),
                    initialValue: status,
                    decoration: InputDecoration(
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      contentPadding:
                          const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                    ),

                    items: [
                      DropdownMenuItem<String>(
                        value: status,
                        child: Text(status),
                      ),

                      ...nextStatuses.map((value) {
                        return DropdownMenuItem<String>(
                          value: value,
                          child: Text(value),
                        );
                      }),
                    ],

                    onChanged: isUpdating || nextStatuses.isEmpty
                        ? null
                        : (newStatus) {
                            if (newStatus != null &&
                                newStatus != status) {
                              updateOrderStatus(
                                orderId,
                                newStatus,
                              );
                            }
                          },
                  ),
                ),

                const SizedBox(width: 12),

                if (isUpdating)
                  const SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                    ),
                  )
                else if (nextStatuses.isNotEmpty)
                  const Icon(
                    Icons.edit,
                    color: Colors.brown,
                  )
                else
                  const Icon(
                    Icons.lock,
                    color: Colors.grey,
                  ),
              ],
            ),

            if (nextStatuses.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'This order has reached its final status.',
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.grey[600],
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
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Order History',
          style: TextStyle(
            fontWeight: FontWeight.bold,
          ),
        ),

        actions: [
          IconButton(
            onPressed: () {
              setState(() {
                isLoading = true;
              });

              fetchOrders();
            },
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh',
          ),
        ],
      ),

      body: isLoading
          ? const Center(
              child: CircularProgressIndicator(),
            )
          : errorMessage != null
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('Error: $errorMessage'),

                      const SizedBox(height: 12),

                      ElevatedButton(
                        onPressed: () {
                          setState(() {
                            isLoading = true;
                          });

                          fetchOrders();
                        },
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                )
              : RefreshIndicator(
                  onRefresh: fetchOrders,
                  child: orders.isEmpty
                      ? ListView(
                          children: const [
                            SizedBox(height: 180),

                            Center(
                              child: Column(
                                children: [
                                  Icon(
                                    Icons.receipt_long,
                                    size: 65,
                                    color: Colors.grey,
                                  ),

                                  SizedBox(height: 16),

                                  Text(
                                    'No orders found.',
                                    style: TextStyle(
                                      fontSize: 16,
                                      color: Colors.grey,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        )
                      : ListView(
                          padding: const EdgeInsets.all(16),
                          children: [
                            const Text(
                              'Your Orders',
                              style: TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.bold,
                              ),
                            ),

                            const SizedBox(height: 18),

                            ...orders.map((order) {
                              return buildOrderCard(
                                Map<String, dynamic>.from(order),
                              );
                            }),
                          ],
                        ),
                ),
    );
  }
}

// Dashboard Screen
class DashboardScreen extends StatefulWidget {
  final String apiUrl;

  const DashboardScreen({
    super.key,
    required this.apiUrl,
  });

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  List<dynamic> orders = [];

  bool isLoading = true;
  String? errorMessage;

  @override
  void initState() {
    super.initState();
    fetchDashboardData();
  }

  // Fetch order data from Flask API
  Future<void> fetchDashboardData() async {
    try {
      final response = await http.get(
        Uri.parse('${widget.apiUrl}/orders'),
      );

      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);

        if (!mounted) return;

        setState(() {
          orders = data;
          isLoading = false;
          errorMessage = null;
        });
      } else {
        throw Exception('Failed to load dashboard data');
      }
    } catch (e) {
      if (!mounted) return;

      setState(() {
        isLoading = false;
        errorMessage = e.toString();
      });
    }
  }

  // Count orders by status
  int countOrders(String status) {
    return orders.where((order) {
      return order['status'] == status;
    }).length;
  }

  // Dashboard statistics card
  Widget buildStatCard(
    String title,
    int count,
    IconData icon,
    Color color,
  ) {
    return Card(
      color: const Color(0xFFFFF0EB),
      elevation: 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              color: color,
              size: 30,
            ),

            const SizedBox(height: 12),

            Text(
              '$count',
              style: const TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.bold,
              ),
            ),

            const SizedBox(height: 4),

            Text(
              title,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final int activeOrders =
        countOrders('Pending') +
        countOrders('Preparing') +
        countOrders('Ready');

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Dashboard',
          style: TextStyle(
            fontWeight: FontWeight.bold,
          ),
        ),

        actions: [
          IconButton(
            onPressed: () {
              setState(() {
                isLoading = true;
                errorMessage = null;
              });

              fetchDashboardData();
            },
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh',
          ),
        ],
      ),

      body: isLoading
          ? const Center(
              child: CircularProgressIndicator(),
            )
          : errorMessage != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Error: $errorMessage',
                          textAlign: TextAlign.center,
                        ),

                        const SizedBox(height: 12),

                        ElevatedButton(
                          onPressed: () {
                            setState(() {
                              isLoading = true;
                              errorMessage = null;
                            });

                            fetchDashboardData();
                          },
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  ),
                )
              : RefreshIndicator(
                  onRefresh: fetchDashboardData,
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      const Text(
                        'Order Overview',
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                        ),
                      ),

                      const SizedBox(height: 6),

                      Text(
                        'Monitor your kopitiam orders',
                        style: TextStyle(
                          color: Colors.grey[600],
                        ),
                      ),

                      const SizedBox(height: 20),

                      GridView.count(
                        crossAxisCount: 2,
                        shrinkWrap: true,
                        physics:
                            const NeverScrollableScrollPhysics(),
                        crossAxisSpacing: 12,
                        mainAxisSpacing: 12,
                        childAspectRatio: 1.00,
                        children: [
                          buildStatCard(
                            'Total Orders',
                            orders.length,
                            Icons.receipt_long,
                            Colors.brown,
                          ),

                          buildStatCard(
                            'Pending',
                            countOrders('Pending'),
                            Icons.pending_actions,
                            Colors.grey,
                          ),

                          buildStatCard(
                            'Preparing',
                            countOrders('Preparing'),
                            Icons.restaurant,
                            Colors.orange,
                          ),

                          buildStatCard(
                            'Ready',
                            countOrders('Ready'),
                            Icons.check_circle_outline,
                            Colors.blue,
                          ),

                          buildStatCard(
                            'Completed',
                            countOrders('Completed'),
                            Icons.task_alt,
                            Colors.green,
                          ),

                          buildStatCard(
                            'Cancelled',
                            countOrders('Cancelled'),
                            Icons.cancel_outlined,
                            Colors.red,
                          ),
                        ],
                      ),

                      const SizedBox(height: 20),

                      const Text(
                        'Dashboard Summary',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),

                      const SizedBox(height: 12),

                      Card(
                        color: const Color(0xFFFFF0EB),
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  const Text('Total Orders'),
                                  Text(
                                    '${orders.length}',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),

                              const Divider(),

                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  const Text('Active Orders'),
                                  Text(
                                    '$activeOrders',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),

                              const Divider(),

                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  const Text('Completed Orders'),
                                  Text(
                                    '${countOrders('Completed')}',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),

                              const Divider(),

                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  const Text('Cancelled Orders'),
                                  Text(
                                    '${countOrders('Cancelled')}',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
    );
  }
}
