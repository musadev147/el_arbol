import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import '../featuers/customers/orders/data/customer_orders_api.dart';
import 'di.dart';

/// Centralized manager tracking active / current orders count for Wholesale role.
class WholesaleOrdersManager {
  static final WholesaleOrdersManager instance = WholesaleOrdersManager._();
  WholesaleOrdersManager._();

  /// Total count of Current / Active orders in Wholesale role
  final RxInt activeOrdersCountRx = 0.obs;

  bool _isPreviousOrder(String status) {
    final s = status.trim().toLowerCase();
    return s == 'delivered' ||
        s == 'completed' ||
        s == 'cancelled' ||
        s == 'canceled' ||
        s == 'returned' ||
        s == 'rejected';
  }

  void updateFromOrdersList(List<dynamic> serverOrders) {
    final List<dynamic> localOrders =
        (appData.read('wholesale_placed_orders') is List)
            ? List<dynamic>.from(appData.read('wholesale_placed_orders'))
            : [];

    final List<String> deletedKeys =
        (appData.read('wholesale_deleted_orders') is List)
            ? List<String>.from(appData.read('wholesale_deleted_orders'))
            : [];

    final Map<String, dynamic> mergedMap = {};
    for (final o in localOrders) {
      if (o is Map) {
        final key = o['order_number']?.toString() ?? o['id']?.toString() ?? '';
        if (key.isNotEmpty && !deletedKeys.contains(key)) {
          mergedMap[key] = Map<String, dynamic>.from(o);
        }
      }
    }
    for (final o in serverOrders) {
      if (o is Map) {
        final key = o['order_number']?.toString() ?? o['id']?.toString() ?? '';
        if (key.isNotEmpty && !deletedKeys.contains(key)) {
          mergedMap[key] = Map<String, dynamic>.from(o);
        }
      }
    }

    final currentOrders = mergedMap.values
        .where((o) => !_isPreviousOrder(o['status']?.toString() ?? 'Pending'))
        .toList();

    _safeUpdate(() {
      activeOrdersCountRx.value = currentOrders.length;
    });
  }

  Future<void> fetchCurrentOrdersCount() async {
    try {
      final data = await CustomerOrdersApi.instance.getOrders();
      List<dynamic> list = [];
      if (data is List) {
        list = data;
      } else if (data is Map) {
        if (data.containsKey('results') && data['results'] is List) {
          list = data['results'];
        } else if (data.containsKey('data') && data['data'] is List) {
          list = data['data'];
        } else if (data.containsKey('orders') && data['orders'] is List) {
          list = data['orders'];
        }
      }
      updateFromOrdersList(list);
    } catch (_) {
      // If offline or network error, calculate from local orders
      updateFromOrdersList([]);
    }
  }

  void _safeUpdate(void Function() updateFn) {
    if (WidgetsBinding.instance.schedulerPhase == SchedulerPhase.idle) {
      updateFn();
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        updateFn();
      });
    }
  }
}
