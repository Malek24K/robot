import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:vimo/core/presentation/widgets.dart';
import 'package:vimo/core/theme/app_theme.dart';
import 'package:vimo/features/shop/presentation/manager/shop_cubit.dart';
import 'package:vimo/features/shop/presentation/widgets/shop_cart_panel.dart';
import 'package:vimo/features/shop/presentation/widgets/shop_catalog_content.dart';
import 'package:vimo/features/shop/presentation/widgets/shop_customer_form.dart';
import 'package:vimo/features/shop/presentation/widgets/shop_review_content.dart';
import 'package:vimo/features/shop/presentation/widgets/shop_step_header.dart';
import 'package:vimo/features/shop/presentation/widgets/shop_ui_components.dart';

/// A session-owned Cubit keeps choices when the user closes this route or
/// switches to WhatsApp. Only an explicit new-order action resets the draft.
class ShopScreen extends StatefulWidget {
  const ShopScreen({super.key});
  @override
  State<ShopScreen> createState() => _ShopScreenState();
}

class _ShopScreenState extends State<ShopScreen> {
  final _scroll = ScrollController();
  final _customerForm = GlobalKey<ShopCustomerFormState>();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _step(int step) {
    FocusManager.instance.primaryFocus?.unfocus();
    final cubit = context.read<ShopCubit>();
    cubit.setStep(step);
    if (step == 2 && cubit.state.step == 1) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted)
          _customerForm.currentState?.focusFirstError(cubit.state.fieldErrors);
      });
    }
  }

  void _back() {
    final state = context.read<ShopCubit>().state;
    if (state.busy) return;
    if (state.step > 0) {
      _step(state.step - 1);
    } else {
      Navigator.of(context).maybePop();
    }
  }

  Future<void> _newOrder() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('بدء طلب جديد؟'),
        content: const Text('ستُمسح اختياراتك وبياناتك والصور من هذه المسودة.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('احتفظ بطلبي'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('ابدأ طلبًا جديدًا'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) context.read<ShopCubit>().resetOrder();
  }

  void _scrollTop() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _scroll.hasClients) _scroll.jumpTo(0);
    });
  }

  @override
  Widget build(BuildContext context) => BlocConsumer<ShopCubit, ShopState>(
    listenWhen: (previous, current) =>
        previous.step != current.step ||
        previous.formRevision != current.formRevision ||
        previous.notice != current.notice ||
        previous.error != current.error,
    listener: (context, state) {
      if (state.notice.isNotEmpty) {
        ScaffoldMessenger.of(context)
          ..clearSnackBars()
          ..showSnackBar(SnackBar(content: Text(state.notice)));
      }
      // A focused invalid field manages its own scroll position.
      if (state.fieldErrors.isEmpty &&
          (state.error.isNotEmpty || state.notice.isEmpty))
        _scrollTop();
    },
    builder: (context, state) {
      final p = context.vimo;
      final cubit = context.read<ShopCubit>();
      final largeText = MediaQuery.textScalerOf(context).scale(14) > 21;
      return PopScope<Object?>(
        canPop: !state.busy && state.step == 0,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _back();
        },
        child: Scaffold(
          backgroundColor: p.background,
          appBar: AppBar(
            title: const Text('متجر فيمو'),
            centerTitle: true,
            leading: BackButton(onPressed: state.busy ? null : _back),
            actions: [
              PopupMenuButton<String>(
                key: const ValueKey('shop-options'),
                tooltip: 'خيارات الطلب',
                enabled: !state.busy,
                onSelected: (_) => _newOrder(),
                itemBuilder: (_) => [
                  const PopupMenuItem(
                    value: 'reset',
                    child: Text('بدء طلب جديد'),
                  ),
                ],
                icon: const Icon(Icons.more_horiz_rounded),
              ),
            ],
          ),
          body: SafeArea(
            top: false,
            bottom: false,
            child: LayoutBuilder(
              builder: (context, box) => Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1040),
                  child: ListView(
                    key: const ValueKey('shop-scroll'),
                    controller: _scroll,
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: EdgeInsets.fromLTRB(
                      box.maxWidth < 360 ? 16 : 24,
                      0,
                      box.maxWidth < 360 ? 16 : 24,
                      28,
                    ),
                    children: [
                      ShopStepHeader(
                        step: state.step,
                        enabled: !state.busy,
                        onStep: _step,
                      ),
                      const SizedBox(height: 16),
                      if (state.error.isNotEmpty)
                        Notice(
                          state.error,
                          key: const ValueKey('shop-error'),
                          warning: true,
                        ),
                      if (state.products.isEmpty)
                        const Padding(
                          padding: EdgeInsets.all(40),
                          child: Center(child: CircularProgressIndicator()),
                        )
                      else
                        KeyedSubtree(
                          key: ValueKey(
                            'shop-stage-${state.step}-${state.formRevision}',
                          ),
                          child: switch (state.step) {
                            0 => ShopCatalogContent(state: state),
                            1 => Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                ShopCustomerForm(
                                  key: _customerForm,
                                  customer: state.customer,
                                  onChanged: cubit.updateCustomer,
                                  errors: state.fieldErrors,
                                  enabled: !state.busy,
                                ),
                                const SizedBox(height: 22),
                                ShopCartPanel(state: state, editable: false),
                                const SizedBox(height: 12),
                                TextButton.icon(
                                  key: const ValueKey('shop-edit-selection'),
                                  onPressed: state.busy ? null : () => _step(0),
                                  icon: const Icon(Icons.tune_rounded),
                                  label: const Text('تعديل القطع والألوان'),
                                ),
                              ],
                            ),
                            _ => ShopReviewContent(state: state),
                          },
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          bottomNavigationBar: DecoratedBox(
            decoration: BoxDecoration(
              color: p.surface,
              border: Border(
                top: BorderSide(color: p.primaryBright.withValues(alpha: .18)),
              ),
              boxShadow: [
                BoxShadow(
                  color: p.shadow,
                  blurRadius: 28,
                  offset: const Offset(0, -6),
                ),
              ],
            ),
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 13, 20, 13),
                child: Center(
                  heightFactor: 1,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 992),
                    child: ShopPrimaryButton(
                      key: ValueKey(
                        state.step == 0
                            ? 'shop-continue'
                            : state.step == 1
                            ? 'shop-review'
                            : 'shop-open-whatsapp',
                      ),
                      label: state.step == 0
                          ? largeText
                                ? 'متابعة الطلب'
                                : state.totalQuantity == 0
                                ? 'متابعة طلبك الخاص'
                                : 'متابعة الطلب · ${state.totalQuantity} قطعة'
                          : state.step == 1
                          ? 'مراجعة الطلب'
                          : largeText
                          ? 'فتح واتساب'
                          : 'فتح واتساب لإرسال الطلب',
                      icon: state.step == 2
                          ? Icons.chat_bubble_outline_rounded
                          : Icons.arrow_back_rounded,
                      busy: state.busy,
                      onPressed: state.products.isEmpty
                          ? null
                          : state.step == 2
                          ? cubit.openWhatsApp
                          : () => _step(state.step + 1),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}
