import 'dart:developer';
import 'package:dio/dio.dart';
import 'package:rxdart/rxdart.dart';
import '../../../../../../networks/rx_base.dart';
import '../../../../../common_wigdets/app_toast.dart';
import '../model/get_product_model.dart';
import '../model/get_category_model.dart';
import '../model/leftover_store_model.dart';
import 'api.dart';

/// Reactive response handler for fetching customer products.
class GetProductRx extends RxResponseInt<GetProductModel> {
  static GetProductRx? _instance;
  static GetProductRx get instance =>
      _instance ??= GetProductRx(empty: GetProductModel(), dataFetcher: BehaviorSubject<GetProductModel>());

  final api = GetProductApi.instance;

  GetProductRx({
    required super.empty,
    required super.dataFetcher,
  }) {
    _instance = this;
  }

  ValueStream<GetProductModel> get valueStreamData => dataFetcher.stream;

  /// Fetches products from the remote server.
  Future<void> fetchProducts() async {
    try {
      final data = await api.getProductsData();
      await handleSuccessWithReturn(data);
    } catch (error) {
      log("Fetch products error: $error");
      await handleErrorWithReturn(error);
    }
  }

  @override
  handleSuccessWithReturn(GetProductModel data) {
    if (!dataFetcher.isClosed) {
      dataFetcher.sink.add(data);
    }
    return data;
  }

  @override
  handleErrorWithReturn(error) {
    String message = "Failed to load products";

    if (error is DioException) {
      message = error.response?.data["message"] ?? message;

      if (error.type == DioExceptionType.connectionError) {
        message = "Check Your Network Connection";
      }
    }

    AppToast.error(message);
    if (!dataFetcher.isClosed) {
      dataFetcher.sink.addError(error);
    }
  }
}

/// Reactive response handler for fetching customer categories.
class GetCategoryRx extends RxResponseInt<GetCategoryModel> {
  final api = GetCategoryApi.instance;

  GetCategoryRx({
    required super.empty,
    required super.dataFetcher,
  });

  ValueStream get valueStreamData => dataFetcher.stream;

  /// Fetches categories from the remote server.
  Future<void> fetchCategories() async {
    try {
      final data = await api.getCategoriesData();
      await handleSuccessWithReturn(data);
    } catch (error) {
      log("Fetch categories error: $error");
      await handleErrorWithReturn(error);
    }
  }

  @override
  handleSuccessWithReturn(GetCategoryModel data) {
    if (!dataFetcher.isClosed) {
      dataFetcher.sink.add(data);
    }
    return data;
  }

  @override
  handleErrorWithReturn(error) {
    String message = "Failed to load categories";

    if (error is DioException) {
      message = error.response?.data["message"] ?? message;
    }

    AppToast.error(message);
    if (!dataFetcher.isClosed) {
      dataFetcher.sink.addError(error);
    }
  }
}

class GetLeftoverStoreRx extends RxResponseInt<List<LeftoverStoreModel>> {
  final api = GetLeftoverStoreApi.instance;

  GetLeftoverStoreRx({
    required super.empty,
    required super.dataFetcher,
  });

  ValueStream<List<LeftoverStoreModel>> get valueStreamData => dataFetcher.stream;

  Future<void> fetchLeftoverStores() async {
    try {
      final data = await api.getLeftoverStores();
      await handleSuccessWithReturn(data);
    } catch (error) {
      log("Fetch leftover stores error: $error");
      await handleErrorWithReturn(error);
    }
  }

  @override
  handleSuccessWithReturn(List<LeftoverStoreModel> data) {
    if (!dataFetcher.isClosed) {
      dataFetcher.sink.add(data);
    }
    return data;
  }

  @override
  handleErrorWithReturn(error) {
    String message = "Failed to load leftover stores";

    if (error is DioException) {
      message = error.response?.data["message"] ?? message;
      if (error.type == DioExceptionType.connectionError) {
        message = "Check Your Network Connection";
      }
    }

    AppToast.error(message);
    if (!dataFetcher.isClosed) {
      dataFetcher.sink.addError(error);
    }
  }
}
