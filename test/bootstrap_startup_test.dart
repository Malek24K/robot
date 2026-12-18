import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';

import 'package:vimo/bootstrap.dart';
import 'package:vimo/features/appearance/presentation/manager/appearance_cubit.dart';
import 'package:vimo/features/home/presentation/screens/home_screen.dart';
import 'package:vimo/features/session/presentation/manager/app_bloc.dart';
import 'package:vimo/features/session/presentation/manager/navigation_cubit.dart';
import 'package:vimo/features/shop/presentation/manager/shop_cubit.dart';
import 'package:vimo/features/shop/presentation/screens/shop_screen.dart';

/// Only the OS key/value boundary is substituted. Bootstrap, repositories,
/// feature data sources, use cases, Blocs and widgets are production classes.
final class _EmptyPreferences extends SharedPreferencesAsyncPlatform {
  final values = <String, String>{};
  @override
  Future<String?> getString(
    String key,
    SharedPreferencesOptions options,
  ) async => values[key];
  @override
  Future<void> setString(
    String key,
    String value,
    SharedPreferencesOptions options,
  ) async => values[key] = value;
  @override
  dynamic noSuchMethod(Invocation invocation) => throw StateError(
    'Unexpected OS preference operation: ${invocation.memberName}',
  );
}

void main() {
  testWidgets('production bootstrap starts offline and disposes cleanly', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 760);
    tester.view.devicePixelRatio = 1;
    tester.binding.platformDispatcher.accessibilityFeaturesTestValue =
        FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(
      tester.binding.platformDispatcher.clearAccessibilityFeaturesTestValue,
    );
    final oldPreferences = SharedPreferencesAsyncPlatform.instance;
    SharedPreferencesAsyncPlatform.instance = _EmptyPreferences();
    FlutterSecureStorage.setMockInitialValues({});
    addTearDown(() => SharedPreferencesAsyncPlatform.instance = oldPreferences);

    var platformNetworkCalls = 0;
    for (final name in ['nuno/wifi_setup', 'nuno/local_network']) {
      final channel = MethodChannel(name);
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        platformNetworkCalls++;
        throw PlatformException(code: 'unexpected_network_request');
      });
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          null,
        ),
      );
    }

    await tester.pumpWidget(const VimoBootstrap());
    for (var frame = 0; frame < 20; frame++) {
      await tester.pump(const Duration(milliseconds: 50));
      if (find.byType(HomeScreen).evaluate().isNotEmpty) break;
    }
    expect(tester.takeException(), isNull);
    expect(find.byType(HomeScreen), findsOneWidget);
    final context = tester.element(find.byType(HomeScreen));
    final app = context.read<AppBloc>();
    final appearance = context.read<AppearanceCubit>();
    expect(app.loading, isFalse);
    expect(app.startupError, isEmpty);
    expect(app.robotConfigured, isFalse);
    expect(app.connected, isFalse);
    expect(app.cloudSignedIn, isFalse);
    expect(appearance.state.isLoaded, isTrue);
    expect(platformNetworkCalls, 0);
    expect(find.text('ربط فيمو'), findsOneWidget);

    // The Home entry is visible before any scrolling, with no robot/account.
    final homeEntry = find.byKey(const ValueKey('home-shop-entry'));
    expect(homeEntry.hitTestable(), findsOneWidget);
    await tester.tap(homeEntry);
    await tester.pumpAndSettle();
    expect(find.byType(ShopScreen), findsOneWidget);
    final shop = tester.element(find.byType(ShopScreen)).read<ShopCubit>();
    expect(shop.state.step, 0);
    expect(shop.state.products.length, 8);
    expect(shop.state.lines.single.productId, 'vimo_robot');
    expect(shop.state.products.where((product) => product.isBase).length, 1);
    expect(shop.state.busy, isFalse);
    shop.addItem(
      'boots',
      const ShopColor(name: 'وردي', argb: 0xFFE88FAF),
      quantity: 2,
    );
    expect(platformNetworkCalls, 0);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await Future<void>.delayed(Duration.zero);
    });
    await tester.pump();
    expect(shop.isClosed, isFalse);
    context.read<NavigationCubit>().select(3);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('parents-entry')), findsNothing);
    final robotEntry = find.byKey(const ValueKey('shop-entry'));
    expect(robotEntry.hitTestable(), findsOneWidget);
    await tester.tap(robotEntry);
    await tester.pumpAndSettle();
    expect(
      tester.element(find.byType(ShopScreen)).read<ShopCubit>(),
      same(shop),
    );
    expect(shop.state.lines.last.productId, 'boots');
    expect(shop.state.lines.last.quantity, 2);
    expect(platformNetworkCalls, 0);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    // Bloc disposal is asynchronous; let its real-zone stream cleanup run too.
    await tester.runAsync(() async {
      await Future<void>.delayed(Duration.zero);
    });
    await tester.pump();
    expect(shop.isClosed, isTrue);
    expect(app.isClosed, isTrue);
    expect(appearance.isClosed, isTrue);
    expect(tester.takeException(), isNull);
    expect(platformNetworkCalls, 0);
  });
}
