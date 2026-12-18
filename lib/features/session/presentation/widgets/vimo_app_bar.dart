import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:vimo/core/theme/app_theme.dart';
import 'package:vimo/features/appearance/presentation/manager/appearance_cubit.dart';
import 'package:vimo/features/appearance/presentation/screens/appearance_sheet.dart';
import 'package:vimo/core/presentation/components/brand_mark.dart';
import 'package:vimo/core/presentation/widgets.dart';
import 'package:vimo/features/session/presentation/manager/app_bloc.dart';

class VimoAppBar extends StatelessWidget implements PreferredSizeWidget {
  const VimoAppBar({super.key, required this.onConnect});
  final VoidCallback onConnect;
  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight + 2);
  @override
  Widget build(BuildContext context) =>
      BlocSelector<AppBloc, AppState, ({bool connected, bool busy})>(
        selector: (state) =>
            (connected: state.session.connected, busy: state.session.busy),
        builder: (context, state) {
          final p = context.vimo;
          return AppBar(
            titleSpacing: 22,
            title: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const VimoBrandMark(size: 34),
                const SizedBox(width: 9),
                Flexible(
                  child: Text(
                    'VIMO',
                    maxLines: 1,
                    overflow: TextOverflow.fade,
                    style: TextStyle(
                      color: p.ink,
                      fontWeight: FontWeight.w800,
                      fontSize: 24,
                      letterSpacing: 1.2,
                    ),
                  ),
                ),
              ],
            ),
            actions: [
              StatusPill(online: state.connected, onTap: onConnect),
              const SizedBox(width: 4),
              IconButton(
                key: const Key('appearance-button'),
                tooltip: 'مظهر التطبيق',
                style: IconButton.styleFrom(
                  backgroundColor: p.surfaceAlt.withValues(alpha: .75),
                  side: BorderSide(color: p.line),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(15),
                  ),
                ),
                onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  useSafeArea: true,
                  isScrollControlled: true,
                  showDragHandle: true,
                  builder: (_) =>
                      AppearanceSheet(cubit: context.read<AppearanceCubit>()),
                ),
                icon: Icon(
                  p.isDark
                      ? Icons.dark_mode_outlined
                      : Icons.light_mode_outlined,
                  size: 22,
                ),
              ),
              const SizedBox(width: 8),
            ],
            bottom: PreferredSize(
              preferredSize: const Size.fromHeight(2),
              child: state.busy
                  ? const LinearProgressIndicator(minHeight: 2)
                  : const SizedBox(height: 2),
            ),
          );
        },
      );
}
