import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:vimo/core/domain/entities/robot_models.dart';
import 'package:vimo/core/theme/app_theme.dart';
import 'package:vimo/features/session/presentation/manager/app_bloc.dart';
import 'package:vimo/core/presentation/widgets.dart';
import 'package:vimo/core/presentation/components/pro_components.dart';
import 'package:vimo/features/routines/presentation/manager/routines_cubit.dart';
import 'package:vimo/features/routines/presentation/manager/routines_view_data.dart';
import 'package:vimo/features/routines/presentation/widgets/routine_card.dart';
import 'package:vimo/features/routines/presentation/widgets/routines_summary.dart';
import 'package:vimo/features/routines/presentation/screens/routine_editor.dart';
export 'package:vimo/features/routines/presentation/screens/routine_editor.dart';

class RoutinesScreen extends StatelessWidget {
  const RoutinesScreen({super.key, required this.app});
  final AppBloc app;
  @override
  Widget build(BuildContext context) => BlocProvider(
    create: (_) => RoutinesCubit(),
    child: _RoutinesView(app: app),
  );
}

class _RoutinesView extends StatelessWidget {
  const _RoutinesView({required this.app});
  final AppBloc app;
  Future<void> _edit(BuildContext context, [Routine? initial]) async {
    if (app.busy) return;
    if (initial == null && app.routines.length >= 6) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'يمكنك إضافة 6 مواعيد كحد أقصى. عدّل موعدًا أو احذفه لإضافة موعد جديد.',
          ),
        ),
      );
      return;
    }
    final cubit = context.read<RoutinesCubit>();
    if (!cubit.beginEditing()) return;
    HapticFeedback.lightImpact();
    try {
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        backgroundColor: context.vimo.surface,
        barrierColor: AppColors.black.withValues(alpha: .48),
        constraints: const BoxConstraints(maxWidth: 640),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
        ),
        clipBehavior: Clip.antiAlias,
        sheetAnimationStyle: MediaQuery.disableAnimationsOf(context)
            ? AnimationStyle.noAnimation
            : const AnimationStyle(
                duration: Duration(milliseconds: 420),
                reverseDuration: Duration(milliseconds: 280),
              ),
        builder: (_) => RoutineEditor(app: app, initial: initial),
      );
    } finally {
      cubit.endEditing();
    }
  }

  @override
  Widget build(
    BuildContext context,
  ) => BlocSelector<AppBloc, AppState, RoutinesViewData>(
    bloc: app,
    selector: (state) => RoutinesViewData.fromSession(state.session),
    builder: (context, data) => BlocBuilder<RoutinesCubit, RoutinesViewState>(
      builder: (context, view) {
        final enabled = data.routines.where((r) => r.enabled).length;
        final routines =
            data.routines.where((r) => !view.enabledOnly || r.enabled).toList()
              ..sort((a, b) => a.minute.compareTo(b.minute));
        return PageBody(
          children: [
            const Reveal(
              child: SectionHeading(
                'روتيني',
                subtitle: 'مواعيد صغيرة تصنع يومًا أكثر انتظامًا.',
              ),
            ),
            Reveal(
              delay: 50,
              child: RoutinesSummary(
                enabledCount: enabled,
                total: data.routines.length,
                busy: data.busy,
                sheetOpen: view.sheetOpen,
                onAdd: () => unawaited(_edit(context)),
              ),
            ),
            const SizedBox(height: 20),
            if (data.connected && data.clockReady == false)
              const Notice(
                'ساعة فيمو تحتاج للمزامنة. أرسل الروتين لضبطها وتفعيل المواعيد.',
                warning: true,
              ),
            if (data.dirty)
              const Notice(
                'تعديلاتك محفوظة على الهاتف. أرسلها إلى فيمو لتطبيقها على الروبوت.',
                warning: true,
                icon: Icons.cloud_upload_outlined,
              ),
            if (!data.connected && (data.routines.isNotEmpty || data.dirty))
              const Notice(
                'يمكنك ترتيب مواعيدك الآن، وإرسالها عند اتصال فيمو.',
                icon: Icons.edit_calendar_outlined,
              ),
            if (data.routines.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ChoiceChip(
                      label: Text('كل المواعيد (${data.routines.length})'),
                      selected: !view.enabledOnly,
                      onSelected: (_) =>
                          context.read<RoutinesCubit>().filterEnabled(false),
                      showCheckmark: false,
                    ),
                    ChoiceChip(
                      label: Text('المفعّلة ($enabled)'),
                      selected: view.enabledOnly,
                      onSelected: (_) =>
                          context.read<RoutinesCubit>().filterEnabled(true),
                      showCheckmark: false,
                    ),
                  ],
                ),
              ),
            if (data.routines.isEmpty)
              const Reveal(
                delay: 100,
                child: EmptyState(
                  icon: Icons.event_available_outlined,
                  title: 'ابدأ بموعد واحد',
                  body:
                      'وقت للماء أو استراحة أو بداية يومك. حدّد الساعة والأيام، وسيذكّرك فيمو.',
                ),
              ),
            if (data.routines.isNotEmpty && routines.isEmpty)
              const EmptyState(
                icon: Icons.pause_circle_outline,
                title: 'لا توجد مواعيد مفعّلة',
                body: 'انتقل إلى كل المواعيد وفعّل الموعد الذي يناسبك.',
              ),
            for (var i = 0; i < routines.length; i++)
              Padding(
                key: ValueKey(routines[i].id),
                padding: const EdgeInsets.only(bottom: 14),
                child: Reveal(
                  delay: (i * 45).clamp(0, 180).toInt(),
                  child: RoutineCard(
                    routine: routines[i],
                    enabled: !data.busy,
                    onEdit: () => unawaited(_edit(context, routines[i])),
                    onToggle: (value) => act(
                      context,
                      app,
                      () => app.saveRoutine(routines[i].withEnabled(value)),
                    ),
                  ),
                ),
              ),
            if (data.routines.isNotEmpty || data.dirty) ...[
              const SizedBox(height: 8),
              ProButton(
                label: 'إرسال الروتين إلى فيمو',
                icon: Icons.sync_outlined,
                busy: data.busy,
                onPressed: data.busy || !data.connected
                    ? null
                    : () => act(
                        context,
                        app,
                        app.syncRoutines,
                        'استلم فيمو الروتين الجديد.',
                      ),
              ),
              const SizedBox(height: 10),
              Text(
                data.dirty
                    ? 'لن تتغيّر مواعيد الروبوت حتى تؤكَّد المزامنة.'
                    : 'المواعيد مرتبطة بتوقيت هاتفك عند آخر إرسال.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: context.vimo.muted,
                  height: 1.6,
                  fontSize: 12,
                ),
              ),
            ],
            const SizedBox(height: 20),
          ],
        );
      },
    ),
  );
}
