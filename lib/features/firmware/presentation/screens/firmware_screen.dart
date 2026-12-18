import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:vimo/core/theme/app_theme.dart';
import 'package:vimo/features/firmware/domain/repositories/firmware_repository.dart';
import 'package:vimo/features/firmware/domain/usecases/firmware_usecases.dart';
import 'package:vimo/core/presentation/widgets.dart';
import 'package:vimo/features/firmware/presentation/manager/firmware_cubit.dart';
import 'package:vimo/features/firmware/presentation/widgets/firmware_manual_panel.dart';
import 'package:vimo/features/firmware/presentation/widgets/firmware_online_panel.dart';
import 'package:vimo/features/firmware/presentation/widgets/firmware_progress_panel.dart';

class FirmwareScreen extends StatefulWidget {
  const FirmwareScreen({super.key, this.cubit});
  final FirmwareCubit? cubit;
  @override
  State<FirmwareScreen> createState() => _FirmwareScreenState();
}

class _FirmwareScreenState extends State<FirmwareScreen> {
  late final FirmwareCubit _cubit;
  @override
  void initState() {
    super.initState();
    _cubit =
        widget.cubit ??
        FirmwareCubit(
          FirmwareUseCases(context.read<FirmwareRepositoryFactory>()()),
        );
    unawaited(_cubit.load());
  }

  @override
  void dispose() {
    if (widget.cubit == null) unawaited(_cubit.close());
    super.dispose();
  }

  Future<void> _confirmInstall() async {
    final selected = _cubit.state.selected;
    if (selected == null || _cubit.state.blockedReason != null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('تثبيت الإصدار ${selected.version}؟'),
        content: const Text(
          'وصّل فيمو بمصدر USB ثابت، وأبقِ الهاتف والروبوت على شبكة البيت. لا تغلق التطبيق ولا تفصل الكهرباء. يعاد تشغيل الروبوت بعد التحقق. إعدادات الربط تبقى محفوظة، أما الحالة المؤقتة والرسالة الموجودة في الذاكرة فتُفقد عند إعادة التشغيل.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('رجوع'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('تحديث الآن'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) await _cubit.install();
  }

  @override
  Widget build(
    BuildContext context,
  ) => BlocBuilder<FirmwareCubit, FirmwareState>(
    bloc: _cubit,
    builder: (context, state) {
      final status = state.status;
      return PopScope(
        canPop: !state.working,
        child: Scaffold(
          appBar: AppBar(
            title: const Text('تحديث فيمو'),
            automaticallyImplyLeading: !state.working,
          ),
          body: SafeArea(
            child: PageBody(
              key: const PageStorageKey('firmware'),
              children: [
                const SectionHeading(
                  'مركز تحديثات فيمو',
                  subtitle:
                      'تحقّق من الإصدار المنشور وحمّله، أو اختر ملف .vimo يدوياً. لا تحتاج أردوينو.',
                ),
                if (state.loading) const LinearProgressIndicator(),
                if (state.error.isNotEmpty) Notice(state.error, warning: true),
                if (state.onlineError.isNotEmpty)
                  Notice(state.onlineError, warning: true),
                if (state.success)
                  const Notice(
                    'اكتمل التحديث وتأكد تشغيل الإصدار الجديد. إعدادات الربط محفوظة.',
                  ),
                if (status != null)
                  Panel(
                    color: VimoColors.lavender,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'الإصدار الحالي: ${status.firmware}',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 8),
                        Text('الروبوت: ${status.hardwareId}'),
                        const SizedBox(height: 8),
                        Text(
                          status.available
                              ? 'التحديث اللاسلكي مفعّل.'
                              : !status.layoutReady
                              ? 'يلزم تفعيل OTA عبر USB مرة واحدة.'
                              : 'مفتاح توقيع الناشر غير مجهز.',
                        ),
                        if (status.busy)
                          const Text(
                            'هناك عملية تحديث قيد التنفيذ على الروبوت.',
                          ),
                        if (status.robotBusy)
                          const Text(
                            'أنهِ جلسة الفوكس أو انتظر انتهاء طلب الروبوت ثم أعد الفحص.',
                          ),
                      ],
                    ),
                  ),
                if (state.working)
                  FirmwareProgressPanel(
                    state: state,
                    onCancel: _cubit.cancelInstall,
                  ),
                FirmwareOnlinePanel(
                  state: state,
                  onCheck: () => _cubit.checkOnline(),
                  onDownload: _cubit.download,
                  onCancel: _cubit.cancelDownload,
                ),
                FirmwareManualPanel(
                  state: state,
                  onPick: _cubit.pick,
                  onInstall: _confirmInstall,
                  onReload: _cubit.load,
                ),
                const Notice(
                  'استخدم شبكة البيت ومصدر تغذية ثابتاً. لا تستخدم شبكة VIMO-SETUP المفتوحة أثناء التحديث. لا تفصل USB أو البطارية أثناء الكتابة وإعادة التشغيل.',
                ),
                const Notice(
                  'انقطاع الرفع قبل اعتماد النسخة الجديدة يترك البرنامج السابق. الرجوع التلقائي بعد فشل إقلاع نسخة جديدة ليس مضموناً في البناء الافتراضي؛ اختبر كل إصدار قبل توزيعه.',
                  warning: true,
                ),
                OutlinedButton.icon(
                  onPressed: state.locked ? null : _cubit.load,
                  icon: const Icon(Icons.refresh),
                  label: const Text('فحص الإصدار والاتصال من جديد'),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}
