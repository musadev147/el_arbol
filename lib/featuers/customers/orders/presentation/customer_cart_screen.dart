import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:get/get.dart';
import 'package:el_arbol/common_wigdets/custom_navigation.dart';
import '../../../../common_wigdets/custom_app_loading.dart';
import 'package:el_arbol/common_wigdets/user_role.dart';
import '../../../../constants/app_assets/assets_icons.dart';
import '../data/customer_orders_rx.dart';
import 'customer_checkout_screen.dart';

class CustomerCartScreen extends StatefulWidget {
  final RxList<Map<String, dynamic>>? cartItems;

  const CustomerCartScreen({
    super.key,
    this.cartItems,
  });

  @override
  State<CustomerCartScreen> createState() => _CustomerCartScreenState();
}

class _CustomerCartScreenState extends State<CustomerCartScreen> {
  late final CustomerCartRx _cartRx;

  @override
  void initState() {
    super.initState();
    _cartRx = CustomerCartRx.instance;
    _cartRx.fetchBasket();
  }

  @override
  void dispose() {
    _cartRx.dispose();
    super.dispose();
  }

  void _handleBack() {
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    } else {
      Get.offAll(() => const CustomNavigation(role: UserRole.customer, initialIndex: 0));
    }
  }

  double _extractFinalPrice(dynamic item) {
    if (item == null) return 0.0;
    final details = (item is Map && item['product_details'] is Map)
        ? Map<String, dynamic>.from(item['product_details'])
        : (item is Map && item['product'] is Map)
            ? Map<String, dynamic>.from(item['product'])
            : (item is Map) ? Map<String, dynamic>.from(item) : <String, dynamic>{};

    final double discountPrice = double.tryParse(
      details['discount_price']?.toString() ??
      details['discountPrice']?.toString() ??
      details['sale_price']?.toString() ??
      details['sell_price']?.toString() ??
      (item is Map ? (item['discount_price']?.toString() ?? item['discountPrice']?.toString()) : null) ??
      ''
    ) ?? 0.0;

    if (discountPrice > 0) return discountPrice;

    final double regularPrice = double.tryParse(
      details['price']?.toString() ??
      details['regular_price']?.toString() ??
      (item is Map ? (item['price']?.toString() ?? item['unit_price']?.toString() ?? item['product_price']?.toString()) : null) ??
      '0.0'
    ) ?? 0.0;

    return regularPrice;
  }

  double _extractOriginalPrice(dynamic item) {
    if (item == null) return 0.0;
    final details = (item is Map && item['product_details'] is Map)
        ? Map<String, dynamic>.from(item['product_details'])
        : (item is Map && item['product'] is Map)
            ? Map<String, dynamic>.from(item['product'])
            : (item is Map) ? Map<String, dynamic>.from(item) : <String, dynamic>{};

    return double.tryParse(
      details['price']?.toString() ??
      details['regular_price']?.toString() ??
      details['original_price']?.toString() ??
      details['originalPrice']?.toString() ??
      (item is Map ? (item['original_price']?.toString() ?? item['price']?.toString()) : null) ??
      '0.0'
    ) ?? 0.0;
  }

  double getSubtotal(List<dynamic> items) {
    double sum = 0.0;
    for (var item in items) {
      final price = _extractFinalPrice(item);
      final quantity = (item is Map && item['quantity'] is int)
          ? (item['quantity'] as int)
          : (int.tryParse(item is Map ? (item['quantity']?.toString() ?? '1') : '1') ?? 1);
      sum += price * quantity;
    }
    return sum;
  }

  @override
  Widget build(BuildContext context) {
    const Color primaryColor = Color(0xFF00694C);

    return Scaffold(
      backgroundColor: const Color(0xFFFAFAF8),
      appBar: AppBar(
        title: const Text(
          'My Cart',
          style: TextStyle(
            color: Color(0xFF151E13),
            fontFamily: 'Poppins',
            fontWeight: FontWeight.bold,
          ),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Color(0xFF151E13)),
          onPressed: _handleBack,
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, color: Color(0xFF151E13)),
            onPressed: () => _cartRx.fetchBasket(),
          ),
        ],
      ),
      body: StreamBuilder(
        stream: _cartRx.valueStreamData,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const CustomAppLoading(message: 'Loading your basket...');
          }

          final basketData = snapshot.data;
          final List<dynamic> items = (basketData != null && basketData is Map) ? (basketData['items'] as List? ?? []) : [];

          if (items.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.shopping_cart_outlined,
                    size: 80.r,
                    color: Colors.grey.shade400,
                  ),
                  SizedBox(height: 16.h),
                  Text(
                    'Your cart is empty',
                    style: TextStyle(
                      fontSize: 16.sp,
                      fontWeight: FontWeight.bold,
                      color: Colors.grey.shade600,
                    ),
                  ),
                  SizedBox(height: 8.h),
                  Text(
                    'Add some items from the shop to get started.',
                    style: TextStyle(
                      fontSize: 12.sp,
                      color: Colors.grey.shade500,
                    ),
                  ),
                  SizedBox(height: 24.h),
                  ElevatedButton(
                    onPressed: _handleBack,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: primaryColor,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12.r),
                      ),
                      padding: EdgeInsets.symmetric(horizontal: 24.w, vertical: 12.h),
                    ),
                    child: const Text(
                      'Browse Products',
                      style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
            );
          }

          final outOfStockItems = <String>[];
          final exceedsStockItems = <String>[];

          for (var it in items) {
            final d = (it is Map && it['product_details'] is Map)
                ? Map<String, dynamic>.from(it['product_details'])
                : (it is Map && it['product'] is Map)
                    ? Map<String, dynamic>.from(it['product'])
                    : (it is Map) ? Map<String, dynamic>.from(it) : <String, dynamic>{};
            int? st;
            if (d['stock'] != null) {
              st = d['stock'] is int ? d['stock'] : int.tryParse(d['stock'].toString());
            } else if (it is Map && it['stock'] != null) {
              st = it['stock'] is int ? it['stock'] : int.tryParse(it['stock'].toString());
            }
            final q = it is Map ? (it['quantity'] as int? ?? 1) : 1;
            final n = d['name'] ?? it['name'] ?? 'Product';
            if (st != null && st <= 0) {
              outOfStockItems.add('$n');
            } else if (st != null && q > st) {
              exceedsStockItems.add('$n ($q in cart, only $st available)');
            }
          }

          final bool hasStockIssues = outOfStockItems.isNotEmpty || exceedsStockItems.isNotEmpty;

          return Column(
            children: [
              Expanded(
                child: ListView.builder(
                  padding: EdgeInsets.all(16.r),
                  itemCount: items.length,
                  itemBuilder: (context, index) {
                    final item = items[index];
                    final itemId = item['id']?.toString() ?? '';
                    final details = (item is Map && item['product_details'] is Map)
                        ? Map<String, dynamic>.from(item['product_details'])
                        : (item is Map && item['product'] is Map)
                            ? Map<String, dynamic>.from(item['product'])
                            : (item is Map) ? Map<String, dynamic>.from(item) : <String, dynamic>{};
                    final name = details['name'] ?? 'Product';
                    final price = _extractFinalPrice(item);
                    final originalPrice = _extractOriginalPrice(item);
                    final bool onSale = originalPrice > price && price > 0;
                    final imageUrl = details['thumbnail_url'] ?? details['image_url'] ?? details['image'] ?? 'https://via.placeholder.com/150';
                    final quantity = item['quantity'] as int? ?? 1;

                    int? availableStock;
                    if (details['stock'] != null) {
                      availableStock = details['stock'] is int ? details['stock'] : int.tryParse(details['stock'].toString());
                    } else if (item is Map && item['stock'] != null) {
                      availableStock = item['stock'] is int ? item['stock'] : int.tryParse(item['stock'].toString());
                    }

                    final bool isOutOfStock = availableStock != null && availableStock <= 0;
                    final bool exceedsStock = availableStock != null && availableStock > 0 && quantity > availableStock;

                    return Container(
                      margin: EdgeInsets.only(bottom: 16.h),
                      padding: EdgeInsets.all(12.r),
                      decoration: BoxDecoration(
                        color: isOutOfStock ? Colors.red.shade50.withValues(alpha: 0.35) : Colors.white,
                        borderRadius: BorderRadius.circular(16.r),
                        border: Border.all(
                          color: isOutOfStock
                              ? Colors.red.shade300
                              : (exceedsStock ? Colors.orange.shade300 : Colors.grey.shade100),
                          width: (isOutOfStock || exceedsStock) ? 1.5 : 1.0,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.01),
                            blurRadius: 10,
                          )
                        ],
                      ),
                      child: Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(12.r),
                            child: (imageUrl.toString().startsWith('http'))
                                ? Image.network(
                                    imageUrl,
                                    width: 70.w,
                                    height: 70.w,
                                    fit: BoxFit.cover,
                                    errorBuilder: (context, error, stackTrace) => Container(
                                      width: 70.w,
                                      height: 70.w,
                                      color: Colors.green.shade50,
                                      padding: EdgeInsets.all(12.r),
                                      child: Image.asset(AssetsIcons.logoIcons, fit: BoxFit.contain),
                                    ),
                                  )
                                : Container(
                                    width: 70.w,
                                    height: 70.w,
                                    color: Colors.green.shade50,
                                    padding: EdgeInsets.all(12.r),
                                    child: Image.asset(AssetsIcons.logoIcons, fit: BoxFit.contain),
                                  ),
                          ),
                          SizedBox(width: 16.w),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        name,
                                        style: TextStyle(
                                          fontSize: 14.sp,
                                          fontWeight: FontWeight.bold,
                                          color: isOutOfStock ? Colors.grey.shade700 : const Color(0xFF151E13),
                                        ),
                                      ),
                                    ),
                                    if (isOutOfStock)
                                      Container(
                                        padding: EdgeInsets.symmetric(horizontal: 6.w, vertical: 2.h),
                                        decoration: BoxDecoration(
                                          color: Colors.red.shade700,
                                          borderRadius: BorderRadius.circular(6.r),
                                        ),
                                        child: const Text(
                                          'OUT OF STOCK',
                                          style: TextStyle(
                                            color: Colors.white,
                                            fontSize: 8.5,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                                SizedBox(height: 4.h),
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.center,
                                  children: [
                                    Text(
                                      '€${price.toStringAsFixed(2)}',
                                      style: TextStyle(
                                        fontSize: 13.sp,
                                        fontWeight: FontWeight.bold,
                                        color: isOutOfStock ? Colors.grey : Colors.amber.shade800,
                                      ),
                                    ),
                                    if (onSale) ...[
                                      SizedBox(width: 6.w),
                                      Text(
                                        '€${originalPrice.toStringAsFixed(2)}',
                                        style: TextStyle(
                                          fontSize: 11.sp,
                                          color: Colors.grey,
                                          decoration: TextDecoration.lineThrough,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                                if (isOutOfStock) ...[
                                  SizedBox(height: 4.h),
                                  Row(
                                    children: [
                                      Icon(Icons.error_outline, size: 13.r, color: Colors.red.shade700),
                                      SizedBox(width: 4.w),
                                      Expanded(
                                        child: Text(
                                          'Item unavailable. Please remove it.',
                                          style: TextStyle(
                                            fontSize: 10.5.sp,
                                            color: Colors.red.shade700,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ] else if (exceedsStock) ...[
                                  SizedBox(height: 4.h),
                                  Row(
                                    children: [
                                      Icon(Icons.warning_amber_rounded, size: 13.r, color: Colors.orange.shade800),
                                      SizedBox(width: 4.w),
                                      Expanded(
                                        child: Text(
                                          'Only $availableStock in stock. Reduce qty.',
                                          style: TextStyle(
                                            fontSize: 10.5.sp,
                                            color: Colors.orange.shade800,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                                SizedBox(height: 8.h),
                                Row(
                                  children: [
                                    // Minus Button
                                    InkWell(
                                      onTap: () {
                                        if (quantity > 1) {
                                          _cartRx.updateQuantity(itemId, quantity - 1);
                                        } else {
                                          _cartRx.removeItem(itemId);
                                        }
                                      },
                                      child: Container(
                                        padding: EdgeInsets.all(4.r),
                                        decoration: BoxDecoration(
                                          color: Colors.grey.shade100,
                                          shape: BoxShape.circle,
                                        ),
                                        child: const Icon(Icons.remove, size: 16),
                                      ),
                                    ),
                                    SizedBox(width: 12.w),
                                    Text(
                                      '$quantity',
                                      style: TextStyle(
                                        fontSize: 14.sp,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    SizedBox(width: 12.w),
                                    // Plus Button
                                    InkWell(
                                      onTap: isOutOfStock
                                          ? null
                                          : () {
                                              if (availableStock != null && quantity >= availableStock) {
                                                Fluttertoast.showToast(
                                                  msg: "Maximum available stock limit reached ($availableStock in stock)",
                                                  backgroundColor: Colors.amber.shade900,
                                                  textColor: Colors.white,
                                                );
                                                return;
                                              }
                                              _cartRx.updateQuantity(itemId, quantity + 1);
                                            },
                                      child: Container(
                                        padding: EdgeInsets.all(4.r),
                                        decoration: BoxDecoration(
                                          color: (isOutOfStock || (availableStock != null && quantity >= availableStock))
                                              ? Colors.grey.shade200
                                              : Colors.grey.shade100,
                                          shape: BoxShape.circle,
                                        ),
                                        child: Icon(
                                          Icons.add,
                                          size: 16,
                                          color: (isOutOfStock || (availableStock != null && quantity >= availableStock))
                                              ? Colors.grey.shade400
                                              : Colors.black87,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            onPressed: () {
                              _cartRx.removeItem(itemId);
                            },
                            icon: const Icon(Icons.delete_outline, color: Colors.red),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
              // Bottom Bar Summary
              Container(
                padding: EdgeInsets.all(20.r),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.only(
                    topLeft: Radius.circular(24.r),
                    topRight: Radius.circular(24.r),
                  ),
                  border: Border.all(color: Colors.grey.shade200),
                ),
                child: SafeArea(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (hasStockIssues)
                        Container(
                          margin: EdgeInsets.only(bottom: 14.h),
                          padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 8.h),
                          decoration: BoxDecoration(
                            color: Colors.red.shade50,
                            borderRadius: BorderRadius.circular(10.r),
                            border: Border.all(color: Colors.red.shade200),
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.warning_amber_rounded, color: Colors.red.shade700, size: 18.r),
                              SizedBox(width: 8.w),
                              Expanded(
                                child: Text(
                                  'Some items in your cart have stock issues. Please adjust or remove them before checkout.',
                                  style: TextStyle(
                                    color: Colors.red.shade900,
                                    fontSize: 11.sp,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Subtotal',
                            style: TextStyle(
                              fontSize: 14.sp,
                              color: Colors.grey.shade600,
                            ),
                          ),
                          Text(
                            '€${getSubtotal(items).toStringAsFixed(2)}',
                            style: TextStyle(
                              fontSize: 18.sp,
                              fontWeight: FontWeight.bold,
                              color: const Color(0xFF151E13),
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: 16.h),
                      SizedBox(
                        width: double.infinity,
                        height: 50.h,
                        child: ElevatedButton(
                          onPressed: () {
                            if (hasStockIssues) {
                              showDialog(
                                context: context,
                                builder: (ctx) => AlertDialog(
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16.r)),
                                  title: Row(
                                    children: [
                                      const Icon(Icons.error_outline, color: Colors.red),
                                      SizedBox(width: 8.w),
                                      const Text('Stock Alert'),
                                    ],
                                  ),
                                  content: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      const Text(
                                        'Cannot proceed to checkout because some items have stock issues:',
                                        style: TextStyle(fontSize: 13),
                                      ),
                                      SizedBox(height: 10.h),
                                      if (outOfStockItems.isNotEmpty) ...[
                                        const Text('Out of Stock:', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.red, fontSize: 12)),
                                        ...outOfStockItems.map((n) => Padding(
                                          padding: EdgeInsets.only(left: 8.w, top: 2.h),
                                          child: Text('• $n', style: const TextStyle(fontSize: 12, color: Colors.red)),
                                        )),
                                        SizedBox(height: 6.h),
                                      ],
                                      if (exceedsStockItems.isNotEmpty) ...[
                                        const Text('Exceeds Available Stock:', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.orange, fontSize: 12)),
                                        ...exceedsStockItems.map((n) => Padding(
                                          padding: EdgeInsets.only(left: 8.w, top: 2.h),
                                          child: Text('• $n', style: const TextStyle(fontSize: 12, color: Colors.orange)),
                                        )),
                                        SizedBox(height: 6.h),
                                      ],
                                      const Text(
                                        'Please adjust quantity or delete the out-of-stock items.',
                                        style: TextStyle(fontSize: 12, color: Colors.grey),
                                      ),
                                    ],
                                  ),
                                  actions: [
                                    TextButton(
                                      onPressed: () => Navigator.pop(ctx),
                                      child: const Text('OK'),
                                    ),
                                  ],
                                ),
                              );
                              return;
                            }

                            Get.to(() => const CustomerCheckoutScreen())?.then((_) {
                              _cartRx.fetchBasket();
                            });
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: hasStockIssues ? Colors.grey.shade400 : primaryColor,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12.r),
                            ),
                          ),
                          child: const Text(
                            'Proceed to Checkout',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
