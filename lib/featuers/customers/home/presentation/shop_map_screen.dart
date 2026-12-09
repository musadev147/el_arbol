import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:rxdart/rxdart.dart';
import '../../orders/data/customer_orders_rx.dart';
import '../../../../common_wigdets/custom_app_loading.dart';
import 'data/rx.dart';
import 'model/get_product_model.dart';
import 'product_details_screen.dart';
import 'store_details_screen.dart';
import 'utils/store_schedule_helper.dart';

class ShopMapScreen extends StatefulWidget {
  const ShopMapScreen({super.key});

  @override
  State<ShopMapScreen> createState() => _ShopMapScreenState();
}

class _ShopMapScreenState extends State<ShopMapScreen> {
  final TextEditingController _searchController = TextEditingController();
  final MapController _mapController = MapController();
  String _searchQuery = '';
  String _selectedDistance = 'All';
  String _viewMode = 'map'; // 'map' or 'list'
  Map<String, dynamic>? _selectedShop;

  List<Map<String, dynamic>> _allShops = [];
  List<Results> _apiProducts = [];
  bool _isLoading = true;
  late final CustomerStoresRx _storesRx;
  StreamSubscription? _productSubscription;
  Timer? _clockTimer;

  /// Helper to get real GPS LatLng from store data
  LatLng _getStoreLatLng(Map<String, dynamic> shop) {
    final rawLat = shop['lat'];
    final rawLng = shop['lng'];

    final double? lat = double.tryParse(rawLat?.toString() ?? '');
    final double? lng = double.tryParse(rawLng?.toString() ?? '');

    // If valid real-world coordinates (> 1.0)
    if (lat != null && lng != null && (lat.abs() > 1.0 || lng.abs() > 1.0)) {
      return LatLng(lat, lng);
    }

    // If coordinates are dummy floats (0.0 - 1.0), place them around city center
    final addr = (shop['address'] ?? '').toString().toLowerCase();
    final name = (shop['name'] ?? '').toString().toLowerCase();

    if (addr.contains('dhaka') ||
        addr.contains('green road') ||
        addr.contains('bangladesh') ||
        name.contains('shopno') ||
        name.contains('united')) {
      // Dhaka base center: 23.7465, 90.3854
      final offsetLat = ((lat ?? 0.3) % 1.0) * 0.025 - 0.012;
      final offsetLng = ((lng ?? 0.4) % 1.0) * 0.025 - 0.012;
      return LatLng(23.7465 + offsetLat, 90.3854 + offsetLng);
    } else {
      // Sevilla base center: 37.3891, -5.9845
      final offsetLat = ((lat ?? 0.3) % 1.0) * 0.035 - 0.017;
      final offsetLng = ((lng ?? 0.4) % 1.0) * 0.035 - 0.017;
      return LatLng(37.3891 + offsetLat, -5.9845 + offsetLng);
    }
  }

  List<Map<String, dynamic>> get _filteredShops {
    var list = _allShops;
    if (_searchQuery.isNotEmpty) {
      final q = _searchQuery.toLowerCase();
      list = list.where((shop) {
        final name = (shop['name'] ?? '').toString().toLowerCase();
        final addr = (shop['address'] ?? '').toString().toLowerCase();
        return name.contains(q) || addr.contains(q);
      }).toList();
    }
    if (_selectedDistance == '5 km') {
      return list.where((shop) => ((shop['distance'] as num?)?.toDouble() ?? 0.0) <= 5.0).toList();
    } else if (_selectedDistance == '10 km') {
      return list.where((shop) => ((shop['distance'] as num?)?.toDouble() ?? 0.0) <= 10.0).toList();
    }
    return list;
  }

