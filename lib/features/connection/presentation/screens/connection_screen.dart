import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:vimo/core/theme/app_theme.dart';
import 'package:vimo/features/session/presentation/manager/app_bloc.dart';
import 'package:vimo/core/presentation/components/pro_components.dart';
import 'package:vimo/core/presentation/widgets.dart';
import 'package:vimo/features/firmware/presentation/screens/firmware_screen.dart';
import 'package:vimo/features/pairing/presentation/screens/pairing_screen.dart';
import 'package:vimo/features/connection/presentation/manager/connection_cubit.dart';
import 'package:vimo/features/connection/presentation/widgets/legacy_connection_form.dart';
import 'package:vimo/features/connection/presentation/widgets/connection_hint_chip.dart';

class ConnectionScreen extends StatefulWidget {
  const ConnectionScreen({super.key, required this.app, this.cubit});
  final AppBloc app;
  final ConnectionCubit? cubit;
  @override
  State<ConnectionScreen> createState() => _ConnectionScreenState();
}

class _ConnectionScreenState extends State<ConnectionScreen> {
  late final ConnectionCubit _cubit;
  @override
  void initState() {
    super.initState();
    _cubit = widget.cubit ?? ConnectionCubit(widget.app.useCases.connection);
  }

  @override
  void dispose() {
    if (widget.cubit == null) unawaited(_cubit.close());
    super.dispose();
  }

