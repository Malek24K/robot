import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:vimo/core/theme/app_theme.dart';
import 'package:vimo/features/session/presentation/manager/app_bloc.dart';
import 'package:vimo/core/presentation/widgets.dart';
import 'package:vimo/features/cloud/presentation/models/cloud_view_data.dart';
import 'package:vimo/features/cloud/presentation/manager/cloud_cubit.dart';
import 'package:vimo/features/cloud/presentation/widgets/cloud_account_panel.dart';
import 'package:vimo/features/cloud/presentation/widgets/cloud_auth_form.dart';
import 'package:vimo/features/cloud/presentation/widgets/cloud_project_settings.dart';
import 'package:vimo/features/cloud/presentation/widgets/cloud_robot_panel.dart';

class CloudScreen extends StatelessWidget {
  const CloudScreen({super.key, required this.app, this.purchaseFlow = false});
  final AppBloc app;
  final bool purchaseFlow;

  Future<CloudAuthResult> _authenticate(
    BuildContext context,
    CloudAuthSubmission request,
  ) async {
    var notice = 'تم تسجيل الدخول.';
    final ok = await act(context, app, () async {
      switch (request.mode) {
        case CloudAuthMode.signup:
          final signedIn = await app.signUp(
            request.name,
            request.email,
            request.password,
          );
          notice = signedIn
              ? 'تم إنشاء الحساب.'
              : 'راجع بريدك لتأكيد الحساب، ثم سجّل الدخول. يمكنك إدخال رمز التحقق عند توفره.';
        case CloudAuthMode.verify:
          await app.verifyCloudSignup(request.email, request.otp);
        case CloudAuthMode.recovery:
          await app.recoverCloudPassword(
            request.email,
            request.otp,
            request.password,
          );
          notice = 'تم تحديث كلمة المرور.';
        case CloudAuthMode.login:
          await app.signIn(request.email, request.password);
      }
    });
    if (ok && context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(notice)));
    }
    return CloudAuthResult(ok, notice);
  }

  Future<bool> _confirm(
    BuildContext context,
    String title,
    String body,
  ) async =>
      await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: Text(title),
          content: Text(body),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: const Text('رجوع'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: const Text('تأكيد'),
            ),
          ],
        ),
      ) ??
      false;

  @override
  Widget build(BuildContext context) => BlocProvider(
    create: (_) => CloudCubit(app.useCases.cloud),
    child: Scaffold(
      appBar: AppBar(
        title: Text(purchaseFlow ? 'حسابك للشراء' : 'الحساب والسحابة'),
      ),
      body: SafeArea(
        child: BlocBuilder<CloudCubit, CloudViewData>(
          builder: (context, data) => PageBody(
            children: [
              SectionHeading(
                purchaseFlow ? 'طلبك مرتبط بحسابك.' : 'من مكتب لمكتب.',
                subtitle: purchaseFlow
                    ? 'سجّل الدخول أو أنشئ حسابًا، ثم ارجع لإكمال طلب فيمو.'
                    : 'إعداد مرة واحدة، ورسائل حقيقية بعدها.',
              ),
              if (!purchaseFlow && !data.preconfigured)
                CloudProjectSettings(
                  key: const ValueKey('cloud-project-settings-form'),
                  initialUrl: data.url,
                  initialKey: data.publicKey,
                  configured: data.configured,
                  busy: data.busy,
                  onSave: (url, key) => act(
                    context,
                    app,
                    () => app.configureCloud(url, key),
                    'حُفظ إعداد المشروع. سجّل الدخول للتحقّق منه.',
                  ),
                ),
              if (data.error.isNotEmpty) Notice(data.error, warning: true),
              if (!data.signedIn)
                CloudAuthForm(
                  key: const ValueKey('cloud-auth-form'),
                  busy: data.busy,
                  configured: data.configured,
                  preconfigured: data.preconfigured,
                  onSubmit: (request) => _authenticate(context, request),
                  onSendCode: (mode, email) => act(
                    context,
                    app,
                    () => mode == CloudAuthMode.recovery
                        ? app.sendCloudRecovery(email)
                        : app.resendCloudSignup(email),
                    'راجع بريدك. عرض رمز OTP يتطلب قالب البريد المبيّن في الدليل.',
                  ),
                )
              else ...[
                CloudAccountPanel(
                  email: data.email,
                  friendCode: data.friendCode,
                  busy: data.busy,
                  onSignOut: () => act(
                    context,
                    app,
                    app.signOut,
                    'خرجت من هذا الهاتف. ربط الروبوت بالسحابة يبقى فعالًا.',
                  ),
                ),
                if (!purchaseFlow)
                  CloudRobotPanel(
                    data: data,
                    onBind: () => act(
                      context,
                      app,
                      app.bindCloud,
                      'وصلت إعدادات السحابة للروبوت. ننتظر الآن أول اتصال HTTPS فعلي منه.',
                    ),
                    onUnbind: () async {
                      final yes = await _confirm(
                        context,
                        'فصل الروبوت عن حسابك؟',
                        'ستُلغى صلاحيته لاستقبال رسائلك. يمكنك ربطه مجددًا لاحقًا.',
                      );
                      if (yes && context.mounted)
                        await act(
                          context,
                          app,
                          app.unbindCloud,
                          'أُلغيت صلاحية الروبوت السحابية.',
                        );
                    },
                  ),
                TextButton(
                  onPressed: data.busy
                      ? null
                      : () async {
                          final yes = await _confirm(
                            context,
                            'حذف الحساب نهائيًا؟',
                            'سيُحذف الحساب ورسائله وصداقاته وربط الروبوت. هذا الإجراء لا يمكن التراجع عنه.',
                          );
                          if (yes && context.mounted)
                            await act(
                              context,
                              app,
                              app.deleteAccount,
                              'تم حذف الحساب وبياناته.',
                            );
                        },
                  child: Text(
                    'حذف الحساب وبياناته',
                    style: TextStyle(color: context.vimo.error),
                  ),
                ),
              ],
              const Notice(
                'الروبوت يستقبل رمزًا فقط، وليس نص الرسالة. النص محفوظ في السحابة للأطراف المعنية. الرسائل ليست مشفّرة من طرف لطرف.',
                icon: Icons.privacy_tip_outlined,
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
