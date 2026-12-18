import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:vimo/core/presentation/components/pro_components.dart';
import 'package:vimo/core/theme/app_theme.dart';
import 'package:vimo/features/shop/presentation/manager/shop_cubit.dart';
import 'package:vimo/features/shop/presentation/widgets/shop_ui_components.dart';

class ShopCustomRequest extends StatefulWidget {
  const ShopCustomRequest({super.key, required this.state});
  final ShopState state;
  @override
  State<ShopCustomRequest> createState() => _ShopCustomRequestState();
}

class _ShopCustomRequestState extends State<ShopCustomRequest> {
  late final TextEditingController _request = TextEditingController(
    text: widget.state.customRequest,
  );
  @override
  void dispose() {
    _request.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.vimo;
    final cubit = context.read<ShopCubit>();
    return ProSurface(
      accent: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const ShopSectionTitle(
            'عندك فكرة مختلفة؟',
            subtitle:
                'صف القطعة التي تريدها وأرفق صورة مرجعية. نناقش التنفيذ والسعر معك عبر واتساب.',
          ),
          TextField(
            key: const ValueKey('shop-custom-request'),
            controller: _request,
            enabled: !widget.state.busy,
            minLines: 3,
            maxLines: 6,
            maxLength: 1000,
            textInputAction: TextInputAction.newline,
            keyboardType: TextInputType.multiline,
            onChanged: cubit.updateCustomRequest,
            decoration: InputDecoration(
              labelText: 'طلب خاص · اختياري',
              alignLabelWithHint: true,
              hintText: 'مثلاً: حقيبة صغيرة بلونين، مع الحرف الأول من اسمي…',
              errorText: widget.state.fieldErrors['customRequest'],
            ),
          ),
          const SizedBox(height: 14),
          ShopPrimaryButton(
            key: const ValueKey('shop-pick-images'),
            label: widget.state.referenceImages.isEmpty
                ? 'أرفق صورة لفكرتك'
                : 'أضف صورة أخرى (${widget.state.referenceImages.length}/4)',
            icon: Icons.add_photo_alternate_outlined,
            outlined: true,
            busy: widget.state.busy,
            onPressed: widget.state.referenceImages.length >= 4
                ? null
                : cubit.pickImages,
          ),
          const SizedBox(height: 8),
          Text(
            'حتى 4 صور · 8 ميغابايت للصورة · JPEG أو PNG أو WebP',
            style: TextStyle(fontSize: 10, color: p.muted, height: 1.7),
          ),
          if (widget.state.referenceImages.isNotEmpty) ...[
            const SizedBox(height: 16),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final image in widget.state.referenceImages)
                  SizedBox(
                    key: ValueKey('shop-reference-${image.id}'),
                    width: 96,
                    child: Column(
                      children: [
                        Stack(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(16),
                              child: Image.memory(
                                image.bytes,
                                width: 96,
                                height: 96,
                                fit: BoxFit.cover,
                                cacheWidth: 288,
                                semanticLabel: image.fileName,
                                errorBuilder: (_, _, _) => Container(
                                  width: 96,
                                  height: 96,
                                  color: p.surface,
                                  child: const Icon(Icons.image_outlined),
                                ),
                              ),
                            ),
                            PositionedDirectional(
                              top: 0,
                              end: 0,
                              child: IconButton.filled(
                                key: ValueKey('shop-remove-image-${image.id}'),
                                tooltip: 'حذف الصورة ${image.fileName}',
                                visualDensity: VisualDensity.compact,
                                style: IconButton.styleFrom(
                                  backgroundColor: p.surface.withValues(
                                    alpha: .92,
                                  ),
                                  foregroundColor: p.ink,
                                ),
                                onPressed: widget.state.busy
                                    ? null
                                    : () => cubit.removeImage(image.id),
                                icon: const Icon(Icons.close_rounded, size: 17),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 5),
                        Text(
                          image.fileName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textDirection: TextDirection.ltr,
                          style: TextStyle(fontSize: 10, color: p.muted),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              'الصور جاهزة للمشاركة. ستجد زر إرسالها مع تعليمات واتساب في مراجعة الطلب.',
              style: TextStyle(fontSize: 11, color: p.muted, height: 1.8),
            ),
          ],
        ],
      ),
    );
  }
}
