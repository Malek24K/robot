import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:vimo/core/theme/app_theme.dart';
import 'package:vimo/features/appearance/presentation/manager/appearance_cubit.dart';
import 'package:vimo/features/connection/presentation/screens/connection_screen.dart';
import 'package:vimo/features/focus/presentation/screens/focus_screen.dart';
import 'package:vimo/features/home/presentation/screens/home_screen.dart';
import 'package:vimo/features/robot/presentation/screens/robot_screen.dart';
import 'package:vimo/features/routines/presentation/screens/routines_screen.dart';
import 'package:vimo/features/session/presentation/manager/app_bloc.dart';
import 'package:vimo/features/session/presentation/manager/navigation_cubit.dart';
import 'package:vimo/features/session/presentation/widgets/vimo_app_bar.dart';
import 'package:vimo/features/session/presentation/widgets/vimo_navigation.dart';

/// Dependencies are supplied by bootstrap.dart. Presentation creates no
/// storage, HTTP clients or concrete platform-service implementations.
class VimoApp extends StatefulWidget {
  const VimoApp({super.key});
  @override
  State<VimoApp> createState() => _VimoAppState();
}

class _VimoAppState extends State<VimoApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) =>
      context.read<AppBloc>().setForeground(state == AppLifecycleState.resumed);
  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      BlocSelector<AppearanceCubit, AppearanceState, ThemeMode>(
        selector: (state) => state.themeMode,
        builder: (_, mode) => MaterialApp(
          title: 'VIMO',
          debugShowCheckedModeBanner: false,
          theme: vimoTheme(),
          darkTheme: vimoTheme(Brightness.dark),
          themeMode: mode,
          themeAnimationDuration: const Duration(milliseconds: 260),
          themeAnimationCurve: Curves.easeOutCubic,
          locale: const Locale('ar'),
          supportedLocales: const [Locale('ar'), Locale('en')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: BlocSelector<AppBloc, AppState, bool>(
            selector: (state) => state.session.loading,
            builder: (_, loading) => loading
                ? const Scaffold(
                    body: Center(child: CircularProgressIndicator()),
                  )
                : const VimoShell(),
          ),
        ),
      );
}

class VimoShell extends StatefulWidget {
  const VimoShell({super.key});
  @override
  State<VimoShell> createState() => _VimoShellState();
}

class _VimoShellState extends State<VimoShell> {
  late final AppBloc _app = context.read<AppBloc>();
  late final List<Widget> _screens = [
    HomeScreen(
      key: const PageStorageKey('home'),
      app: _app,
      onFocus: () => _select(1),
      onMessages: () => _select(2),
      onConnect: _connect,
    ),
    FocusScreen(
      key: const PageStorageKey('focus'),
      app: _app,
      onConnect: _connect,
    ),
    RoutinesScreen(key: const PageStorageKey('routines'), app: _app),
    RobotScreen(
      key: const PageStorageKey('robot'),
      app: _app,
      onConnect: _connect,
    ),
  ];
  void _select(int index) {
    if (context.read<NavigationCubit>().state == index) return;
    HapticFeedback.selectionClick();
    context.read<NavigationCubit>().select(index);
  }

  void _connect() => Navigator.of(
    context,
  ).push<void>(MaterialPageRoute(builder: (_) => ConnectionScreen(app: _app)));
  @override
  Widget build(BuildContext context) => BlocBuilder<NavigationCubit, int>(
    builder: (context, selected) => LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 840;
        return Scaffold(
          appBar: VimoAppBar(onConnect: _connect),
          body: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
                stops: const [0, .48, 1],
                colors: [
                  Color.lerp(
                    context.vimo.background,
                    context.vimo.primarySoft,
                    .2,
                  )!,
                  context.vimo.background,
                  context.vimo.background,
                ],
              ),
            ),
            child: SafeArea(
              top: false,
              bottom: wide,
              child: Row(
                children: [
                  if (wide)
                    NavigationRail(
                      selectedIndex: selected,
                      onDestinationSelected: _select,
                      labelType: NavigationRailLabelType.all,
                      groupAlignment: -.65,
                      destinations: [
                        for (final item in VimoNavigation.items)
                          NavigationRailDestination(
                            icon: Icon(item.icon),
                            label: Text(item.label),
                          ),
                      ],
                    ),
                  if (wide) VerticalDivider(width: 1, color: context.vimo.line),
                  Expanded(
                    key: const ValueKey('vimo-content'),
                    child: IndexedStack(
                      index: selected,
                      children: [
                        for (var i = 0; i < _screens.length; i++)
                          TickerMode(
                            enabled: i == selected,
                            child: _screens[i],
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          bottomNavigationBar: wide
              ? null
              : VimoNavigation(selectedIndex: selected, onSelected: _select),
        );
      },
    ),
  );
}
