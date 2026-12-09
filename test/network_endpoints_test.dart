import 'package:flutter_test/flutter_test.dart';
import 'package:el_arbol/networks/endpoints.dart';

void main() {
  group('API endpoints', () {
    test('updated product and order APIs use the updated backend', () {
      expect(
        Endpoints.getProducts(),
        'https://backend.elarbolfrutal.es/api/products/products/',
      );
      expect(
        Endpoints.customerOrderDetails('ORD145528631'),
        'https://backend.elarbolfrutal.es/api/orders/ORD145528631/',
      );
      expect(
        Endpoints.updateBasketItem('85'),
        'https://backend.elarbolfrutal.es/api/orders/basket/items/85/',
      );
      expect(
        Endpoints.checkoutDeliveryWindow(),
        'https://backend.elarbolfrutal.es/api/orders/checkout/delivery-window/',
      );
      expect(
        Endpoints.checkoutConfirm(),
        'https://backend.elarbolfrutal.es/api/orders/checkout/confirm/',
      );
    });

    test('wholesale auth uses updated backend while legacy APIs remain', () {
      expect(
        Endpoints.signIn(role: 'wholesale'),
        'https://backend.elarbolfrutal.es/api/wholesale/auth/login/',
      );
      expect(
        Endpoints.register(role: 'customer'),
        'auth/register/',
      );
      expect(Endpoints.createProduct(), 'products/products/');
      expect(Endpoints.customerProfile(), 'auth/profile/');
    });
  });
}
