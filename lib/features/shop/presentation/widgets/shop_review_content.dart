import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:vimo/core/presentation/components/pro_components.dart';
import 'package:vimo/core/theme/app_theme.dart';
import 'package:vimo/features/shop/domain/usecases/shop_usecases.dart';
import 'package:vimo/features/shop/presentation/manager/shop_cubit.dart';
import 'package:vimo/features/shop/presentation/widgets/shop_cart_panel.dart';
import 'package:vimo/features/shop/presentation/widgets/shop_robot_preview.dart';
import 'package:vimo/features/shop/presentation/widgets/shop_ui_components.dart';

class ShopReviewContent extends StatelessWidget {
  const ShopReviewContent({super.key, required this.state});
  final ShopState state;

  Future<void> _share(BuildContext context) async {
    final box = context.findRenderObject() as RenderBox?;
    ShopShareAnchor? anchor;
    if (box != null && box.hasSize) {
      final origin = box.localToGlobal(Offset.zero);
      anchor = ShopShareAnchor(
        x: origin.dx,
        y: origin.dy,
        width: box.size.width,
        height: box.size.height,
      );
    }
    await context.read<ShopCubit>().shareImages(anchor: anchor);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.vimo;
    final cubit = context.read<ShopCubit>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const ShopSectionTitle(
          'طلبك جاهز للمراجعة',
          subtitle:
              'راجع القطع والألوان وبياناتك، ثم افتح واتساب لإرسال التفاصيل.',
        ),
        ProSurface(
          padding: const EdgeInsets.all(8),
          child: ShopPreviewStage(
            child: ShopRobotPreview(selections: state.preview, height: 230),
          ),
        ),
        const SizedBox(height: 18),
        ShopCartPanel(state: state, editable: false),
        const SizedBox(height: 18),
        ProSurface(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ShopSectionTitle(
                'بيانات التواصل',
                action: IconButton(
                  key: const ValueKey('shop-edit-customer'),
                  tooltip: 'تعديل بيانات التواصل',
                  onPressed: state.busy ? null : () => cubit.setStep(1),
                  icon: const Icon(Icons.edit_outlined),
                ),
              ),
              _detail(
                context,
                Icons.person_outline_rounded,
                state.customer.name,
              ),
              _detail(
                context,
                Icons.phone_outlined,
                state.customer.phone,
                ltr: true,
              ),
              _detail(
                context,
                Icons.location_on_outlined,
                [
                  state.customer.city,
                  state.customer.address,
                ].where((part) => part.trim().isNotEmpty).join(' · '),
              ),
              if (state.customer.note.trim().isNotEmpty)
                _detail(context, Icons.edit_note_rounded, state.customer.note),
              if (state.customRequest.trim().isNotEmpty) ...[
                const Divider(height: 30),
                const Text(
                  'طلبك الخاص',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                Text(
                  state.customRequest,
                  style: TextStyle(fontSize: 12, height: 1.9, color: p.muted),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 18),
        ProSurface(
          accent: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const ShopSectionTitle('كيف يصلنا طلبك؟'),
              _instruction(
                context,
                '1',
                'أرسل التفاصيل',
                'اضغط «فتح واتساب»، ثم راجع الرسالة واضغط إرسال داخل المحادثة.',
              ),
              if (state.referenceImages.isNotEmpty) ...[
                const SizedBox(height: 18),
                _instruction(
                  context,
                  '2',
                  'شارك الصور المرجعية',
                  'بعد إرسال التفاصيل، اضغط «مشاركة الصور» واختر واتساب ثم محادثة فيمو على الرقم أدناه.',
                ),
              ],
              const SizedBox(height: 16),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: p.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: p.line),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 4,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.chat_bubble_outline_rounded,
                        color: p.primaryBright,
                        size: 20,
                      ),
                      const SizedBox(width: 9),
                      const Expanded(
                        child: SelectableText(
                          ShopOrderFormatter.merchantDisplayPhone,
                          textDirection: TextDirection.ltr,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      IconButton(
                        key: const ValueKey('shop-copy-phone'),
                        tooltip: 'نسخ رقم المتجر',
                        onPressed: () async {
                          await Clipboard.setData(
                            const ClipboardData(
                              text: ShopOrderFormatter.merchantDisplayPhone,
                            ),
                          );
                          if (context.mounted)
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('تم نسخ رقم متجر فيمو.'),
                              ),
                            );
                        },
                        icon: const Icon(Icons.copy_rounded, size: 18),
                      ),
                    ],
                  ),
                ),
              ),
              if (state.referenceImages.isNotEmpty) ...[
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final image in state.referenceImages)
                      ClipRRect(
                        borderRadius: BorderRadius.circular(13),
                        child: Image.memory(
                          image.bytes,
                          width: 60,
                          height: 60,
                          fit: BoxFit.cover,
                          cacheWidth: 180,
                          semanticLabel: image.fileName,
                          errorBuilder: (_, _, _) => SizedBox.square(
                            dimension: 60,
                            child: Icon(Icons.image_outlined, color: p.muted),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Builder(
                  builder: (buttonContext) => ShopPrimaryButton(
                    key: const ValueKey('shop-share-images'),
                    label: 'مشاركة الصور (${state.referenceImages.length})',
                    icon: Icons.ios_share_rounded,
                    outlined: true,
                    busy: state.busy,
                    onPressed: () => _share(buttonContext),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'تفتح قائمة المشاركة لاختيار المحادثة. إذا لم يرفق واتساب النص مع الصور، أرسل التفاصيل باستخدام الزر الرئيسي.',
                  style: TextStyle(fontSize: 10, color: p.muted, height: 1.8),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 18),
        ProSurface(
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 5),
          child: ExpansionTile(
            key: const ValueKey('shop-message-expansion'),
            tilePadding: EdgeInsets.zero,
            childrenPadding: const EdgeInsets.only(bottom: 15),
            shape: const Border(),
            collapsedShape: const Border(),
            title: const Text(
              'معاينة رسالة واتساب',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
            ),
            leading: const Icon(Icons.description_outlined, size: 21),
            children: [
              SelectableText(
                state.orderMessage,
                key: const ValueKey('shop-order-message'),
                textDirection: TextDirection.rtl,
                style: TextStyle(color: p.muted, height: 1.9, fontSize: 12),
              ),
              const SizedBox(height: 14),
              ShopPrimaryButton(
                key: const ValueKey('shop-copy-order'),
                label: 'نسخ تفاصيل الطلب',
                icon: Icons.copy_all_outlined,
                outlined: true,
                busy: state.busy,
                onPressed: cubit.copyOrder,
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Text(
          'إرسال الرسالة لا يُعدّ دفعًا أو تأكيدًا للتوفر. نؤكد معك السعر والتفاصيل عبر واتساب.',
          textAlign: TextAlign.center,
          style: TextStyle(color: p.muted, fontSize: 11, height: 1.8),
        ),
      ],
    );
  }

  Widget _detail(
    BuildContext context,
    IconData icon,
    String text, {
    bool ltr = false,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 9),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 19, color: context.vimo.muted),
        const SizedBox(width: 11),
        Expanded(
          child: Text(
            text,
            textDirection: ltr ? TextDirection.ltr : null,
            textAlign: TextAlign.start,
            style: const TextStyle(fontSize: 13, height: 1.7),
          ),
        ),
      ],
    ),
  );

  Widget _instruction(
    BuildContext context,
    String number,
    String title,
    String body,
  ) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Container(
        width: 29,
        height: 29,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: context.vimo.primary,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          number,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 13,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
      const SizedBox(width: 11),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(
              body,
              style: TextStyle(
                fontSize: 11,
                height: 1.8,
                color: context.vimo.muted,
              ),
            ),
          ],
        ),
      ),
    ],
  );
}