  Future<bool?> _pair() async {
    final ready = await _cubit.preparePairing();
    if (ready != true || !mounted) return ready;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => PairingScreen(app: widget.app)),
    );
    return null;
  }

  Future<void> _forget() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('نسيان فيمو؟'),
        content: const Text(
          'يُحذف الربط من هذا الهاتف. تبقى إعدادات الروبوت محفوظة.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('نسيان الروبوت'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) await _cubit.forget();
  }

  static bool _changed(AppState a, AppState b) {
    final x = a.session, y = b.session;
    return x.connected != y.connected ||
        x.busy != y.busy ||
        x.robotConfigured != y.robotConfigured ||
        x.pairedByPhone != y.pairedByPhone ||
        x.hasPendingPairing != y.hasPendingPairing ||
        x.connectionError != y.connectionError ||
        x.host != y.host ||
        x.snapshot?.firmware != y.snapshot?.firmware ||
        x.snapshot?.displayReady != y.snapshot?.displayReady;
  }

  @override
  Widget build(
    BuildContext context,
  ) => BlocConsumer<ConnectionCubit, ConnectionFlowState>(
    bloc: _cubit,
    listenWhen: (before, after) => before.revision != after.revision,
    listener: (context, state) {
      final text = state.error.isNotEmpty ? state.error : state.message;
      if (text.isNotEmpty)
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(text)));
    },
    builder: (context, connection) => BlocBuilder<AppBloc, AppState>(
      bloc: widget.app,
      buildWhen: _changed,
      builder: (context, appState) {
        final c = appState.session;
        final p = context.vimo;
        final locked = c.busy || connection.working;
        return Scaffold(
          appBar: AppBar(title: const Text('الاتصال والتحديثات')),
          body: SafeArea(
            top: false,
            child: PageBody(
              key: const PageStorageKey('connection'),
              children: [
                Reveal(
                  child: ProSurface(
                    accent: true,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            IconBadge(
                              c.connected
                                  ? Icons.wifi_outlined
                                  : Icons.link_outlined,
                              size: 60,
                            ),
                            const Spacer(),
                            StatusPill(online: c.connected),
                          ],
                        ),
                        const SizedBox(height: 24),
                        Text(
                          c.connected ? 'فيمو متصل معك' : 'نربط فيمو بعالمك',
                          style: const TextStyle(
                            fontSize: 25,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          c.connected
                              ? 'هاتفك وفيمو على شبكة البيت. يمكنك تغيير الشبكة أو إدارة التحديثات من هنا.'
                              : 'سنرشدك من تشغيل الروبوت حتى التأكد من اتصاله بشبكة البيت، خطوة بخطوة.',
                          style: TextStyle(color: p.muted, height: 1.8),
                        ),
                        const SizedBox(height: 23),
                        Wrap(
                          spacing: 9,
                          runSpacing: 9,
                          children: [
                            ConnectionHintChip(
                              Icons.wifi_outlined,
                              'Wi-Fi 2.4 GHz',
                            ),
                            ConnectionHintChip(
                              Icons.lock_outline,
                              'رمز من شاشة فيمو',
                            ),
                          ],
                        ),
                        const SizedBox(height: 24),
                        ProButton(
                          label: c.connected
                              ? 'تغيير الشبكة أو إعادة الربط'
                              : 'ابدأ خطوات الربط',
                          icon: Icons.arrow_back_rounded,
                          busy: locked,
                          onPressed: locked ? null : _pair,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                if (!c.connected && c.connectionError.isNotEmpty)
                  Notice(c.connectionError, warning: true),
                if (c.pairedByPhone && !c.connected) ...[
                  ProSurface(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const SectionLabel(
                          'فيمو محفوظ على هاتفك',
                          subtitle:
                              'تأكد أن الهاتف والروبوت على نفس شبكة البيت.',
                        ),
                        ProButton(
                          label: 'إعادة الاتصال بفيمو',
                          icon: Icons.refresh_outlined,
                          secondary: true,
                          onPressed: locked ? null : _cubit.reconnect,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                if (c.hasPendingPairing) ...[
                  ProSurface(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const SectionLabel(
                          'نكمل من حيث توقفت',
                          subtitle:
                              'هناك محاولة ربط محفوظة. اختر شبكة البيت في الهاتف ثم استعد الاتصال.',
                        ),
                        ProButton(
                          label: 'استعادة محاولة الربط',
                          icon: Icons.restore_outlined,
                          secondary: true,
                          onPressed: locked ? null : _cubit.recover,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                const SectionLabel('برنامج الروبوت'),
                PressableTile(
                  onTap: !c.robotConfigured || locked
                      ? null
                      : () => Navigator.of(context).push<void>(
                          MaterialPageRoute(
                            builder: (_) => const FirmwareScreen(),
                          ),
                        ),
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Row(
                      children: [
                        const IconBadge(
                          Icons.system_update_alt_outlined,
                          size: 48,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'تحديث فيمو',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 16,
                                ),
                              ),
                              const SizedBox(height: 5),
                              Text(
                                c.robotConfigured
                                    ? 'تحقّق من التحديثات أو اختر ملف التحديث اليدوي.'
                                    : 'اربط الروبوت أولًا لعرض خيارات التحديث.',
                                style: TextStyle(
                                  color: p.muted,
                                  fontSize: 12,
                                  height: 1.7,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 5),
                        Icon(
                          Icons.chevron_left_rounded,
                          size: 22,
                          color: c.robotConfigured ? p.primaryBright : p.muted,
                        ),
                      ],
                    ),
                  ),
                ),
                if (c.connected &&
                    c.snapshot != null &&
                    c.snapshot!.firmware.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 11),
                    child: Text(
                      'نسخة الروبوت الحالية: ${c.snapshot!.firmware}',
                      style: TextStyle(color: p.muted, fontSize: 12),
                    ),
                  ),
                if (c.connected && !c.snapshot!.displayReady) ...[
                  const SizedBox(height: 16),
                  const Notice(
                    'لم تُكتشف شاشة الروبوت. راجع توصيل الشاشة وعنوانها في Config.h.',
                    warning: true,
                  ),
                ],
                const SizedBox(height: 24),
                ProSurface(
                  child: Theme(
                    data: Theme.of(
                      context,
                    ).copyWith(dividerColor: AppColors.transparent),
                    child: ExpansionTile(
                      key: const ValueKey('legacy-connection-expansion'),
                      maintainState: true,
                      tilePadding: EdgeInsets.zero,
                      childrenPadding: const EdgeInsets.only(top: 12),
                      leading: const Icon(Icons.tune_outlined, size: 22),
                      title: const Text(
                        'خيارات متقدمة',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      subtitle: Text(
                        'اتصال يدوي للنسخ القديمة',
                        style: TextStyle(color: p.muted, fontSize: 12),
                      ),
                      children: [
                        LegacyConnectionForm(
                          key: const ValueKey('legacy-form'),
                          initialHost: c.host,
                          busy: locked,
                          onConnect: _cubit.connect,
                        ),
                      ],
                    ),
                  ),
                ),
                if (c.robotConfigured || c.hasPendingPairing)
                  Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: TextButton.icon(
                      style: TextButton.styleFrom(foregroundColor: p.error),
                      onPressed: locked ? null : _forget,
                      icon: const Icon(Icons.link_off_outlined, size: 19),
                      label: const Text('نسيان الروبوت على هذا الهاتف'),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    ),
  );
}