  @override
  void initState() {
    super.initState();
    _storesRx = CustomerStoresRx(empty: [], dataFetcher: BehaviorSubject<dynamic>());
    _storesRx.fetchStores();

    final productRx = GetProductRx.instance;
    final cached = productRx.valueStreamData.valueOrNull;
    if (cached != null && cached.results != null && cached.results!.isNotEmpty) {
      _apiProducts = cached.results!;
    } else {
      productRx.fetchProducts();
    }

    _productSubscription = productRx.valueStreamData.listen((data) {
      if (data.results != null && mounted) {
        setState(() {
          _apiProducts = data.results!;
          for (var shop in _allShops) {
            shop['products'] = _getProductsForStore(shop['id'], shop['name']);
          }
          if (_selectedShop != null) {
            _selectedShop!['products'] =
                _getProductsForStore(_selectedShop!['id'], _selectedShop!['name']);
          }
        });
      }
    });

    _storesRx.valueStreamData.listen((data) {
      if (data != null) {
        List<dynamic> results = [];
        if (data is List) {
          results = data;
        } else if (data is Map) {
          if (data.containsKey('data') && data['data'] is List) {
            results = data['data'];
          } else if (data.containsKey('results') && data['results'] is List) {
            results = data['results'];
          } else if (data.containsKey('stores') && data['stores'] is List) {
            results = data['stores'];
          } else {
            for (var val in data.values) {
              if (val is List) {
                results = val;
                break;
              }
            }
          }
        }

        final List<Map<String, dynamic>> loaded = [];
        if (results.isEmpty) {
          // Fallback to default stores with real coordinates
          loaded.addAll([
            {
              'id': 'fallback-centro',
              'name': 'El Árbol Centro',
              'address': 'Calle Sierpes 14, Sevilla',
              'distance': 1.2,
              'phone': '+34 954 123 456',
              'status': 'Open • Closes 21:00',
              'opening_time': '08:00',
              'closing_time': '21:00',
              'is_active': true,
              'lat': 37.3905,
              'lng': -5.9942,
              'mapLink': 'https://maps.google.com/?q=Calle+Sierpes+14,+Sevilla',
              'products': _getProductsForStore('fallback-centro', 'El Árbol Centro'),
            },
            {
              'id': 'fallback-nervion',
              'name': 'El Árbol Nervión',
              'address': 'Avenida de la Buhaira 27, Sevilla',
              'distance': 4.5,
              'phone': '+34 954 987 654',
              'status': 'Open • Closes 21:30',
              'opening_time': '08:30',
              'closing_time': '21:30',
              'is_active': true,
              'lat': 37.3820,
              'lng': -5.9760,
              'mapLink': 'https://maps.google.com/?q=Avenida+de+la+Buhaira+27,+Sevilla',
              'products': _getProductsForStore('fallback-nervion', 'El Árbol Nervión'),
            },
            {
              'id': 'fallback-triana',
              'name': 'El Árbol Triana',
              'address': 'Calle San Jacinto 82, Sevilla',
              'distance': 8.7,
              'phone': '+34 954 555 111',
              'status': 'Open • Closes 21:00',
              'opening_time': '08:00',
              'closing_time': '21:00',
              'is_active': true,
              'lat': 37.3845,
              'lng': -6.0070,
              'mapLink': 'https://maps.google.com/?q=Calle+San+Jacinto+82,+Sevilla',
              'products': _getProductsForStore('fallback-triana', 'El Árbol Triana'),
            },
          ]);
        } else {
          for (var i = 0; i < results.length; i++) {
            final item = results[i];
            final storeId = item['id'];
            final storeName = item['name'] ?? 'Store ${i + 1}';
            final matchedProds = _getProductsForStore(storeId, storeName);

            loaded.add({
              'id': storeId,
              'name': storeName,
              'image': item['image'] ?? item['banner'] ?? item['store_image'] ?? item['photo'] ?? '',
              'address': item['address'] ?? item['street'] ?? 'Calle Sierpes 14, Sevilla',
              'distance': double.tryParse(item['distance']?.toString() ?? '') ?? (1.2 * (i + 1)),
              'phone': item['phone'] ?? '+34 954 123 456',
              'status': item['status'] ?? 'Open • Closes 21:00',
              'opening_time': item['opening_time'] ?? item['open_time'] ?? item['opens_at'],
              'closing_time': item['closing_time'] ?? item['close_time'] ?? item['closes_at'],
              'is_active': item['is_active'],
              'is_open': item['is_open'],
              'lat': item['lat'],
              'lng': item['lng'],
              'mapLink': item['mapLink'] ?? item['map_url'] ?? '',
              'products': matchedProds,
            });
          }
        }

        if (mounted) {
          setState(() {
            _allShops = loaded;
            _isLoading = false;
            if (_allShops.isNotEmpty) {
              _selectedShop = _allShops.first;
            }
          });
        }
      }
    });

    _clockTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  List<Map<String, dynamic>> _getProductsForStore(dynamic storeId, String? storeName) {
    final sId = storeId?.toString().toLowerCase().trim() ?? '';
    final sName = (storeName ?? '').toLowerCase().trim();
    final allProds = _apiProducts.isNotEmpty
        ? _apiProducts
        : (GetProductRx.instance.valueStreamData.valueOrNull?.results ?? []);

    final List<Map<String, dynamic>> matched = [];

    for (var p in allProds) {
      bool isMatch = false;
      int? specificStock;

      // 1. Check stores
      if (p.stores != null && p.stores!.isNotEmpty) {
        for (var s in p.stores!) {
          final sid = s.id?.toString().toLowerCase().trim() ?? '';
          final sname = (s.name ?? '').toLowerCase().trim();
          if ((sid.isNotEmpty && sid == sId) ||
              (sname.isNotEmpty && (sname == sName || sname.contains(sName) || sName.contains(sname)))) {
            isMatch = true;
            break;
          }
        }
      }

      // 2. Check storeStocks
      if (!isMatch && p.storeStocks != null && p.storeStocks!.isNotEmpty) {
        for (var ss in p.storeStocks!) {
          final ssid = ss.store?.toString().toLowerCase().trim() ?? '';
          final ssname = (ss.storeName ?? '').toLowerCase().trim();
          if ((ssid.isNotEmpty && ssid == sId) ||
              (ssname.isNotEmpty && (ssname == sName || ssname.contains(sName) || sName.contains(ssname)))) {
            isMatch = true;
            specificStock = ss.stock;
            break;
          }
        }
      }

      // 3. Check shop
      if (!isMatch) {
        final pShopId = p.shop?.id?.toString().toLowerCase().trim() ?? '';
        final pShopName = (p.shop?.name ?? p.shopName ?? '').toLowerCase().trim();
        if ((pShopId.isNotEmpty && pShopId == sId) ||
            (pShopName.isNotEmpty && (pShopName == sName || pShopName.contains(sName) || sName.contains(pShopName)))) {
          isMatch = true;
        }
      }

      if (isMatch) {
        final double originalPrice = double.tryParse(p.price ?? '') ?? 0.0;
        final double discountPrice = double.tryParse(p.discountPrice ?? '') ?? 0.0;
        final double finalPrice = (discountPrice > 0) ? discountPrice : originalPrice;
        final String img = (p.thumbnailUrl != null && p.thumbnailUrl!.isNotEmpty)
            ? p.thumbnailUrl!
            : (p.additionalImages != null && p.additionalImages!.isNotEmpty
                ? p.additionalImages!.first.image ?? ''
                : '');
        matched.add({
          'id': p.id?.toString() ?? '',
          'name': p.name ?? 'Organic Product',
          'origin': p.origin ?? p.shop?.name ?? p.shopName ?? (storeName ?? 'Local Store'),
          'price': '€${finalPrice.toStringAsFixed(2)}',
          'imageUrl': img.isNotEmpty
              ? img
              : 'https://images.unsplash.com/photo-1592924357228-91a4daadcfea?w=500&auto=format&fit=crop',
          'category': p.category?.name ?? 'Fresh Produce',
          'description': p.description ?? '',
          'stock': specificStock ?? p.stock ?? 10,
        });
      }
    }

    // 4. Fallback: If no products were explicitly mapped to this store, populate from active API products
    if (matched.isEmpty && allProds.isNotEmpty) {
      for (var p in allProds) {
        final double originalPrice = double.tryParse(p.price ?? '') ?? 0.0;
        final double discountPrice = double.tryParse(p.discountPrice ?? '') ?? 0.0;
        final double finalPrice = (discountPrice > 0) ? discountPrice : originalPrice;
        final String img = (p.thumbnailUrl != null && p.thumbnailUrl!.isNotEmpty)
            ? p.thumbnailUrl!
            : (p.additionalImages != null && p.additionalImages!.isNotEmpty
                ? p.additionalImages!.first.image ?? ''
                : '');
        matched.add({
          'id': p.id?.toString() ?? '',
          'name': p.name ?? 'Organic Product',
          'origin': p.origin ?? p.shop?.name ?? p.shopName ?? (storeName ?? 'Local Store'),
          'price': '€${finalPrice.toStringAsFixed(2)}',
          'imageUrl': img.isNotEmpty
              ? img
              : 'https://images.unsplash.com/photo-1592924357228-91a4daadcfea?w=500&auto=format&fit=crop',
          'category': p.category?.name ?? 'Fresh Produce',
          'description': p.description ?? '',
          'stock': p.stock ?? 10,
        });
      }
    }

    return matched;
  }

  @override
  void dispose() {
    _searchController.dispose();
    _storesRx.dispose();
    _productSubscription?.cancel();
    _clockTimer?.cancel();
    super.dispose();
  }

  void _centerOnShop(Map<String, dynamic> shop) {
    final pos = _getStoreLatLng(shop);
    _mapController.move(pos, 15.2);
  }

  void _selectAndShowOnMap(Map<String, dynamic> shop) {
    setState(() {
      _selectedShop = shop;
      _viewMode = 'map';
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _centerOnShop(shop);
    });
  }

  Widget _buildStoreThumbnail(String? url, {double size = 44}) {
    String cleanUrl = url?.trim() ?? '';
    if (cleanUrl.startsWith('http://')) {
      cleanUrl = cleanUrl.replaceFirst('http://', 'https://');
    } else if (cleanUrl.startsWith('/')) {
      cleanUrl = 'https://apielarbol.icommerce.com.bd$cleanUrl';
    }

    if (cleanUrl.isEmpty) {
      return Container(
        width: size.w,
        height: size.w,
        padding: EdgeInsets.all(8.r),
        decoration: BoxDecoration(
          color: const Color(0xFF00694C).withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(12.r),
        ),
        child: Icon(Icons.storefront_rounded, color: const Color(0xFF00694C), size: (size * 0.55).sp),
      );
    }

    return Container(
      width: size.w,
      height: size.w,
      decoration: BoxDecoration(
        color: Colors.grey.shade100,
        borderRadius: BorderRadius.circular(12.r),
        border: Border.all(color: Colors.grey.shade200, width: 1.w),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(11.r),
        child: CachedNetworkImage(
          imageUrl: cleanUrl,
          width: size.w,
          height: size.w,
          fit: BoxFit.cover,
          placeholder: (context, url) => Container(
            color: Colors.grey.shade100,
            child: const Center(
              child: SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF00694C)),
              ),
            ),
          ),
          errorWidget: (context, url, error) => Container(
            color: const Color(0xFF00694C).withValues(alpha: 0.1),
            child: Icon(Icons.storefront_rounded, color: const Color(0xFF00694C), size: (size * 0.55).sp),
          ),
        ),
      ),
    );
  }

  Future<void> _launchDirections(Map<String, dynamic> shop) async {
    final mapLink = shop['mapLink'] ?? '';
    final lat = shop['lat'];
    final lng = shop['lng'];
    String url = '';
    if (lat != null && lng != null) {
      url = 'https://www.google.com/maps/search/?api=1&query=$lat,$lng';
    } else if (mapLink.toString().isNotEmpty) {
      url = mapLink.toString();
    } else {
      url = 'https://maps.google.com/?q=${Uri.encodeComponent(shop['address'] ?? shop['name'])}';
    }
    if (url.isNotEmpty) {
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    const Color primaryColor = Color(0xFF00694C);
    final shops = _filteredShops;

    return Scaffold(
      backgroundColor: const Color(0xFFFAFAF8),
      appBar: AppBar(
        title: const Text(
          'Our Stores',
          style: TextStyle(
            color: Color(0xFF151E13),
            fontFamily: 'Poppins',
            fontWeight: FontWeight.bold,
          ),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, color: Color(0xFF151E13)),
            onPressed: () {
              setState(() => _isLoading = true);
              _storesRx.fetchStores();
            },
            tooltip: 'Refresh',
          ),
        ],
      ),
      body: Column(
        children: [
          // Store Search Bar
          Padding(
            padding: EdgeInsets.fromLTRB(16.w, 4.h, 16.w, 8.h),
            child: TextField(
              controller: _searchController,
              onChanged: (val) {
                setState(() {
                  _searchQuery = val.trim();
                });
              },
              decoration: InputDecoration(
                hintText: 'Search stores by name or location...',
                hintStyle: TextStyle(fontSize: 13.sp, color: Colors.grey.shade400),
                prefixIcon: const Icon(Icons.search, color: primaryColor, size: 20),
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
                filled: true,
                fillColor: Colors.white,
                contentPadding: EdgeInsets.symmetric(vertical: 0, horizontal: 16.w),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12.r),
                  borderSide: BorderSide(color: Colors.grey.shade200),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12.r),
                  borderSide: BorderSide(color: Colors.grey.shade200),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12.r),
                  borderSide: const BorderSide(color: primaryColor, width: 1.5),
                ),
              ),
            ),
          ),

          // View Mode Switcher + Distance Filter
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 6.h),
            child: Row(
              children: [
                // View Mode Toggle
                Container(
                  decoration: BoxDecoration(
                    color: Colors.grey.shade200,
                    borderRadius: BorderRadius.circular(12.r),
                  ),
                  child: Row(
                    children: [
                      GestureDetector(
                        onTap: () => setState(() => _viewMode = 'list'),
                        child: Container(
                          padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 6.h),
                          decoration: BoxDecoration(
                            color: _viewMode == 'list' ? primaryColor : Colors.transparent,
                            borderRadius: BorderRadius.circular(10.r),
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.list, size: 16.sp, color: _viewMode == 'list' ? Colors.white : Colors.black87),
                              SizedBox(width: 4.w),
                              Text(
                                'List (${shops.length})',
                                style: TextStyle(
                                  color: _viewMode == 'list' ? Colors.white : Colors.black87,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12.sp,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      GestureDetector(
                        onTap: () => setState(() => _viewMode = 'map'),
                        child: Container(
                          padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 6.h),
                          decoration: BoxDecoration(
                            color: _viewMode == 'map' ? primaryColor : Colors.transparent,
                            borderRadius: BorderRadius.circular(10.r),
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.map_outlined, size: 16.sp, color: _viewMode == 'map' ? Colors.white : Colors.black87),
                              SizedBox(width: 4.w),
                              Text(
                                'Map',
                                style: TextStyle(
                                  color: _viewMode == 'map' ? Colors.white : Colors.black87,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12.sp,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(width: 8.w),
                // Distance chips
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: ['All', '5 km', '10 km'].map((dist) {
                        final isSelected = _selectedDistance == dist;
                        return Container(
                          margin: EdgeInsets.only(right: 6.w),
                          child: ChoiceChip(
                            label: Text(
                              dist,
                              style: TextStyle(
                                color: isSelected ? Colors.white : primaryColor,
                                fontWeight: FontWeight.bold,
                                fontSize: 11.sp,
                              ),
                            ),
                            selected: isSelected,
                            selectedColor: primaryColor,
                            backgroundColor: Colors.white,
                            padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 2.h),
                            onSelected: (selected) {
                              if (selected) {
                                setState(() {
                                  _selectedDistance = dist;
                                  if (!shops.contains(_selectedShop)) {
                                    _selectedShop = shops.isNotEmpty ? shops.first : null;
                                  }
                                });
                              }
                            },
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Body depending on ViewMode
          Expanded(
            child: _isLoading && _allShops.isEmpty
                ? const CustomAppLoading(message: 'Loading store locations...')
                : _viewMode == 'list'
                    ? _buildStoresListView(shops, primaryColor)
                    : _buildMapView(shops, primaryColor),
          ),
        ],
      ),
    );
  }

  Widget _buildStoresListView(List<Map<String, dynamic>> shops, Color primaryColor) {
    if (shops.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.storefront_outlined, size: 64.r, color: Colors.grey.shade400),
            SizedBox(height: 12.h),
            Text(
              _searchQuery.isNotEmpty ? 'No stores matching "$_searchQuery"' : 'No stores found in this area',
              style: TextStyle(fontSize: 14.sp, color: Colors.grey.shade600),
            ),
            if (_searchQuery.isNotEmpty) ...[
              SizedBox(height: 12.h),
              OutlinedButton(
                onPressed: () {
                  _searchController.clear();
                  setState(() => _searchQuery = '');
                },
                child: Text('Clear Search', style: TextStyle(color: primaryColor)),
              ),
            ],
          ],
        ),
      );
    }

    return ListView.separated(
      padding: EdgeInsets.all(16.r),
      itemCount: shops.length,
      separatorBuilder: (context, index) => SizedBox(height: 16.h),
      itemBuilder: (context, index) {
        final shop = shops[index];
        final products = (shop['products'] as List? ?? []);

        return Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16.r),
            border: Border.all(color: Colors.grey.shade200),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.02),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(16.r),
            child: InkWell(
              borderRadius: BorderRadius.circular(16.r),
              onTap: () {
                Get.to(() => StoreDetailsScreen(store: shop));
              },
              child: Padding(
                padding: EdgeInsets.all(16.r),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildStoreThumbnail(shop['image'], size: 52),
                        SizedBox(width: 12.w),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                shop['name'] ?? 'Store',
                                style: TextStyle(
                                  fontFamily: 'Poppins',
                                  fontWeight: FontWeight.bold,
                                  fontSize: 15.sp,
                                  color: const Color(0xFF151E13),
                                ),
                              ),
                              SizedBox(height: 3.h),
                              Row(
                                children: [
                                  Icon(Icons.location_on_outlined, size: 14.sp, color: Colors.grey.shade600),
                                  SizedBox(width: 3.w),
                                  Expanded(
                                    child: Text(
                                      shop['address'] ?? '',
                                      style: TextStyle(fontSize: 12.sp, color: Colors.grey.shade700),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 4.h),
                          decoration: BoxDecoration(
                            color: primaryColor.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(8.r),
                          ),
                          child: Text(
                            '${shop['distance']} km',
                            style: TextStyle(
                              fontSize: 11.sp,
                              fontWeight: FontWeight.bold,
                              color: primaryColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: 12.h),
                    Row(
                      children: [
                        Expanded(
                          child: Builder(
                            builder: (context) {
                              final statusInfo = StoreRealtimeStatus.calculate(shop);
                              return Align(
                                alignment: Alignment.centerLeft,
                                child: Container(
                                  padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 3.h),
                                  decoration: BoxDecoration(
                                    color: statusInfo.backgroundColor,
                                    borderRadius: BorderRadius.circular(6.r),
                                    border: Border.all(color: statusInfo.textColor.withValues(alpha: 0.2)),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(statusInfo.icon, size: 12.sp, color: statusInfo.textColor),
                                      SizedBox(width: 4.w),
                                      Flexible(
                                        child: Text(
                                          statusInfo.statusText,
                                          style: TextStyle(
                                            fontSize: 11.sp,
                                            color: statusInfo.textColor,
                                            fontWeight: FontWeight.w600,
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                        SizedBox(width: 8.w),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '${products.length} Products',
                              style: TextStyle(fontSize: 11.sp, color: primaryColor, fontWeight: FontWeight.w600),
                            ),
                            SizedBox(width: 4.w),
                            Icon(Icons.arrow_forward_ios_rounded, size: 11, color: primaryColor),
                          ],
                        ),
                      ],
                    ),
                    SizedBox(height: 12.h),
                    // Action Buttons
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: primaryColor,
                              side: BorderSide(color: primaryColor),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8.r)),
                              padding: EdgeInsets.symmetric(vertical: 8.h),
                            ),
                            onPressed: () => _selectAndShowOnMap(shop),
                            icon: const Icon(Icons.map_outlined, size: 16),
                            label: const Text('View on Map', style: TextStyle(fontSize: 12)),
                          ),
                        ),
                        SizedBox(width: 8.w),
                        Expanded(
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: primaryColor,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8.r)),
                              padding: EdgeInsets.symmetric(vertical: 8.h),
                            ),
                            onPressed: () {
                              Get.to(() => StoreDetailsScreen(store: shop));
                            },
                            icon: const Icon(Icons.storefront_rounded, size: 16),
                            label: const Text('Store Details', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildMapView(List<Map<String, dynamic>> shops, Color primaryColor) {
    final LatLng initialCenter = _selectedShop != null
        ? _getStoreLatLng(_selectedShop!)
        : (shops.isNotEmpty ? _getStoreLatLng(shops.first) : const LatLng(23.7465, 90.3854));

    return Container(
      margin: EdgeInsets.symmetric(horizontal: 16.w, vertical: 8.h),
      decoration: BoxDecoration(
        color: const Color(0xFFE8ECE9),
        borderRadius: BorderRadius.circular(20.r),
        border: Border.all(color: Colors.grey.shade300, width: 1.2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 10,
            offset: const Offset(0, 3),
          )
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(19.r),
        child: Stack(
          children: [
            // 1. Real-Time OpenStreetMap (Full-Height Canvas)
            Positioned.fill(
              child: FlutterMap(
                mapController: _mapController,
                options: MapOptions(
                  initialCenter: initialCenter,
                  initialZoom: 14.0,
                  minZoom: 4.0,
                  maxZoom: 18.0,
                ),
                children: [
                  TileLayer(
                    urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                    userAgentPackageName: 'com.elarbol.app',
                    maxZoom: 19,
                  ),
                  MarkerLayer(
                    markers: shops.map((shop) {
                      final isSelected = _selectedShop != null &&
                          (_selectedShop!['id'] == shop['id'] || _selectedShop!['name'] == shop['name']);
                      final pos = _getStoreLatLng(shop);
                      final String storeName = shop['name'] ?? 'Store';

                      final statusInfo = StoreRealtimeStatus.calculate(shop);
                      return Marker(
                        point: pos,
                        width: 110.w,
                        height: 68.h,
                        child: GestureDetector(
                          onTap: () {
                            setState(() {
                              _selectedShop = shop;
                            });
                            _mapController.move(pos, 15.2);
                          },
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                padding: EdgeInsets.symmetric(horizontal: 6.w, vertical: 3.h),
                                decoration: BoxDecoration(
                                  color: isSelected ? primaryColor : Colors.white,
                                  borderRadius: BorderRadius.circular(8.r),
                                  border: Border.all(
                                    color: isSelected ? Colors.white : primaryColor,
                                    width: 1,
                                  ),
                                  boxShadow: const [
                                    BoxShadow(
                                      color: Colors.black26,
                                      blurRadius: 4,
                                      offset: Offset(0, 2),
                                    )
                                  ],
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      width: 6.r,
                                      height: 6.r,
                                      decoration: BoxDecoration(
                                        color: statusInfo.isOpen ? const Color(0xFF00C853) : const Color(0xFFFF5252),
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    SizedBox(width: 4.w),
                                    Flexible(
                                      child: Text(
                                        storeName,
                                        style: TextStyle(
                                          fontSize: 9.sp,
                                          fontWeight: FontWeight.bold,
                                          color: isSelected ? Colors.white : primaryColor,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Icon(
                                Icons.location_on,
                                color: isSelected ? Colors.red.shade600 : primaryColor,
                                size: isSelected ? 34.r : 28.r,
                                shadows: const [
                                  Shadow(
                                    color: Colors.black38,
                                    blurRadius: 4,
                                    offset: Offset(0, 2),
                                  )
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),

            // 2. Floating Map Controls: Store count tag
            Positioned(
              top: 12.h,
              left: 12.w,
              child: Container(
                padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 5.h),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.95),
                  borderRadius: BorderRadius.circular(20.r),
                  boxShadow: const [
                    BoxShadow(color: Colors.black12, blurRadius: 4, offset: Offset(0, 2)),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.storefront_rounded, size: 14.sp, color: primaryColor),
                    SizedBox(width: 4.w),
                    Text(
                      '${shops.length} Active Stores',
                      style: TextStyle(
                        fontSize: 11.sp,
                        fontWeight: FontWeight.bold,
                        color: const Color(0xFF151E13),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // 3. Floating Zoom In / Zoom Out Controls & Re-center
            Positioned(
              top: 12.h,
              right: 12.w,
              child: Column(
                children: [
                  _buildMapCircleBtn(
                    icon: Icons.add,
                    onTap: () {
                      final currentZoom = _mapController.camera.zoom;
                      _mapController.move(_mapController.camera.center, currentZoom + 1);
                    },
                  ),
                  SizedBox(height: 6.h),
                  _buildMapCircleBtn(
                    icon: Icons.remove,
                    onTap: () {
                      final currentZoom = _mapController.camera.zoom;
                      _mapController.move(_mapController.camera.center, currentZoom - 1);
                    },
                  ),
                  SizedBox(height: 6.h),
                  _buildMapCircleBtn(
                    icon: Icons.my_location,
                    onTap: () {
                      if (_selectedShop != null) {
                        _centerOnShop(_selectedShop!);
                      } else if (shops.isNotEmpty) {
                        _centerOnShop(shops.first);
                      }
                    },
                  ),
                ],
              ),
            ),

            // 4. Draggable Bottom Sheet (Pulls Up smoothly to View All Products!)
            if (_selectedShop != null)
              DraggableScrollableSheet(
                initialChildSize: 0.40,
                minChildSize: 0.18,
                maxChildSize: 0.90,
                snap: true,
                snapSizes: const [0.18, 0.40, 0.90],
                builder: (BuildContext context, ScrollController scrollController) {
                  final storeProducts = _getProductsForStore(_selectedShop!['id'], _selectedShop!['name']);
                  final statusInfo = StoreRealtimeStatus.calculate(_selectedShop!);

                  return Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.vertical(top: Radius.circular(24.r)),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.12),
                          blurRadius: 16,
                          offset: const Offset(0, -4),
                        ),
                      ],
                    ),
                    child: CustomScrollView(
                      controller: scrollController,
                      slivers: [
                        // Drag Handle & Store Header Info
                        SliverToBoxAdapter(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Drag Handle Pill Indicator
                              Center(
                                child: Container(
                                  margin: EdgeInsets.only(top: 10.h, bottom: 8.h),
                                  width: 44.w,
                                  height: 4.5.h,
                                  decoration: BoxDecoration(
                                    color: Colors.grey.shade300,
                                    borderRadius: BorderRadius.circular(4.r),
                                  ),
                                ),
                              ),

                              // Store Header Info
                              Padding(
                                padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 4.h),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    _buildStoreThumbnail(_selectedShop!['image'], size: 44),
                                    SizedBox(width: 10.w),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            _selectedShop!['name'],
                                            style: TextStyle(
                                              fontFamily: 'Poppins',
                                              fontSize: 16.sp,
                                              fontWeight: FontWeight.bold,
                                              color: const Color(0xFF151E13),
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          Text(
                                            _selectedShop!['address'],
                                            style: TextStyle(
                                              fontSize: 11.sp,
                                              color: const Color(0xFF6D7A73),
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          SizedBox(height: 4.h),
                                          Container(
                                            padding: EdgeInsets.symmetric(horizontal: 6.w, vertical: 2.h),
                                            decoration: BoxDecoration(
                                              color: statusInfo.backgroundColor,
                                              borderRadius: BorderRadius.circular(4.r),
                                              border: Border.all(color: statusInfo.textColor.withValues(alpha: 0.2)),
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Icon(statusInfo.icon, size: 10.sp, color: statusInfo.textColor),
                                                SizedBox(width: 3.w),
                                                Flexible(
                                                  child: Text(
                                                    statusInfo.statusText,
                                                    style: TextStyle(
                                                      fontSize: 10.sp,
                                                      fontWeight: FontWeight.bold,
                                                      color: statusInfo.textColor,
                                                    ),
                                                    maxLines: 1,
                                                    overflow: TextOverflow.ellipsis,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Container(
                                      padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 4.h),
                                      decoration: BoxDecoration(
                                        color: primaryColor.withValues(alpha: 0.1),
                                        borderRadius: BorderRadius.circular(10.r),
                                      ),
                                      child: Text(
                                        '${_selectedShop!['distance']} km',
                                        style: TextStyle(
                                          fontSize: 12.sp,
                                          fontWeight: FontWeight.bold,
                                          color: primaryColor,
                                        ),
                                      ),
                                    ),
                                    SizedBox(width: 4.w),
                                    IconButton(
                                      onPressed: () => _launchDirections(_selectedShop!),
                                      icon: Icon(Icons.directions, color: primaryColor),
                                      tooltip: 'Open in Google Maps',
                                    ),
                                  ],
                                ),
                              ),

                              const Divider(height: 16),

                              // Section Title & Store Details Button
                              Padding(
                                padding: EdgeInsets.symmetric(horizontal: 16.w),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Row(
                                        children: [
                                          Flexible(
                                            child: Text(
                                              "Available Products & Live Prices",
                                              style: TextStyle(
                                                fontFamily: 'Poppins',
                                                fontSize: 13.sp,
                                                fontWeight: FontWeight.bold,
                                                color: const Color(0xFF151E13),
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                          SizedBox(width: 6.w),
                                          Container(
                                            padding: EdgeInsets.symmetric(horizontal: 6.w, vertical: 2.h),
                                            decoration: BoxDecoration(
                                              color: primaryColor.withValues(alpha: 0.1),
                                              borderRadius: BorderRadius.circular(10.r),
                                            ),
                                            child: Text(
                                              '${storeProducts.length}',
                                              style: TextStyle(
                                                fontSize: 11.sp,
                                                fontWeight: FontWeight.bold,
                                                color: primaryColor,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    SizedBox(width: 8.w),
                                    TextButton(
                                      style: TextButton.styleFrom(
                                        padding: EdgeInsets.symmetric(horizontal: 6.w, vertical: 4.h),
                                        minimumSize: Size.zero,
                                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                      ),
                                      onPressed: () {
                                        Get.to(() => StoreDetailsScreen(
                                              store: {
                                                ..._selectedShop!,
                                                'products': storeProducts,
                                              },
                                            ));
                                      },
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            'Store Page',
                                            style: TextStyle(
                                              fontSize: 12.sp,
                                              color: primaryColor,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                          SizedBox(width: 2.w),
                                          Icon(Icons.arrow_forward_ios_rounded, size: 10.sp, color: primaryColor),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              SizedBox(height: 4.h),
                            ],
                          ),
                        ),

                        // Products List
                        SliverPadding(
                          padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 4.h),
                          sliver: storeProducts.isEmpty
                              ? SliverToBoxAdapter(
                                  child: Center(
                                    child: Padding(
                                      padding: EdgeInsets.all(24.r),
                                      child: Text(
                                        'No products available for this store',
                                        style: TextStyle(
                                          fontSize: 12.sp,
                                          color: Colors.grey.shade600,
                                        ),
                                      ),
                                    ),
                                  ),
                                )
                              : SliverList(
                                  delegate: SliverChildBuilderDelegate(
                                    (context, index) {
                                      final product = storeProducts[index];
                                      final int stock = product['stock'] is int
                                          ? product['stock']
                                          : (int.tryParse(product['stock']?.toString() ?? '10') ?? 10);
                                      final bool isOutOfStock = stock <= 0;

                                      return InkWell(
                                        onTap: () {
                                          Get.to(() => ProductDetailsScreen(
                                                id: product['id']?.toString(),
                                                name: product['name']?.toString() ?? 'Organic Product',
                                                origin: product['origin']?.toString() ?? 'Spain',
                                                price: product['price']?.toString() ?? '€4.50',
                                                imageUrl: product['imageUrl']?.toString() ?? '',
                                                description: product['description']?.toString() ?? '',
                                                category: product['category']?.toString() ?? 'Fresh Produce',
                                                stock: stock,
                                              ));
                                        },
                                        child: Container(
                                          margin: EdgeInsets.only(bottom: 8.h),
                                          padding: EdgeInsets.all(8.r),
                                          decoration: BoxDecoration(
                                            border: Border.all(
                                              color: isOutOfStock ? Colors.red.shade100 : Colors.grey.shade100,
                                            ),
                                            borderRadius: BorderRadius.circular(12.r),
                                            color: isOutOfStock ? Colors.red.withValues(alpha: 0.02) : Colors.white,
                                          ),
                                          child: Row(
                                            children: [
                                              ClipRRect(
                                                borderRadius: BorderRadius.circular(8.r),
                                                child: CachedNetworkImage(
                                                  imageUrl: product['imageUrl'] ?? '',
                                                  width: 48.w,
                                                  height: 48.w,
                                                  fit: BoxFit.cover,
                                                  placeholder: (context, url) => Container(
                                                    color: Colors.grey.shade100,
                                                    width: 48.w,
                                                    height: 48.w,
                                                    child: Center(
                                                      child: SizedBox(
                                                        width: 16,
                                                        height: 16,
                                                        child: CircularProgressIndicator(strokeWidth: 2, color: primaryColor),
                                                      ),
                                                    ),
                                                  ),
                                                  errorWidget: (context, url, error) => Container(
                                                    color: Colors.grey.shade100,
                                                    width: 48.w,
                                                    height: 48.w,
                                                    child: Icon(Icons.shopping_bag_outlined, color: primaryColor, size: 22.r),
                                                  ),
                                                ),
                                              ),
                                              SizedBox(width: 12.w),
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment: CrossAxisAlignment.start,
                                                  children: [
                                                    Text(
                                                      product['name'] ?? '',
                                                      style: TextStyle(
                                                        fontWeight: FontWeight.bold,
                                                        fontSize: 13.sp,
                                                        color: isOutOfStock ? Colors.grey.shade700 : const Color(0xFF151E13),
                                                      ),
                                                      maxLines: 1,
                                                      overflow: TextOverflow.ellipsis,
                                                    ),
                                                    SizedBox(height: 2.h),
                                                    Row(
                                                      children: [
                                                        Expanded(
                                                          child: Text(
                                                            product['origin'] ?? product['category'] ?? '',
                                                            style: TextStyle(
                                                              fontSize: 11.sp,
                                                              color: const Color(0xFF6D7A73),
                                                            ),
                                                            maxLines: 1,
                                                            overflow: TextOverflow.ellipsis,
                                                          ),
                                                        ),
                                                        if (isOutOfStock)
                                                          Container(
                                                            padding: EdgeInsets.symmetric(horizontal: 5.w, vertical: 1.h),
                                                            decoration: BoxDecoration(
                                                              color: Colors.red.withValues(alpha: 0.1),
                                                              borderRadius: BorderRadius.circular(4.r),
                                                            ),
                                                            child: Text(
                                                              'Out of stock',
                                                              style: TextStyle(
                                                                fontSize: 9.sp,
                                                                fontWeight: FontWeight.bold,
                                                                color: Colors.red.shade700,
                                                              ),
                                                            ),
                                                          ),
                                                      ],
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              SizedBox(width: 8.w),
                                              Text(
                                                product['price'].toString().startsWith('€') || product['price'].toString().startsWith('\$')
                                                    ? product['price'].toString()
                                                    : '€${product['price']}',
                                                style: TextStyle(
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 13.sp,
                                                  color: isOutOfStock ? Colors.grey : primaryColor,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      );
                                    },
                                    childCount: storeProducts.length,
                                  ),
                                ),
                        ),

                        // Extra bottom padding
                        SliverToBoxAdapter(
                          child: SizedBox(height: 48.h),
                        ),
                      ],
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildMapCircleBtn({required IconData icon, required VoidCallback onTap}) {
    return Material(
      color: Colors.white.withValues(alpha: 0.95),
      shape: const CircleBorder(),
      elevation: 3,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.all(8.r),
          child: Icon(icon, color: const Color(0xFF00694C), size: 18.r),
        ),
      ),
    );
  }
}
