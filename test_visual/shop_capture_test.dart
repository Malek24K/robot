// Actual Flutter renders with synthetic data, real bundled fonts/assets, and
// a fake gateway. Run with --dart-define=SHOP_CAPTURE=true to save the PNGs.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vimo/features/shop/presentation/manager/shop_cubit.dart';

import '../test/shop/shop_widget_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final brightness in [Brightness.light, Brightness.dark]) {
    testWidgets('capture phone combined front and rear in ${brightness.name}', (
      tester,
    ) async {
      final previousShadows = debugDisableShadows;
      debugDisableShadows = false;
      addTearDown(() => debugDisableShadows = previousShadows);
      final gateway = ShopWidgetGateway();
      final cubit = await mountShop(tester, gateway, brightness: brightness);
      cubit.addItem(
        'boots',
        const ShopColor(name: 'زهري', argb: 0xFFEB8DB6),
        quantity: 2,
      );
      cubit.addItem(
        'head_bow',
        const ShopColor(name: 'زهري', argb: 0xFFEB8DB6),
      );
      cubit.addItem('headset', const ShopColor(name: 'أسود', argb: 0xFF292B32));
      cubit.addItem('backpack', const ShopColor(name: 'بني', argb: 0xFF95684F));
      cubit.addItem(
        'necktie',
        const ShopColor(name: 'بنفسجي', argb: 0xFF6959C8),
      );
      await tester.pumpAndSettle();
      await captureShopUi(tester, '10_${brightness.name}_combined_front');
      final rear = find.byKey(const ValueKey('shop-view-الخلف'));
      await Scrollable.ensureVisible(tester.element(rear), alignment: .8);
      await tester.tap(rear);
      await tester.pumpAndSettle();
      final list = tester.widget<ListView>(
        find.byKey(const ValueKey('shop-scroll')),
      );
      list.controller!.jumpTo(0);
      await tester.pumpAndSettle();
      await captureShopUi(tester, '11_${brightness.name}_combined_rear');
      expect(cubit.state.preview, hasLength(5));
      if (brightness == Brightness.light) {
        cubit.addItem(
          'camping_backpack',
          const ShopColor(name: 'زيتي', argb: 0xFF8B9A6D),
        );
        cubit.addItem(
          'phone_holder',
          const ShopColor(name: 'بنفسجي', argb: 0xFF6959C8),
        );
        await tester.pumpAndSettle();
        await captureShopUi(tester, '12_full_accessories_rear');
        expect(cubit.state.preview, hasLength(6));
      }
      expect(gateway.opened, isEmpty);
      expect(gateway.shared, isEmpty);
      expect(tester.takeException(), isNull);
    });
  }
}
