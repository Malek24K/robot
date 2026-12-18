import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:vimo/core/presentation/components/pro_components.dart';
import 'package:vimo/core/presentation/widgets.dart';
import 'package:vimo/core/theme/app_theme.dart';
import '../manager/parents_cubit.dart';
import '../widgets/parents_access_forms.dart';
import '../widgets/parents_form_pair.dart';
import '../widgets/parents_overview_card.dart';
import '../widgets/parents_pin_sheet.dart';
import '../widgets/parents_settings_form.dart';
import '../widgets/parents_unavailable_card.dart';

/// The route provides and closes ParentsCubit. This screen owns only form and
/// navigation state; credentials never enter presentation state or storage.
class ParentsScreen extends StatefulWidget {
  const ParentsScreen({super.key, this.onConnect});
  final VoidCallback? onConnect;

  @override
  State<ParentsScreen> createState() => _ParentsScreenState();
}

class _ParentsScreenState extends State<ParentsScreen>
    with WidgetsBindingObserver {
  late final ParentsCubit _cubit;
  final _login = GlobalKey<ParentsLoginFormState>();
  final _enrollment = GlobalKey<ParentsEnrollmentFormState>();
  var _settings = GlobalKey<ParentsSettingsFormState>();
  int _settingsRevision = -1;
  bool _hasDraft = false, _allowPop = false, _handlingBack = false;
  bool _backgroundLocked = false;

  @override
  void initState() {
    super.initState();
    _cubit = context.read<ParentsCubit>();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _backgroundLocked = false;
    if ((state == AppLifecycleState.paused ||
            state == AppLifecycleState.detached) &&
        !_backgroundLocked) {
      _backgroundLocked = true;
      _clearForms();
      if (const [
        ParentsPhase.ready,
        ParentsPhase.login,
        ParentsPhase.enrollment,
      ].contains(_cubit.state.phase)) {
        unawaited(_cubit.lock());
      }
    }
  }

  void _clearForms() {
    _login.currentState?.clearSensitive();
    _enrollment.currentState?.clearSensitive();
    _settings.currentState?.clearSensitive();
    if (mounted) setState(() => _hasDraft = false);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<bool> _discardIfNeeded() async {
    if (!_hasDraft) return true;
    return await showDialog<bool>(
          context: context,
          builder: (dialog) => AlertDialog(
            title: const Text('لديك تعديلات غير محفوظة'),
            content: const Text(
              'ستفقد التعديلات التي لم تحفظها على فيمو إذا تابعت.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialog, false),
                child: const Text('متابعة التعديل'),
              ),
              FilledButton(
                key: const ValueKey('parents-discard-draft'),
                onPressed: () => Navigator.pop(dialog, true),
                child: const Text('تجاهل التعديلات والمتابعة'),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<void> _handleBack() async {
    if (_handlingBack) return;
    _handlingBack = true;
    final leave = await _discardIfNeeded();
    if (mounted && leave) {
      setState(() => _allowPop = true);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.of(context).pop();
      });
    }
    _handlingBack = false;
  }

  Future<bool?> _withDraftCheck(Future<bool?> Function() action) async {
    if (!await _discardIfNeeded() || !mounted) return null;
    return action();
  }

  Future<void> _refresh() async {
    if (_cubit.state.phase == ParentsPhase.ready) {
      await _withDraftCheck(_cubit.refresh);
    } else {
      await _cubit.load();
    }
  }

  Future<bool?> _lock() async {
    if (!await _discardIfNeeded() || !mounted) return null;
    _clearForms();
    await _cubit.lock();
    return null;
  }

  Future<bool?> _changePin() async {
    if (!await _discardIfNeeded() || !mounted) return null;
    await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: context.vimo.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      clipBehavior: Clip.antiAlias,
      builder: (_) => ParentsPinSheet(cubit: _cubit),
    );
    return null;
  }

  List<Widget> _content(ParentsState state) {
    switch (state.phase) {
      case ParentsPhase.loading:
        return [
          ProSurface(
            child: Column(
              children: [
                const SizedBox(height: 18),
                CircularProgressIndicator(color: context.vimo.primaryBright),
                const SizedBox(height: 20),
                const Text(
                  'جارٍ فتح لوحة الأهل من فيمو…',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 18),
              ],
            ),
          ),
        ];
      case ParentsPhase.login:
        return [
          ParentsLoginForm(
            key: _login,
            busy: state.busy,
            blocked: state.cooldownSeconds > 0,
            onSubmit: _cubit.login,
          ),
        ];
      case ParentsPhase.enrollment:
        return [
          ParentsEnrollmentForm(
            key: _enrollment,
            parentWindow: state.status?.parentWindow == true,
            busy: state.busy,
            blocked: state.cooldownSeconds > 0,
            onCheck: _cubit.load,
            onSubmit: _cubit.enroll,
          ),
        ];
      case ParentsPhase.unsupported:
        return [
          ParentsUnavailableCard(
            key: const ValueKey('parents-unsupported'),
            title: 'تحديث فيمو مطلوب',
            description:
                'النسخة الموجودة على فيمو لا توفر لوحة KIDS. ثبّت تحديث VIMO 1.8.1، ثم أعد الفحص.',
            icon: Icons.system_update_outlined,
            onConnect: widget.onConnect,
            onRetry: _cubit.load,
          ),
        ];
      case ParentsPhase.disconnected:
        return [
          ParentsUnavailableCard(
            key: const ValueKey('parents-disconnected'),
            title: 'وصّل فيمو أولًا',
            description:
                'الهاتف وفيمو يحتاجان إلى شبكة البيت نفسها. أعد الاتصال بالروبوت، ثم افحص لوحة الأهل.',
            icon: Icons.wifi_off_outlined,
            connectLabel: 'فتح الاتصال',
            onConnect: widget.onConnect,
            onRetry: _cubit.load,
          ),
        ];
      case ParentsPhase.failure:
        return [
          ParentsUnavailableCard(
            title: 'تعذّر فتح لوحة الأهل',
            description: 'راجع اتصال فيمو ثم أعد الفحص.',
            icon: Icons.info_outline,
            onRetry: _cubit.load,
          ),
        ];
      case ParentsPhase.ready:
        final snapshot = state.snapshot;
        if (snapshot == null) return [const Notice('أعد فحص حالة فيمو.')];
        return [
          ParentsOverviewCard(
            snapshot: snapshot,
            busy: state.busy || state.cooldownSeconds > 0,
            onActive: (active) =>
                _withDraftCheck(() => _cubit.setActive(active)),
            onClock: () => _withDraftCheck(_cubit.syncClock),
          ),
          const SizedBox(height: 24),
          ParentsSettingsForm(
            key: _settings,
            settings: snapshot.settings,
            passiveBuzzer: snapshot.passiveBuzzer,
            breakDurationSeconds: snapshot.breakDurationSeconds,
            busy: state.busy || state.cooldownSeconds > 0,
            onSave: _cubit.save,
            onDirtyChanged: (dirty) {
              if (mounted) setState(() => _hasDraft = dirty);
            },
          ),
          const SizedBox(height: 24),
          ProSurface(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SectionLabel(
                  'خصوصية لوحة الأهل',
                  subtitle:
                      'قفل اللوحة يطلب الرمز مجددًا. وضع الطفل على الروبوت يبقى كما هو.',
                ),
                ParentsFormPair(
                  first: ProButton(
                    key: const ValueKey('parents-change-pin'),
                    label: 'تغيير رمز الأهل',
                    icon: Icons.password_outlined,
                    secondary: true,
                    onPressed: state.busy || state.cooldownSeconds > 0
                        ? null
                        : _changePin,
                  ),
                  second: ProButton(
                    key: const ValueKey('parents-lock'),
                    label: 'قفل لوحة الأهل',
                    icon: Icons.lock_outline,
                    secondary: true,
                    onPressed: _lock,
                  ),
                ),
              ],
            ),
          ),
        ];
    }
  }

  @override
  Widget build(BuildContext context) =>
      BlocConsumer<ParentsCubit, ParentsState>(
        bloc: _cubit,
        listenWhen: (before, after) =>
            before.feedbackRevision != after.feedbackRevision,
        listener: (context, state) {
          if (state.phase != ParentsPhase.ready && _hasDraft) {
            setState(() => _hasDraft = false);
          }
          if (state.message.isNotEmpty) {
            ScaffoldMessenger.of(
              context,
            ).showSnackBar(SnackBar(content: Text(state.message)));
          }
        },
        builder: (context, state) {
          if (_settingsRevision != state.settingsRevision) {
            _settingsRevision = state.settingsRevision;
            _settings = GlobalKey<ParentsSettingsFormState>();
            _hasDraft = false;
          }
          return PopScope(
            canPop: !_hasDraft || _allowPop,
            onPopInvokedWithResult: (didPop, _) {
              if (!didPop) unawaited(_handleBack());
            },
            child: Scaffold(
              appBar: AppBar(
                title: const Text('لوحة الأهل'),
                actions: [
                  IconButton(
                    key: const ValueKey('parents-refresh'),
                    tooltip: 'تحديث حالة فيمو',
                    onPressed: state.busy || state.cooldownSeconds > 0
                        ? null
                        : _refresh,
                    icon: const Icon(Icons.refresh_outlined),
                  ),
                  if (state.phase == ParentsPhase.ready)
                    IconButton(
                      tooltip: 'قفل لوحة الأهل',
                      onPressed: _lock,
                      icon: const Icon(Icons.lock_outline),
                    ),
                  const SizedBox(width: 6),
                ],
              ),
              body: SafeArea(
                child: PageBody(
                  children: [
                    const SectionLabel(
                      'وقت اللعب، بإشرافك.',
                      subtitle: 'إدارة ملف الطفل ووقته وراحته على فيمو.',
                    ),
                    if (state.error.isNotEmpty)
                      Semantics(
                        liveRegion: true,
                        child: Notice(
                          state.error,
                          key: const ValueKey('parents-error'),
                          warning: true,
                        ),
                      ),
                    if (state.cooldownSeconds > 0)
                      Notice(
                        'انتظر ' +
                            state.cooldownSeconds.toString() +
                            ' ثانية قبل المحاولة التالية.',
                        key: const ValueKey('parents-cooldown'),
                        icon: Icons.hourglass_empty_outlined,
                      ),
                    ..._content(state),
                  ],
                ),
              ),
            ),
          );
        },
      );
}
