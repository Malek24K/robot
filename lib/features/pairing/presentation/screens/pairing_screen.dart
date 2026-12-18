import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:vimo/core/theme/app_theme.dart';
import 'package:vimo/features/connection/domain/repositories/connection_repository.dart';
import 'package:vimo/features/pairing/domain/repositories/pairing_repository.dart';
import 'package:vimo/features/pairing/domain/usecases/pairing_usecases.dart';
import 'package:vimo/features/session/presentation/manager/app_bloc.dart';
import 'package:vimo/core/presentation/components/pro_components.dart';
import 'package:vimo/features/pairing/presentation/widgets/setup_network_list.dart';
import 'package:vimo/core/presentation/widgets.dart';
import 'package:vimo/features/pairing/presentation/manager/pairing_cubit.dart';
import 'package:vimo/features/pairing/presentation/widgets/pairing_instruction.dart';
import 'package:vimo/features/pairing/presentation/widgets/pairing_step_progress.dart';

class PairingScreen extends StatefulWidget {
  const PairingScreen({super.key, required this.app, this.cubit});
  final AppBloc app;
  final PairingCubit? cubit;
  @override
  State<PairingScreen> createState() => _PairingScreenState();
}

class _PairingScreenState extends State<PairingScreen>
    with WidgetsBindingObserver {
  late final PairingCubit _cubit;
  final _pin = TextEditingController();
  final _ssid = TextEditingController();
  final _password = TextEditingController();
  bool _obscure = true;

  @override
  void initState() {
    super.initState();
    _cubit =
        widget.cubit ??
        PairingCubit(
          PairingUseCases(
            context.read<PairingRepositoryFactory>()(),
            context.read<ConnectionRepository>(),
          ),
        );
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_cubit.resume());
  }

  Future<bool?> _authenticate() {
    FocusScope.of(context).unfocus();
    return _cubit.authenticate(_pin.text);
  }

  Future<bool?> _join({bool keepNetwork = false}) {
    FocusScope.of(context).unfocus();
    return _cubit.join(_ssid.text, _password.text, keepNetwork: keepNetwork);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (widget.cubit == null) unawaited(_cubit.close());
    _pin.dispose();
    _ssid.dispose();
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(
    BuildContext context,
  ) => BlocConsumer<PairingCubit, PairingState>(
    bloc: _cubit,
    listenWhen: (before, after) => !before.saved && after.saved,
    listener: (context, state) {
      _password.clear();
      _pin.clear();
    },
    builder: (context, state) {
      final reduced = MediaQuery.disableAnimationsOf(context);
      return PopScope(
        canPop: !state.locked,
        child: Scaffold(
          appBar: AppBar(title: const Text('ربط فيمو')),
          body: SafeArea(
            top: false,
            child: Column(
              children: [
                PairingStepProgress(step: state.step, ready: state.ready),
                Expanded(
                  child: AnimatedSwitcher(
                    duration: reduced
                        ? Duration.zero
                        : const Duration(milliseconds: 300),
                    transitionBuilder: (child, animation) => FadeTransition(
                      opacity: animation,
                      child: SlideTransition(
                        position:
                            Tween<Offset>(
                              begin: const Offset(0, .035),
                              end: Offset.zero,
                            ).animate(
                              CurvedAnimation(
                                parent: animation,
                                curve: Curves.easeOutCubic,
                              ),
                            ),
                        child: child,
                      ),
                    ),
                    child: PageBody(
                      key: PageStorageKey(
                        'pairing-${state.step}-${state.ready}',
                      ),
                      children: [
                        if (state.link.error.isNotEmpty &&
                            !state.saved &&
                            state.link.error != state.error)
                          Notice(state.link.error, warning: true),
                        if (state.error.isNotEmpty)
                          Notice(state.error, warning: true),
                        if (state.locked)
                          const Padding(
                            padding: EdgeInsets.only(bottom: 16),
                            child: LinearProgressIndicator(minHeight: 3),
                          ),
                        _stage(context, state),
                        if (state.checkpoint && !state.saved) ...[
                          const SizedBox(height: 16),
                          ProSurface(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const Text(
                                  'اختفت شبكة فيمو بعد الإرسال؟',
                                  style: TextStyle(fontWeight: FontWeight.w700),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  'قد يكون فيمو اتصل بالبيت. أعد هاتفك إلى شبكة البيت ثم جرّب استعادة الربط.',
                                  style: TextStyle(
                                    color: context.vimo.muted,
                                    height: 1.7,
                                  ),
                                ),
                                const SizedBox(height: 14),
                                ProButton(
                                  label: 'استعادة الربط',
                                  icon: Icons.restore_outlined,
                                  secondary: true,
                                  onPressed: state.locked
                                      ? null
                                      : () => _cubit.retry(recover: true),
                                ),
                                TextButton(
                                  onPressed: state.locked
                                      ? null
                                      : _cubit.settings,
                                  child: const Text('فتح إعدادات Wi-Fi'),
                                ),
                              ],
                            ),
                          ),
                        ],
                        if (!state.saved && state.step > 1)
                          Padding(
                            padding: const EdgeInsets.only(top: 14),
                            child: TextButton.icon(
                              onPressed: state.locked
                                  ? null
                                  : () => _cubit.connect(),
                              icon: const Icon(
                                Icons.refresh_outlined,
                                size: 18,
                              ),
                              label: const Text('إعادة اختيار شبكة فيمو'),
                            ),
                          ),
                        const SizedBox(height: 16),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );

  Widget _stage(BuildContext context, PairingState state) {
    final p = context.vimo;
    final locked = state.locked;
    switch (state.step) {
      case 0:
        return ProSurface(
          accent: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: RobotAvatar(
                  height: 154,
                  personality: widget.app.profile.personality,
                ),
              ),
              const SectionLabel(
                'نجهّز فيمو، خطوة بخطوة',
                subtitle: 'ضع فيمو قريبًا من الهاتف والراوتر قبل البدء.',
              ),
              const PairingInstruction(
                1,
                'شغّل الروبوت',
                'وصّل فيمو بالطاقة وانتظر ظهور وجهه أو شاشة الإعداد.',
              ),
              const PairingInstruction(
                2,
                'فعّل Wi-Fi في هاتفك',
                'تحتاج شبكة بيت بتردد 2.4 GHz وكلمة سرّها.',
              ),
              const PairingInstruction(
                3,
                'جهّز شاشة الإعداد',
                'في التشغيل الأول بلا شبكة محفوظة، تظهر شبكة VIMO-SETUP تلقائيًا.',
              ),
              ExpansionTile(
                key: const PageStorageKey('pairing-setup-help'),
                tilePadding: EdgeInsets.zero,
                childrenPadding: const EdgeInsets.only(bottom: 14),
                title: Text(
                  'لا تظهر شاشة الإعداد؟',
                  style: TextStyle(
                    color: p.primaryBright,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                children: [
                  Text(
                    'خارج جلسة التركيز، اضغط زر الروبوت والمس الرأس معًا لمدة 6 ثوانٍ، ثم اتركهما. نافذة الإعداد متاحة لمدة 5 دقائق.',
                    style: TextStyle(color: p.muted, height: 1.8),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              ProButton(
                label: 'فيمو جاهز — نكمل',
                icon: Icons.arrow_back_rounded,
                onPressed: locked ? null : _cubit.prepare,
              ),
            ],
          ),
        );
      case 1:
        return ProSurface(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Align(
                alignment: AlignmentDirectional.centerStart,
                child: IconBadge(Icons.wifi_outlined, size: 58),
              ),
              const SizedBox(height: 20),
              const SectionLabel(
                'اتصل بشبكة فيمو',
                subtitle: 'سنصل الهاتف بالروبوت مؤقتًا لإكمال الإعداد.',
              ),
              const PairingInstruction(
                1,
                'اختر شبكة VIMO-SETUP',
                'طابق اسم الشبكة مع الاسم الظاهر على شاشة الروبوت.',
              ),
              const PairingInstruction(
                2,
                'ابقَ متصلًا',
                'الشبكة مؤقتة ولا توفر إنترنت. إذا سأل الهاتف، اختر البقاء متصلًا.',
              ),
              const PairingInstruction(
                3,
                'ارجع إلى التطبيق',
                'سنفحص الاتصال وننقلك تلقائيًا إلى رمز الشاشة.',
              ),
              const SizedBox(height: 16),
              ProButton(
                label: 'اختيار شبكة فيمو',
                icon: Icons.wifi_find_outlined,
                busy: locked,
                onPressed: locked ? null : () => _cubit.connect(),
              ),
              const SizedBox(height: 10),
              ProButton(
                label: 'أنا متصل بشبكة فيمو',
                icon: Icons.check_rounded,
                secondary: true,
                onPressed: locked ? null : () => _cubit.connect(manual: true),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: locked ? null : _cubit.settings,
                child: const Text('فتح إعدادات Wi-Fi يدويًا'),
              ),
              Text(
                'على iPhone: اختر الشبكة من الإعدادات ← Wi-Fi، ثم ارجع واضغط «أنا متصل بشبكة فيمو».',
                style: TextStyle(color: p.muted, height: 1.7, fontSize: 12),
              ),
            ],
          ),
        );
      case 2:
        return ProSurface(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Align(
                alignment: AlignmentDirectional.centerStart,
                child: IconBadge(Icons.lock_outline, size: 58),
              ),
              const SizedBox(height: 20),
              const SectionLabel(
                'رمز شاشة فيمو',
                subtitle:
                    'اكتب الأرقام الثمانية الظاهرة على الروبوت لتأكيد أنه جهازك.',
              ),
              TextField(
                key: const ValueKey('pairing-pin'),
                controller: _pin,
                enabled: !locked,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.done,
                textAlign: TextAlign.center,
                textDirection: TextDirection.ltr,
                maxLength: 8,
                autocorrect: false,
                enableSuggestions: false,
                style: const TextStyle(
                  fontSize: 27,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 5,
                ),
                inputFormatters: [
                  DigitsOnlyFormatter(),
                  LengthLimitingTextInputFormatter(8),
                ],
                onChanged: (_) {
                  _cubit.clearPinError();
                },
                decoration: InputDecoration(
                  labelText: 'رمز الروبوت',
                  hintText: '00000000',
                  counterText: '',
                  errorText: state.pinError.isEmpty ? null : state.pinError,
                ),
                onSubmitted: (_) {
                  if (!locked) unawaited(_authenticate());
                },
              ),
              const SizedBox(height: 18),
              const Notice(
                'هذا رمز شاشة الروبوت، وليس كلمة سر شبكة البيت. بعد التحقق تُرسل بيانات الإعداد داخل جلسة مشفّرة.',
                icon: Icons.shield_outlined,
              ),
              ProButton(
                label: 'تأكيد الرمز',
                icon: Icons.verified_user_outlined,
                busy: locked,
                onPressed: locked ? null : _authenticate,
              ),
            ],
          ),
        );
      case 3:
        return ProSurface(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Align(
                alignment: AlignmentDirectional.centerStart,
                child: IconBadge(Icons.router_outlined, size: 58),
              ),
              const SizedBox(height: 20),
              const SectionLabel(
                'اختر شبكة البيت',
                subtitle: 'فيمو يعمل على Wi-Fi بتردد 2.4 GHz.',
              ),
              SetupNetworkList(
                networks: state.link.networks,
                selectedSsid: _ssid.text,
                busy: locked,
                onSelected: (network) => setState(() {
                  _ssid.text = network.ssid;
                  _password.clear();
                  _cubit.clearSsidError();
                }),
                onRefresh: () => unawaited(_cubit.refreshNetworks()),
              ),
              const SizedBox(height: 8),
              TextField(
                key: const ValueKey('pairing-ssid'),
                controller: _ssid,
                enabled: !locked,
                textDirection: TextDirection.ltr,
                autocorrect: false,
                enableSuggestions: false,
                textInputAction: TextInputAction.next,
                onChanged: (_) => _cubit.clearSsidError(),
                decoration: InputDecoration(
                  labelText: 'اسم شبكة البيت',
                  helperText: 'يمكن كتابة اسم الشبكة المخفية أيضًا.',
                  errorText: state.ssidError.isEmpty ? null : state.ssidError,
                  prefixIcon: const Icon(Icons.wifi_outlined),
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                key: const ValueKey('pairing-password'),
                controller: _password,
                enabled: !locked,
                obscureText: _obscure,
                autocorrect: false,
                enableSuggestions: false,
                textDirection: TextDirection.ltr,
                textInputAction: TextInputAction.done,
                decoration: InputDecoration(
                  labelText: 'كلمة سر الشبكة',
                  helperText: 'اتركها فارغة فقط إذا كانت الشبكة مفتوحة.',
                  prefixIcon: const Icon(Icons.lock_outline),
                  suffixIcon: IconButton(
                    tooltip: _obscure ? 'إظهار كلمة السر' : 'إخفاء كلمة السر',
                    onPressed: locked
                        ? null
                        : () => setState(() => _obscure = !_obscure),
                    icon: Icon(
                      _obscure
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 24),
              ProButton(
                label: 'ربط فيمو بشبكة البيت',
                icon: Icons.link_outlined,
                busy: locked,
                onPressed: locked ? null : () => _join(),
              ),
              if (state.link.connectedIp.isNotEmpty)
                TextButton(
                  onPressed: locked ? null : () => _join(keepNetwork: true),
                  child: const Text('استخدام شبكة فيمو المحفوظة حاليًا'),
                ),
            ],
          ),
        );
      default:
        return ProSurface(
          accent: state.ready,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 350),
                  transitionBuilder: (child, animation) => ScaleTransition(
                    scale: animation,
                    child: FadeTransition(opacity: animation, child: child),
                  ),
                  child: IconBadge(
                    state.ready
                        ? Icons.check_circle_outline
                        : Icons.devices_outlined,
                    key: ValueKey(state.ready),
                    size: 76,
                    color: state.ready ? p.success : p.primaryBright,
                  ),
                ),
              ),
              const SizedBox(height: 26),
              SectionLabel(
                state.ready ? 'فيمو جاهز معك' : 'بقيت خطوة واحدة',
                subtitle: state.ready
                    ? 'تأكدنا من اتصال فيمو على شبكة البيت. يمكنك الآن استخدام التطبيق.'
                    : 'حُفظ ربط الروبوت. نتحقق الآن من وصول هاتفك إليه عبر شبكة البيت.',
              ),
              if (!state.ready) ...[
                const PairingInstruction(
                  1,
                  'أعد الهاتف إلى شبكة البيت',
                  'بعد انتهاء الإعداد تنطفئ شبكة فيمو المؤقتة. اختر نفس الشبكة التي أدخلتها للروبوت.',
                ),
                const PairingInstruction(
                  2,
                  'تحقّق من الاتصال',
                  'انتظر قليلًا ثم اضغط الزر أدناه. لن نعرض اكتمال الربط إلا بعد استجابة فيمو.',
                ),
                const SizedBox(height: 16),
                ProButton(
                  label: 'التحقق من الاتصال',
                  icon: Icons.wifi_find_outlined,
                  busy: locked,
                  onPressed: locked ? null : () => _cubit.retry(),
                ),
                const SizedBox(height: 10),
                ProButton(
                  label: 'إعدادات Wi-Fi للهاتف',
                  icon: Icons.settings_outlined,
                  secondary: true,
                  onPressed: locked ? null : _cubit.settings,
                ),
              ] else ...[
                Center(
                  child: RobotAvatar(
                    height: 168,
                    personality: widget.app.profile.personality,
                  ),
                ),
                const SizedBox(height: 12),
                ProButton(
                  label: 'ابدأ مع فيمو',
                  icon: Icons.arrow_back_rounded,
                  onPressed: () async {
                    Navigator.of(context).pop();
                    return null;
                  },
                ),
              ],
            ],
          ),
        );
    }
  }
}
