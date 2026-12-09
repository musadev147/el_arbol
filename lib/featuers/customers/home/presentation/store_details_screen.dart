import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:get/get.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../common_wigdets/app_shimmer.dart';
import '../../../../common_wigdets/custom_app_loading.dart';
import '../../orders/data/customer_orders_rx.dart';
import '../../orders/presentation/customer_cart_screen.dart';
import 'data/rx.dart';
import 'model/get_product_model.dart';
import 'product_details_screen.dart';
import 'utils/store_schedule_helper.dart';

class StoreDetailsScreen extends StatefulWidget {
  final Map<String, dynamic> store;

  const StoreDetailsScreen({
    super.key,
    required this.store,
  });

  @override
  State<StoreDetailsScreen> createState() => _StoreDetailsScreenState();
}

class _StoreDetailsScreenState extends State<StoreDetailsScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  String _selectedCategory = 'All';
  StreamSubscription? _productSubscription;
  Timer? _clockTimer;
  List<Results> _apiProducts = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _initProducts();
    CustomerCartRx.instance.fetchBasket();
    _clockTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  void _initProducts() {
    final rx = GetProductRx.instance;
    final currentData = rx.valueStreamData.valueOrNull;
    if (currentData != null && currentData.results != null && currentData.results!.isNotEmpty) {
      _apiProducts = currentData.results!;
      _isLoading = false;
    } else {
      rx.fetchProducts();
    }

    _productSubscription = rx.valueStreamData.listen((data) {
      if (data.results != null && mounted) {
        setState(() {
          _apiProducts = data.results!;
          _isLoading = false;
        });
      }
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    _productSubscription?.cancel();
    _clockTimer?.cancel();
    super.dispose();
  }

  Future<void> _launchDirections() async {
    final lat = widget.store['lat'];
    final lng = widget.store['lng'];
    final mapLink = widget.store['mapLink'] ?? widget.store['map_url'] ?? '';
    String url = '';
    if (lat != null && lng != null && lat.toString().isNotEmpty && lng.toString().isNotEmpty) {
      url = 'https://www.google.com/maps/search/?api=1&query=$lat,$lng';
    } else if (mapLink.toString().isNotEmpty) {
      url = mapLink.toString();
    } else {
      url = 'https://maps.google.com/?q=${Uri.encodeComponent(widget.store['address'] ?? widget.store['name'] ?? 'El Arbol')}';
    }
    if (url.isNotEmpty) {
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    }
  }

  /// Extracts and filters products that belong to this specific store / shop
  List<Map<String, dynamic>> get _storeProducts {
    final storeId = widget.store['id']?.toString() ?? '';
    final storeName = (widget.store['name'] ?? '').toString().toLowerCase().trim();

    final List<Map<String, dynamic>> matchedList = [];

    for (var p in _apiProducts) {
      bool isMatch = false;
      int? specificStoreStock;

      // 1. Check matching stores in product.stores
      if (p.stores != null && p.stores!.isNotEmpty) {
        for (var s in p.stores!) {
          if (s.id?.toString() == storeId ||
              (s.name != null && s.name!.toLowerCase().trim() == storeName)) {
            isMatch = true;
            break;
          }
        }
      }

      // 2. Check matching store stocks in product.storeStocks
      if (p.storeStocks != null && p.storeStocks!.isNotEmpty) {
        for (var ss in p.storeStocks!) {
          if (ss.store?.toString() == storeId ||
              (ss.storeName != null && ss.storeName!.toLowerCase().trim() == storeName)) {
            isMatch = true;
            specificStoreStock = ss.stock;
            break;
          }
        }
      }

      // 3. Check matching shop
      if (!isMatch && p.shop != null) {
        if (p.shop!.id?.toString() == storeId ||
            (p.shop!.name != null && p.shop!.name!.toLowerCase().trim() == storeName)) {
          isMatch = true;
        }
      }

      // If matched, format product data
      if (isMatch) {
        final double originalPrice = double.tryParse(p.price ?? '') ?? 0.0;
        final double discountPrice = double.tryParse(p.discountPrice ?? '') ?? 0.0;
        final double finalPrice = (discountPrice > 0) ? discountPrice : originalPrice;
        final bool onSale = discountPrice > 0;

        final int stock = specificStoreStock ?? p.stock ?? 10;

        final List<String> extractedImages = [];
        if (p.thumbnailUrl != null && p.thumbnailUrl!.isNotEmpty) {
          extractedImages.add(p.thumbnailUrl!);
        }
        if (p.additionalImages != null) {
          extractedImages.addAll(p.additionalImages!.map((i) => i.image).whereType<String>());
        }

        matchedList.add({
          'id': p.id ?? '',
          'name': p.name ?? 'Organic Product',
          'origin': p.origin ?? 'Local Farm',
          'price': finalPrice,
          'originalPrice': originalPrice,
          'onSale': onSale,
          'promo': p.badge != null && p.badge!.isNotEmpty,
          'imageUrl': p.thumbnailUrl ?? 'https://images.unsplash.com/photo-1592924357228-91a4daadcfea?w=500&auto=format&fit=crop',
          'images': extractedImages,
          'description': p.description ?? '',
          'category': p.category?.name ?? 'Fresh Produce',
          'stock': stock,
        });
      }
    }

    // Fallback: If no products were tagged with this specific store yet,
    // use passed `widget.store['products']` or display all active products as store inventory
    if (matchedList.isEmpty) {
      if (widget.store['products'] is List && (widget.store['products'] as List).isNotEmpty) {
        for (var raw in (widget.store['products'] as List)) {
          final p = raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{};
          final double priceVal = double.tryParse(p['price']?.toString().replaceAll('€', '').replaceAll('\$', '').trim() ?? '0') ?? 4.50;
          final int stock = (p['stock'] is int) ? p['stock'] : (int.tryParse(p['stock']?.toString() ?? '10') ?? 10);
          matchedList.add({
            'id': p['id']?.toString() ?? '',
            'name': p['name'] ?? 'Organic Product',
            'origin': p['origin'] ?? 'Spain',
            'price': priceVal,
            'originalPrice': priceVal,
            'onSale': false,
            'promo': false,
            'imageUrl': p['imageUrl'] ?? p['image'] ?? 'https://images.unsplash.com/photo-1592924357228-91a4daadcfea?w=500&auto=format&fit=crop',
            'images': <String>[],
            'description': p['description'] ?? '',
            'category': p['category'] ?? 'Fresh Produce',
            'stock': stock,
          });
        }
      } else if (_apiProducts.isNotEmpty) {
        // Show general catalog if store has no explicit tags
        for (var p in _apiProducts) {
          final double originalPrice = double.tryParse(p.price ?? '') ?? 0.0;
          final double discountPrice = double.tryParse(p.discountPrice ?? '') ?? 0.0;
          final double finalPrice = (discountPrice > 0) ? discountPrice : originalPrice;
          final bool onSale = discountPrice > 0;
          final int stock = p.stock ?? 10;

          final List<String> extractedImages = [];
          if (p.thumbnailUrl != null) extractedImages.add(p.thumbnailUrl!);
          if (p.additionalImages != null) {
            extractedImages.addAll(p.additionalImages!.map((i) => i.image).whereType<String>());
          }

          matchedList.add({
            'id': p.id ?? '',
            'name': p.name ?? 'Organic Product',
            'origin': p.origin ?? 'Local Farm',
            'price': finalPrice,
            'originalPrice': originalPrice,
            'onSale': onSale,
            'promo': p.badge != null && p.badge!.isNotEmpty,
            'imageUrl': p.thumbnailUrl ?? 'https://images.unsplash.com/photo-1592924357228-91a4daadcfea?w=500&auto=format&fit=crop',
            'images': extractedImages,
            'description': p.description ?? '',
            'category': p.category?.name ?? 'Fresh Produce',
            'stock': stock,
          });
        }
      }
    }

    return matchedList;
  }

  List<String> get _categories {
    final prods = _storeProducts;
    final Set<String> set = {'All'};
    for (var p in prods) {
      final cat = p['category']?.toString();
      if (cat != null && cat.isNotEmpty) {
        set.add(cat);
      }
    }
    return set.toList();
  }

  List<Map<String, dynamic>> get _filteredProducts {
    var list = _storeProducts;

    if (_selectedCategory != 'All') {
      list = list.where((p) => p['category'] == _selectedCategory).toList();
    }

    if (_searchQuery.isNotEmpty) {
      final q = _searchQuery.toLowerCase();
      list = list.where((p) {
        final name = (p['name'] ?? '').toString().toLowerCase();
        final cat = (p['category'] ?? '').toString().toLowerCase();
        final origin = (p['origin'] ?? '').toString().toLowerCase();
        return name.contains(q) || cat.contains(q) || origin.contains(q);
      }).toList();
    }

    return list;
  }

  void _addToCart(Map<String, dynamic> product) async {
    final int stock = (product['stock'] is int) ? product['stock'] : 10;
    if (stock <= 0) {
      Fluttertoast.showToast(
        msg: "Sorry, '${product['name']}' is currently out of stock in this store.",
        backgroundColor: Colors.red,
        textColor: Colors.white,
      );
      return;
    }

    final productId = product['id']?.toString();
    if (productId != null && productId.isNotEmpty) {
      await CustomerCartRx.instance.addToBasket(productId, 1);
    }
  }

  @override
  Widget build(BuildContext context) {
    const Color primaryColor = Color(0xFF00694C);
    final String storeName = widget.store['name'] ?? 'Store Details';
    final String address = widget.store['address'] ?? widget.store['street'] ?? 'Store Location';
    final dynamic distance = widget.store['distance'];
    final statusInfo = StoreRealtimeStatus.calculate(widget.store);
    final String? storeImage = widget.store['image'] ?? widget.store['imageUrl'] ?? widget.store['photo'];

    final products = _filteredProducts;
    final categories = _categories;

    return Scaffold(
      backgroundColor: const Color(0xFFFAFAF8),
      appBar: AppBar(
        title: Text(
          storeName,
          style: const TextStyle(
            fontFamily: 'Poppins',
            fontWeight: FontWeight.bold,
            fontSize: 16,
            color: Colors.white,
          ),
        ),
        backgroundColor: primaryColor,
        iconTheme: const IconThemeData(color: Colors.white),
        elevation: 0,
        actions: [
          // Cart action button
          StreamBuilder(
            stream: CustomerCartRx.instance.valueStreamData,
            builder: (context, snapshot) {
              final count = CustomerCartRx.instance.itemCount;
              return Padding(
                padding: EdgeInsets.only(right: 8.w),
                child: IconButton(
                  icon: Badge(
                    label: Text('$count'),
                    isLabelVisible: count > 0,
                    backgroundColor: Colors.amber.shade700,
                    child: const Icon(Icons.shopping_bag_outlined, color: Colors.white),
                  ),
                  onPressed: () {
                    Get.to(() => const CustomerCartScreen());
                  },
                ),
              );
            },
          ),
        ],
      ),
      body: _isLoading
          ? const CustomAppLoading()
          : SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Store Hero Card / Banner
                  Stack(
                    children: [
                      storeImage != null && storeImage.isNotEmpty
                          ? CachedNetworkImage(
                              imageUrl: storeImage,
                              height: 180.h,
                              width: double.infinity,
                              fit: BoxFit.cover,
                              errorWidget: (context, url, error) => _buildPlaceholderHeader(primaryColor),
                            )
                          : _buildPlaceholderHeader(primaryColor),
                      Positioned.fill(
                        child: Container(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                Colors.black.withValues(alpha: 0.7),
                                Colors.transparent,
                                Colors.black.withValues(alpha: 0.6),
                              ],
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        left: 16.w,
                        right: 16.w,
                        bottom: 16.h,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 8.w,
                              runSpacing: 6.h,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Container(
                                  padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 4.h),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF00694C),
                                    borderRadius: BorderRadius.circular(8.r),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(Icons.storefront_rounded, color: Colors.white, size: 14),
                                      SizedBox(width: 4.w),
                                      Text(
                                        'El Árbol Store',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 11.sp,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Container(
                                  padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 4.h),
                                  decoration: BoxDecoration(
                                    color: statusInfo.badgeColor.withValues(alpha: 0.9),
                                    borderRadius: BorderRadius.circular(8.r),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(statusInfo.icon, size: 12.sp, color: Colors.white),
                                      SizedBox(width: 4.w),
                                      Text(
                                        statusInfo.isOpen ? 'Open Now' : 'Closed',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 11.sp,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (distance != null)
                                  Container(
                                    padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 4.h),
                                    decoration: BoxDecoration(
                                      color: Colors.black.withValues(alpha: 0.5),
                                      borderRadius: BorderRadius.circular(8.r),
                                    ),
                                    child: Text(
                                      '$distance km away',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 11.sp,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            SizedBox(height: 6.h),
                            Text(
                              storeName,
                              style: TextStyle(
                                color: Colors.white,
                                fontFamily: 'Poppins',
                                fontWeight: FontWeight.bold,
                                fontSize: 20.sp,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),

                  // Store Info Card
                  Container(
                    margin: EdgeInsets.all(16.r),
                    padding: EdgeInsets.all(16.r),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16.r),
                      border: Border.all(color: Colors.grey.shade200),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.03),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              padding: EdgeInsets.all(8.r),
                              decoration: BoxDecoration(
                                color: primaryColor.withValues(alpha: 0.08),
                                borderRadius: BorderRadius.circular(10.r),
                              ),
                              child: const Icon(Icons.location_on_outlined, color: primaryColor, size: 20),
                            ),
                            SizedBox(width: 12.w),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Address',
                                    style: TextStyle(fontSize: 11.sp, color: Colors.grey.shade600, fontWeight: FontWeight.w500),
                                  ),
                                  SizedBox(height: 2.h),
                                  Text(
                                    address,
                                    style: TextStyle(
                                      fontSize: 13.sp,
                                      fontWeight: FontWeight.w600,
                                      color: const Color(0xFF151E13),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        SizedBox(height: 12.h),
                        Divider(height: 1, color: Colors.grey.shade100),
                        SizedBox(height: 12.h),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              padding: EdgeInsets.all(8.r),
                              decoration: BoxDecoration(
                                color: statusInfo.backgroundColor,
                                borderRadius: BorderRadius.circular(10.r),
                              ),
                              child: Icon(statusInfo.icon, color: statusInfo.textColor, size: 20),
                            ),
                            SizedBox(width: 12.w),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Text(
                                        'Operating Hours',
                                        style: TextStyle(fontSize: 11.sp, color: Colors.grey.shade600, fontWeight: FontWeight.w500),
                                      ),
                                      SizedBox(width: 8.w),
                                      Container(
                                        padding: EdgeInsets.symmetric(horizontal: 6.w, vertical: 2.h),
                                        decoration: BoxDecoration(
                                          color: statusInfo.backgroundColor,
                                          borderRadius: BorderRadius.circular(4.r),
                                        ),
                                        child: Text(
                                          statusInfo.isOpen
                                              ? (statusInfo.isClosingSoon ? 'Closing Soon' : 'Open')
                                              : (statusInfo.isOpeningSoon ? 'Opening Soon' : 'Closed'),
                                          style: TextStyle(
                                            fontSize: 10.sp,
                                            fontWeight: FontWeight.bold,
                                            color: statusInfo.textColor,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  SizedBox(height: 3.h),
                                  Text(
                                    statusInfo.statusText,
                                    style: TextStyle(
                                      fontSize: 13.sp,
                                      fontWeight: FontWeight.bold,
                                      color: statusInfo.textColor,
                                    ),
                                  ),
                                  SizedBox(height: 2.h),
                                  Text(
                                    'Daily Schedule: ${statusInfo.hoursSummary}',
                                    style: TextStyle(
                                      fontSize: 11.sp,
                                      color: Colors.grey.shade600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        SizedBox(height: 16.h),
                        SizedBox(
                          width: double.infinity,
                          height: 44.h,
                          child: ElevatedButton.icon(
                            onPressed: _launchDirections,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: primaryColor,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10.r)),
                              elevation: 0,
                            ),
                            icon: const Icon(Icons.directions, size: 18),
                            label: const Text(
                              'Get Directions on Map',
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

            // Search Bar for Store Products
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 16.w),
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12.r),
                  border: Border.all(color: Colors.grey.shade200),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.02),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: TextField(
                  controller: _searchController,
                  onChanged: (val) {
                    setState(() {
                      _searchQuery = val.trim();
                    });
                  },
                  decoration: InputDecoration(
                    hintText: 'Search products in $storeName...',
                    hintStyle: TextStyle(fontSize: 13.sp, color: Colors.grey.shade500),
                    prefixIcon: Icon(Icons.search, color: primaryColor, size: 20.r),
                    suffixIcon: _searchQuery.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear, size: 18),
                            onPressed: () {
                              _searchController.clear();
                              setState(() {
                                _searchQuery = '';
                              });
                            },
                          )
                        : null,
                    border: InputBorder.none,
                    contentPadding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 12.h),
                  ),
                ),
              ),
            ),
            SizedBox(height: 12.h),

            // Category Chips for Store Products
            if (categories.length > 1)
              SizedBox(
                height: 38.h,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: EdgeInsets.symmetric(horizontal: 16.w),
                  itemCount: categories.length,
                  separatorBuilder: (_, __) => SizedBox(width: 8.w),
                  itemBuilder: (context, index) {
                    final cat = categories[index];
                    final isSelected = _selectedCategory == cat;
                    return GestureDetector(
                      onTap: () {
                        setState(() {
                          _selectedCategory = cat;
                        });
                      },
                      child: Container(
                        padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 8.h),
                        decoration: BoxDecoration(
                          color: isSelected ? primaryColor : Colors.white,
                          borderRadius: BorderRadius.circular(20.r),
                          border: Border.all(
                            color: isSelected ? primaryColor : Colors.grey.shade300,
                          ),
                        ),
                        child: Center(
                          child: Text(
                            cat,
                            style: TextStyle(
                              color: isSelected ? Colors.white : Colors.grey.shade700,
                              fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                              fontSize: 12.sp,
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            SizedBox(height: 12.h),

            // Available Products Header
            Padding(
              padding: EdgeInsets.fromLTRB(16.w, 4.h, 16.w, 12.h),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.eco_outlined, color: primaryColor, size: 20),
                      SizedBox(width: 6.w),
                      Text(
                        'Store Products (${products.length})',
                        style: TextStyle(
                          fontFamily: 'Poppins',
                          fontWeight: FontWeight.bold,
                          fontSize: 16.sp,
                          color: const Color(0xFF151E13),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // Products Grid
            if (_isLoading)
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 16.w),
                child: GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    childAspectRatio: 0.72,
                    crossAxisSpacing: 12.w,
                    mainAxisSpacing: 12.h,
                  ),
                  itemCount: 4,
                  itemBuilder: (_, __) => AppShimmer.box(width: double.infinity, height: 200.h),
                ),
              )
            else if (products.isEmpty)
              Padding(
                padding: EdgeInsets.all(32.r),
                child: Center(
                  child: Column(
                    children: [
                      Icon(Icons.inventory_2_outlined, size: 48.r, color: Colors.grey.shade400),
                      SizedBox(height: 8.h),
                      Text(
                        'No products found matching your search in this store.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.grey.shade600, fontSize: 13.sp),
                      ),
                    ],
                  ),
                ),
              )
            else
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 16.w),
                child: GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    childAspectRatio: 0.72,
                    crossAxisSpacing: 12.w,
                    mainAxisSpacing: 12.h,
                  ),
                  itemCount: products.length,
                  itemBuilder: (context, index) {
                    final p = products[index];
                    final name = p['name'] ?? 'Organic Product';
                    final double priceNum = (p['price'] is double) ? p['price'] : (double.tryParse(p['price']?.toString() ?? '0') ?? 0.0);
                    final String price = '€${priceNum.toStringAsFixed(2)}';
                    final origin = p['origin'] ?? 'Spain';
                    final category = p['category'] ?? 'Fresh Produce';
                    final imageUrl = p['imageUrl'] ?? '';
                    final description = p['description'] ?? '';
                    final bool onSale = p['onSale'] == true;
                    final double? originalPrice = (onSale && p['originalPrice'] != null) ? p['originalPrice'] as double : null;

                    final int stock = (p['stock'] is int) ? p['stock'] : (int.tryParse(p['stock']?.toString() ?? '10') ?? 10);
                    final bool isOutOfStock = stock <= 0;
                    final bool isLowStock = stock > 0 && stock <= 5;

                    return GestureDetector(
                      onTap: () {
                        Get.to(() => ProductDetailsScreen(
                              id: p['id']?.toString(),
                              name: name,
                              origin: origin,
                              price: price,
                              originalPrice: (onSale && originalPrice != null) ? '€${originalPrice.toStringAsFixed(2)}' : null,
                              imageUrl: imageUrl,
                              images: p['images'] as List<String>?,
                              description: description,
                              category: category,
                              stock: stock,
                            ));
                      },
                      child: Container(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(14.r),
                          border: Border.all(color: isOutOfStock ? Colors.red.shade100 : Colors.grey.shade200),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.02),
                              blurRadius: 6,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Product Image
                            Expanded(
                              child: Container(
                                decoration: BoxDecoration(
                                  color: Colors.grey.shade100,
                                  borderRadius: BorderRadius.vertical(top: Radius.circular(14.r)),
                                ),
                                child: Stack(
                                  children: [
                                    ClipRRect(
                                      borderRadius: BorderRadius.vertical(top: Radius.circular(14.r)),
                                      child: imageUrl.isNotEmpty
                                          ? CachedNetworkImage(
                                              imageUrl: imageUrl,
                                              fit: BoxFit.cover,
                                              width: double.infinity,
                                              height: double.infinity,
                                              placeholder: (_, __) => AppShimmer.box(width: double.infinity, height: double.infinity),
                                              errorWidget: (_, __, ___) => const Center(
                                                child: Icon(Icons.grass, color: primaryColor, size: 36),
                                              ),
                                            )
                                          : const Center(
                                              child: Icon(Icons.grass, color: primaryColor, size: 36),
                                            ),
                                    ),
                                    if (isOutOfStock)
                                      Positioned.fill(
                                        child: Container(
                                          decoration: BoxDecoration(
                                            color: Colors.black.withValues(alpha: 0.35),
                                            borderRadius: BorderRadius.vertical(top: Radius.circular(14.r)),
                                          ),
                                        ),
                                      ),
                                    Positioned(
                                      top: 6.h,
                                      left: 6.w,
                                      child: Container(
                                        padding: EdgeInsets.symmetric(horizontal: 6.w, vertical: 2.h),
                                        decoration: BoxDecoration(
                                          color: isOutOfStock
                                              ? Colors.red.shade700
                                              : (isLowStock ? Colors.orange.shade800 : primaryColor),
                                          borderRadius: BorderRadius.circular(6.r),
                                        ),
                                        child: Text(
                                          isOutOfStock
                                              ? 'OUT OF STOCK'
                                              : (isLowStock ? 'Only $stock left' : 'In Stock'),
                                          style: TextStyle(
                                            color: Colors.white,
                                            fontSize: 9.sp,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),

                            // Details
                            Padding(
                              padding: EdgeInsets.all(10.r),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    name,
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 12.5.sp,
                                      color: isOutOfStock ? Colors.grey.shade600 : const Color(0xFF151E13),
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  SizedBox(height: 2.h),
                                  Text(
                                    origin,
                                    style: TextStyle(fontSize: 10.5.sp, color: Colors.grey.shade500),
                                  ),
                                  SizedBox(height: 6.h),
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          if (onSale && originalPrice != null)
                                            Text(
                                              '€${originalPrice.toStringAsFixed(2)}',
                                              style: TextStyle(
                                                fontSize: 9.5.sp,
                                                color: Colors.grey,
                                                decoration: TextDecoration.lineThrough,
                                              ),
                                            ),
                                          Text(
                                            price,
                                            style: TextStyle(
                                              fontFamily: 'Poppins',
                                              fontWeight: FontWeight.bold,
                                              fontSize: 13.5.sp,
                                              color: isOutOfStock ? Colors.grey : primaryColor,
                                            ),
                                          ),
                                        ],
                                      ),
                                      GestureDetector(
                                        onTap: () => _addToCart(p),
                                        child: CircleAvatar(
                                          radius: 12.r,
                                          backgroundColor: isOutOfStock
                                              ? Colors.grey.shade300
                                              : primaryColor.withValues(alpha: 0.1),
                                          child: Icon(
                                            Icons.add,
                                            color: isOutOfStock ? Colors.grey.shade600 : primaryColor,
                                            size: 14,
                                          ),
                                        ),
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
                  },
                ),
              ),
            SizedBox(height: 32.h),
          ],
        ),
      ),
    );
  }

  Widget _buildPlaceholderHeader(Color primaryColor) {
    return Container(
      color: primaryColor.withValues(alpha: 0.15),
      child: Center(
        child: Icon(Icons.store_mall_directory_rounded, color: primaryColor, size: 64.r),
      ),
    );
  }
}
