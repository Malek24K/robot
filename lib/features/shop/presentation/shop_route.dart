import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:vimo/features/shop/presentation/manager/shop_cubit.dart';
import 'package:vimo/features/shop/presentation/screens/shop_screen.dart';

/// The composition root owns the draft Cubit for this app session. Closing a
/// route, opening WhatsApp, or cancelling the system share sheet won't erase it.
Future<void> showVimoShop(BuildContext context) {
  final cubit = context.read<ShopCubit>();
  return Navigator.of(context).push<void>(
    MaterialPageRoute(
      settings: const RouteSettings(name: '/shop'),
      builder: (_) =>
          BlocProvider.value(value: cubit, child: const ShopScreen()),
    ),
  );
}
