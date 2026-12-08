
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
        useMaterial3: true,
      ),
      home: const MenuScreen(),
    );
  }
}

class CartItem {
  final Map<String, dynamic> food;
  int quantity;

  CartItem({
    required this.food,
    this.quantity = 1,
  });
}

class MenuScreen extends StatefulWidget {
  const MenuScreen({super.key});

  @override
  State<MenuScreen> createState() => _MenuScreenState();
}

class _MenuScreenState extends State<MenuScreen> {
  final String apiUrl = 'http://10.0.2.2:5000';

  List<dynamic> menuItems = [];
  final Map<int, CartItem> cart = {};

  bool isLoading = true;
  bool isSubmitting = false;
  String? errorMessage;

  int get cartCount {
    return cart.values.fold(
      0,
      (sum, item) => sum + item.quantity,
    );
  }

  double get cartTotal {
    double total = 0;

    for (final item in cart.values) {
      total +=
          (item.food['price'] as num).toDouble() *
          item.quantity;
    }

    return total;
  }

  @override
  void initState() {
    super.initState();
    fetchMenu();
  }

  // Fetch menu from Flask API
  Future<void> fetchMenu() async {
    try {
      final response = await http.get(
        Uri.parse('$apiUrl/menu'),
      );

      if (!mounted) return;

      if (response.statusCode == 200) {
        setState(() {
          menuItems = jsonDecode(response.body);
          isLoading = false;
          errorMessage = null;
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

  // Add food to cart
  void addToCart(Map<String, dynamic> food) {
    final int id = food['id'];
    final int stock = food['stock_quantity'];

    if (food['available'] != true || stock <= 0) {
      showMessage('This item is unavailable');
      return;
    }

    setState(() {
      if (cart.containsKey(id)) {
        if (cart[id]!.quantity < stock) {
          cart[id]!.quantity++;
        } else {
          showMessage('Maximum available stock reached');
        }
      } else {
        cart[id] = CartItem(food: food);
      }
    });
  }

  // Decrease quantity
  void decreaseQuantity(int id) {
    if (!cart.containsKey(id)) return;

    setState(() {
      if (cart[id]!.quantity > 1) {
        cart[id]!.quantity--;
      } else {
        cart.remove(id);
      }
    });
  }

  // Display message
  void showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  // Shopping cart
  void showCart() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return Padding(
              padding: const EdgeInsets.all(20),
              child: SizedBox(
                height:
                    MediaQuery.of(context).size.height * 0.65,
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

                    const SizedBox(height: 16),

                    Expanded(
                      child: cart.isEmpty
                          ? const Center(
                              child: Text('Your cart is empty'),
                            )
                          : ListView(
                              children: cart.entries.map((entry) {
                                final id = entry.key;
                                final item = entry.value;
                                final price =
                                    (item.food['price'] as num)
                                        .toDouble();

                                return ListTile(
                                  title: Text(
                                    item.food['name'],
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  subtitle: Text(
                                    'RM ${price.toStringAsFixed(2)}',
                                  ),
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      IconButton(
                                        icon: const Icon(
                                          Icons.remove_circle,
                                          color: Colors.brown,
                                        ),
                                        onPressed: () {
                                          decreaseQuantity(id);
                                          setModalState(() {});
                                        },
                                      ),
                                      Text('${item.quantity}'),
                                      IconButton(
                                        icon: const Icon(
                                          Icons.add_circle,
                                          color: Colors.brown,
                                        ),
                                        onPressed: () {
                                          addToCart(item.food);
                                          setModalState(() {});
                                        },
                                      ),
                                    ],
                                  ),
                                );
                              }).toList(),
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
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          'RM ${cartTotal.toStringAsFixed(2)}',
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: Colors.brown,
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 16),

                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.brown,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.all(15),
                        ),
                        onPressed: cart.isEmpty || isSubmitting
                            ? null
                            : () {
                                Navigator.pop(sheetContext);
                                checkout();
                              },
                        child: const Text(
                          'Proceed to Checkout',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  // Checkout screen
  Future<void> checkout() async {
    final nameController = TextEditingController();

    DateTime pickupTime =
        DateTime.now().add(const Duration(minutes: 30));

    try {
      await showDialog(
        context: context,
        builder: (dialogContext) {
          return StatefulBuilder(
            builder: (context, setDialogState) {
              return AlertDialog(
                title: const Text('Checkout'),
                content: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: nameController,
                      decoration: const InputDecoration(
                        labelText: 'Customer Name',
                        border: OutlineInputBorder(),
                      ),
                    ),

                    const SizedBox(height: 16),

                    const Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'Pickup Time',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),

                    const SizedBox(height: 8),

                    Text(
                      '${pickupTime.day}/${pickupTime.month}/'
                      '${pickupTime.year} '
                      '${pickupTime.hour.toString().padLeft(2, '0')}:'
                      '${pickupTime.minute.toString().padLeft(2, '0')}',
                    ),

                    TextButton.icon(
                      icon: const Icon(Icons.access_time),
                      label: const Text('Select Pickup Time'),
                      onPressed: () async {
                        final date = await showDatePicker(
                          context: context,
                          initialDate: pickupTime,
                          firstDate: DateTime.now(),
                          lastDate: DateTime.now().add(
                            const Duration(days: 30),
                          ),
                        );

                        // Check context after async operation
                        if (!context.mounted || date == null) {
                          return;
                        }

                        final time = await showTimePicker(
                          context: context,
                          initialTime:
                              TimeOfDay.fromDateTime(pickupTime),
                        );

                        // Check context again
                        if (!context.mounted || time == null) {
                          return;
                        }

                        setDialogState(() {
                          pickupTime = DateTime(
                            date.year,
                            date.month,
                            date.day,
                            time.hour,
                            time.minute,
                          );
                        });
                      },
                    ),
                  ],
                ),

                actions: [
                  TextButton(
                    onPressed: () {
                      Navigator.pop(dialogContext);
                    },
                    child: const Text('Cancel'),
                  ),

                  ElevatedButton(
                    onPressed: () {
                      if (nameController.text.trim().isEmpty) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Please enter customer name',
                            ),
                          ),
                        );
                        return;
                      }

                      if (!pickupTime.isAfter(DateTime.now())) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Please select a future pickup time',
                            ),
                          ),
                        );
                        return;
                      }

                      final customerName =
                          nameController.text.trim();

                      Navigator.pop(dialogContext);

                      submitOrder(
                        customerName,
                        pickupTime,
                      );
                    },
                    child: const Text('Place Order'),
                  ),
                ],
              );
            },
          );
        },
      );
    } finally {
      nameController.dispose();
    }
  }

  // Submit order to Flask API
  Future<void> submitOrder(
    String customerName,
    DateTime pickupTime,
  ) async {
    if (cart.isEmpty) return;

    setState(() {
      isSubmitting = true;
    });

    try {
      final orderItems = cart.entries.map((entry) {
        return {
          'menu_item_id': entry.key,
          'quantity': entry.value.quantity,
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

      final result = jsonDecode(response.body);

      if (response.statusCode == 201) {
        final orderId = result['order_id'];

        setState(() {
          cart.clear();
        });

        await fetchMenu();

        if (!mounted) return;

        showDialog(
          context: context,
          builder: (dialogContext) {
            return AlertDialog(
              title: const Text('Order Successful!'),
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
                  const SizedBox(height: 12),
                  Text('Order ID: #$orderId'),
                  Text('Customer: $customerName'),
                  Text(
                    'Total: RM '
                    '${(result['total_amount'] as num).toStringAsFixed(2)}',
                  ),
                  Text('Status: ${result['status']}'),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    Navigator.pop(dialogContext);
                  },
                  child: const Text('Done'),
                ),
              ],
            );
          },
        );
      } else {
        throw Exception(
          result['error'] ?? 'Unable to place order',
        );
      }
    } catch (e) {
      if (!mounted) return;
      showMessage('Order failed: $e');
    } finally {
      if (mounted) {
        setState(() {
          isSubmitting = false;
        });
      }
    }
  }

  // Main application interface
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[100],

      appBar: AppBar(
        title: const Text(
          'Kopitiam Quick Order',
          style: TextStyle(
            fontWeight: FontWeight.bold,
          ),
        ),
        backgroundColor: Colors.brown,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            onPressed: showCart,
            icon: Badge(
              label: Text('$cartCount'),
              isLabelVisible: cartCount > 0,
              child: const Icon(Icons.shopping_cart),
            ),
          ),
          const SizedBox(width: 8),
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
                    padding: const EdgeInsets.fromLTRB(
                      16, 16, 16, 100,
                    ),
                    children: [
                      const Text(
                        'Our Menu',
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                        ),
                      ),

                      const SizedBox(height: 16),

                      ...menuItems.map((food) {
                        final int id = food['id'];
                        final bool available =
                            food['available'] == true;
                        final CartItem? cartItem = cart[id];
                        final double price =
                            (food['price'] as num).toDouble();

                        return Card(
                          margin: const EdgeInsets.only(
                            bottom: 12,
                          ),
                          elevation: 2,
                          color: const Color(0xFFFFF0EB),
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Row(
                              children: [
                                const CircleAvatar(
                                  backgroundColor:
                                      Color(0xFFFFE0B2),
                                  child: Icon(
                                    Icons.restaurant,
                                    color: Colors.brown,
                                  ),
                                ),

                                const SizedBox(width: 12),

                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        food['name'],
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 16,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        'RM ${price.toStringAsFixed(2)}',
                                      ),
                                      Text(
                                        'Stock: ${food['stock_quantity']}',
                                      ),
                                    ],
                                  ),
                                ),

                                const SizedBox(width: 8),

                                SizedBox(
                                  width: 125,
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        available
                                            ? 'Available'
                                            : 'Sold Out',
                                        style: TextStyle(
                                          color: available
                                              ? Colors.green
                                              : Colors.red,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 12,
                                        ),
                                      ),

                                      const SizedBox(height: 8),

                                      if (available)
                                        if (cartItem == null)
                                          ElevatedButton(
                                            onPressed: () {
                                              addToCart(food);
                                            },
                                            style: ElevatedButton.styleFrom(
                                              backgroundColor:
                                                  Colors.brown,
                                              foregroundColor:
                                                  Colors.white,
                                              minimumSize:
                                                  const Size(75, 34),
                                            ),
                                            child: const Text('Add'),
                                          )
                                        else
                                          Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            children: [
                                              IconButton(
                                                visualDensity:
                                                    VisualDensity.compact,
                                                constraints:
                                                    const BoxConstraints(
                                                  minWidth: 32,
                                                  minHeight: 32,
                                                ),
                                                padding: EdgeInsets.zero,
                                                icon: const Icon(
                                                  Icons.remove_circle,
                                                  color: Colors.brown,
                                                  size: 22,
                                                ),
                                                onPressed: () {
                                                  decreaseQuantity(id);
                                                },
                                              ),

                                              Text(
                                                '${cartItem.quantity}',
                                                style: const TextStyle(
                                                  fontWeight:
                                                      FontWeight.bold,
                                                ),
                                              ),

                                              IconButton(
                                                visualDensity:
                                                    VisualDensity.compact,
                                                constraints:
                                                    const BoxConstraints(
                                                  minWidth: 32,
                                                  minHeight: 32,
                                                ),
                                                padding: EdgeInsets.zero,
                                                icon: const Icon(
                                                  Icons.add_circle,
                                                  color: Colors.brown,
                                                  size: 22,
                                                ),
                                                onPressed: () {
                                                  addToCart(food);
                                                },
                                              ),
                                            ],
                                          ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }),
                    ],
                  ),
                ),

      // Bottom cart button
      bottomNavigationBar: cartCount > 0
          ? SafeArea(
              minimum: const EdgeInsets.all(16),
              child: SizedBox(
                height: 55,
                child: ElevatedButton(
                  onPressed: isSubmitting ? null : showCart,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.brown,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(30),
                    ),
                  ),
                  child: isSubmitting
                      ? const CircularProgressIndicator(
                          color: Colors.white,
                        )
                      : Text(
                          'View Cart ($cartCount items)  '
                          'RM ${cartTotal.toStringAsFixed(2)}',
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                          ),
                        ),
                ),
              ),
            )
          : null,
    );
  }
}
