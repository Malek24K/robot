import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:vimo/features/session/presentation/manager/app_bloc.dart';
import 'package:vimo/core/presentation/components/pro_components.dart';
import 'package:vimo/core/presentation/widgets.dart';
import 'package:vimo/features/home/presentation/models/home_view_data.dart';
import 'package:vimo/features/home/domain/entities/home_summary.dart';
import 'package:vimo/features/home/presentation/manager/home_cubit.dart';
import 'package:vimo/features/home/presentation/widgets/achievement_panel.dart';
import 'package:vimo/features/home/presentation/widgets/focus_resume_card.dart';
import 'package:vimo/features/home/presentation/widgets/home_hero_card.dart';
import 'package:vimo/features/home/presentation/widgets/home_quick_actions.dart';
import 'package:vimo/features/shop/presentation/widgets/shop_entry_card.dart';

export 'package:vimo/features/home/presentation/widgets/achievement_panel.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({
    super.key,
    required this.app,
    required this.onFocus,
    required this.onMessages,
    required this.onConnect,
  });
  final AppBloc app;
  // Source-compatible callback; the second shortcut opens the Routines tab.
  final VoidCallback onFocus, onMessages, onConnect;

  @override
  Widget build(BuildContext context) => BlocProvider(
    create: (_) => HomeCubit(app.useCases.home),
    child: PageBody(
      children: [
        BlocSelector<HomeCubit, HomeSummary, String>(
          selector: (state) => state.startupError,
          builder: (context, error) => error.isEmpty
              ? const SizedBox.shrink()
              : Notice(error, warning: true),
        ),
        const SectionLabel(
          'يومك، بتركيز أكثر.',
          subtitle: 'فيمو معك في كل خطوة.',
        ),
        Reveal(
          child: BlocSelector<HomeCubit, HomeSummary, HomeHeroData>(
            selector: HomeHeroData.fromSummary,
            builder: (context, data) => HomeHeroCard(
              data: data,
              onFocus: onFocus,
              onConnect: onConnect,
            ),
          ),
        ),
        const SizedBox(height: 20),
        BlocSelector<HomeCubit, HomeSummary, HomeFocusData>(
          selector: HomeFocusData.fromSummary,
          builder: (context, data) =>
              FocusResumeCard(data: data, onTap: onFocus),
        ),
        Reveal(
          delay: 70,
          child: BlocSelector<HomeCubit, HomeSummary, AchievementData>(
            selector: AchievementData.fromSummary,
            builder: (context, data) => AchievementPanel(data: data),
          ),
        ),
        const SizedBox(height: 22),
        const SectionLabel(
          'كل ما تحتاجه، أقرب.',
          subtitle: 'إجراءات سريعة ليوم أكثر تنظيمًا.',
        ),
        Reveal(
          delay: 110,
          child: HomeQuickActions(onFocus: onFocus, onRoutines: onMessages),
        ),
        const SizedBox(height: 18),
        const ShopEntryCard(key: ValueKey('home-shop-entry')),
        const SizedBox(height: 14),
        Reveal(
          delay: 140,
          child: BlocSelector<HomeCubit, HomeSummary, bool>(
            selector: (state) => state.connected,
            builder: (context, connected) => ClayAction(
              title: 'الاتصال والتحديثات',
              subtitle: connected
                  ? 'إدارة الشبكة وتحديث برنامج فيمو.'
                  : 'إعداد واضح، خطوة بخطوة.',
              icon: Icons.settings_input_antenna_outlined,
              onTap: onConnect,
            ),
          ),
        ),
      ],
    ),
  );
}
