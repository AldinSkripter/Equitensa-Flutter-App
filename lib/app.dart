import 'dart:async';

import 'package:app_links/app_links.dart';

import 'features/auth/mobile_access.dart';
import 'features/workspace/mobile_tools.dart';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoPage;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'core/providers.dart';
import 'core/appearance.dart';
import 'core/theme.dart';
import 'features/account/account_screen.dart';
import 'features/account/security_screen.dart';
import 'features/auth/auth_pages.dart';
import 'features/auth/auth_widgets.dart';
import 'features/auth/intro_page.dart';
import 'features/auth/register_page.dart';
import 'features/auth/splash_page.dart';
import 'features/finance/company_screen.dart';
import 'features/finance/composer_screen.dart';
import 'features/finance/contacts_screen.dart';
import 'features/finance/document_detail.dart';
import 'features/finance/expenses_screen.dart';
import 'features/finance/finance_overview.dart';
import 'features/finance/plans_screen.dart';
import 'features/finance/receipt_screen.dart';
import 'features/finance/sales_screen.dart';
import 'features/pay/pay_screens.dart';
import 'features/pay/pay_workflow.dart';
import 'features/pay/pay_analysis_detail.dart';
import 'features/pay/pay_import.dart';
import 'features/pay/pay_modules.dart';
import 'features/finance/finance_modules.dart';
import 'features/shell/shell.dart';


final routerProvider = Provider<GoRouter>((ref) {
  final native = ref.read(apiClientProvider).mobile != null;
  final refresh = ValueNotifier<int>(0);
  ref.listen(sessionProvider, (_, _) => refresh.value++);
  ref.onDispose(refresh.dispose);

  Page<void> fade(GoRouterState s, Widget child, {Duration reverseDuration = const Duration(milliseconds: 300)}) => CustomTransitionPage<void>(
    key: s.pageKey,
    child: child,
    transitionDuration: const Duration(milliseconds: 260),
    reverseTransitionDuration: reverseDuration,
    transitionsBuilder: (_, anim, _, c) => FadeTransition(opacity: anim, child: c),
  );

  Page<void> slide(GoRouterState s, Widget child) => defaultTargetPlatform == TargetPlatform.iOS
      ? CupertinoPage<void>(key: s.pageKey, child: child)
      : CustomTransitionPage<void>(
          key: s.pageKey,
          child: child,
          transitionDuration: const Duration(milliseconds: 320),
          reverseTransitionDuration: const Duration(milliseconds: 260),
          transitionsBuilder: (_, anim, _, c) => FadeTransition(
            opacity: CurvedAnimation(parent: anim, curve: Curves.easeOut),
            child: SlideTransition(
              position: Tween(
                begin: const Offset(0.08, 0),
                end: Offset.zero,
              ).animate(CurvedAnimation(parent: anim, curve: Curves.easeOutCubic)),
              child: c,
            ),
          ),
        );

  Page<void> authEntry(GoRouterState s, Widget child) => s.extra == IntroPage.authEntry
      ? NoTransitionPage<void>(key: s.pageKey, child: child)
      : slide(s, child);

  const authPaths = {'/welcome', '/login', '/register', '/forgot', '/reset'};

  return GoRouter(
    initialLocation: '/splash',
    refreshListenable: refresh,
    redirect: (context, state) {
      final session = ref.read(sessionProvider);
      final loc = state.matchedLocation;
      if (session.isLoading && !session.hasValue) return loc == '/splash' ? null : '/splash';
      final me = session.value;
      if (me == null) return authPaths.contains(loc) ? null : '/welcome';
      if (!me.emailVerified) return loc == '/verify' ? null : '/verify';
      if (native && !ref.read(apiClientProvider).hasSession) return loc == '/connect' ? null : '/connect';
      if (loc == '/splash' || loc == '/verify' || loc == '/connect' || authPaths.contains(loc)) {
        final plan = ref.read(apiClientProvider).selectedPlan;
        if (plan != null) return plan.startsWith('finance_') ? '/finance/plans' : '/pay/billing';
        return '/finance';
      }
      return null;
    },
    routes: [
      if (native)
        GoRoute(
          path: '/tools/:module',
          pageBuilder: (_, s) => slide(s, MobileTools(finance: s.pathParameters['module'] == 'finance')),
        ),
      GoRoute(path: '/splash', builder: (_, _) => const SplashPage()),
      ShellRoute(
        builder: (_, state, child) => AuthFrame(intro: state.uri.path == '/welcome', child: child),
        routes: [
          GoRoute(
            path: '/welcome',
            pageBuilder: (_, s) => fade(s, const WelcomePage(), reverseDuration: Duration.zero),
          ),
          GoRoute(
            path: '/login',
            pageBuilder: (_, s) => authEntry(s, const LoginPage()),
          ),
          GoRoute(
            path: '/register',
            pageBuilder: (_, s) => authEntry(s, const RegisterPage()),
          ),
          GoRoute(
            path: '/forgot',
            pageBuilder: (_, s) => slide(s, const ForgotPage()),
          ),
          GoRoute(
            path: '/reset',
            pageBuilder: (_, s) => slide(s, const ResetPage()),
          ),
          GoRoute(
            path: '/connect',
            pageBuilder: (_, s) => fade(s, const DeviceConsent()),
          ),
          GoRoute(
            path: '/verify',
            pageBuilder: (_, s) => fade(s, const VerifyPage()),
          ),
        ],
      ),
      ShellRoute(
        builder: (_, state, child) => AppShell(location: state.matchedLocation, child: child),
        routes: [
          GoRoute(
            path: '/finance',
            pageBuilder: (_, s) => fade(s, const FinanceOverviewScreen()),
          ),
          GoRoute(
            path: '/finance/sales',
            pageBuilder: (_, s) => fade(s, const SalesScreen()),
          ),
          GoRoute(
            path: '/finance/contacts',
            pageBuilder: (_, s) => fade(s, const ContactsScreen()),
          ),
          GoRoute(
            path: '/finance/expenses',
            pageBuilder: (_, s) => fade(s, const ExpensesScreen()),
          ),
          GoRoute(
            path: '/pay',
            pageBuilder: (_, s) => fade(s, const PayOverviewScreen()),
          ),
          GoRoute(
            path: '/pay/report',
            pageBuilder: (_, s) => fade(s, const PayWorkflowScreen()),
          ),
          GoRoute(
            path: '/pay/categories',
            pageBuilder: (_, s) => fade(s, const PayCategoriesScreen()),
          ),
        ],
      ),
      GoRoute(
        path: '/finance/compose',
        pageBuilder: (_, s) => slide(
          s,
          ComposerScreen(
            kind: s.uri.queryParameters['kind'] ?? 'invoice',
            editId: s.uri.queryParameters['edit'],
            contactId: s.uri.queryParameters['contact'],
            productId: s.uri.queryParameters['product'],
          ),
        ),
      ),
      GoRoute(
        path: '/finance/document/:id',
        pageBuilder: (_, s) => slide(s, DocumentDetailScreen(id: s.pathParameters['id']!)),
      ),
      GoRoute(
        path: '/finance/contact',
        pageBuilder: (_, s) => slide(s, ContactFormScreen(editId: s.uri.queryParameters['edit'])),
      ),
      GoRoute(
        path: '/finance/receipt',
        pageBuilder: (_, s) => slide(
          s,
          ReceiptScreen(manual: s.uri.queryParameters['manual'] == '1'),
        ),
      ),
      GoRoute(
        path: '/finance/plans',
        pageBuilder: (_, s) => slide(s, native ? const MobileSubscription(finance: true) : const PlansScreen()),
      ),
      GoRoute(
        path: '/finance/company',
        pageBuilder: (_, s) => slide(s, const CompanyScreen()),
      ),
      GoRoute(
        path: '/account',
        pageBuilder: (_, s) => slide(s, const AccountScreen()),
      ),
      GoRoute(path: '/pay/analysis', pageBuilder: (_, s) => slide(s, const PayAnalysisDetailScreen())),
      GoRoute(path: '/account/brand', pageBuilder: (_, s) => slide(s, const WorkspaceBrandScreen())),
      GoRoute(
        path: '/pay/import',
        pageBuilder: (_, s) => slide(s, PayImportScreen(batchId: s.uri.queryParameters['batch'])),
      ),
      for (final module in [
        'exports',
        'rights',
        'criteria',
        'obligations',
        'national',
        'payroll',
        'integrations',
        'retention',
        'billing',
      ])
        GoRoute(
          path: '/pay/$module',
          pageBuilder: (_, s) => slide(
            s,
            native && module == 'billing'
                ? const MobileSubscription(finance: false)
                : PayModuleScreen(module: module),
          ),
        ),
      for (final module in ['products', 'bank', 'recurring', 'receivables', 'exports', 'designs', 'documents', 'style'])
        GoRoute(
          path: '/finance/$module',
          pageBuilder: (_, s) => slide(s, FinanceModuleScreen(module: module)),
        ),
      GoRoute(
        path: '/finance/manage-document/:id',
        pageBuilder: (_, s) => slide(s, FinanceModuleScreen(module: 'actions', id: s.pathParameters['id'])),
      ),
      GoRoute(
        path: '/finance/expense/:id',
        pageBuilder: (_, s) => slide(s, FinanceModuleScreen(module: 'expense', id: s.pathParameters['id'])),
      ),
      GoRoute(
        path: '/account/security',
        pageBuilder: (_, s) => slide(s, const SecurityScreen()),
      ),
    ],
  );
});

class EquitensaApp extends ConsumerStatefulWidget {
  const EquitensaApp({super.key});
  @override
  ConsumerState<EquitensaApp> createState() => _EquitensaAppState();
}

class _EquitensaAppState extends ConsumerState<EquitensaApp> with WidgetsBindingObserver {
  final _messenger = GlobalKey<ScaffoldMessengerState>();
  bool _splashMinimumElapsed = false;
  bool _startupFinished = false;
  Timer? _splashTimer;
  StreamSubscription<Uri>? _links;
  Future<void> _callback(Uri uri) async {
    if (uri.scheme != 'eu.equitensa.equitensa') return;
    try {
      if (await ref.read(sessionProvider.future) != null || !mounted) return;
      await ref.read(sessionProvider.notifier).completeMobileLogin(uri);
    } catch (_) {
      if (!mounted) return;
      ref.read(routerProvider).go('/login');
      _messenger.currentState?.showSnackBar(
        const SnackBar(content: Text('Anmeldung nicht abgeschlossen. Bitte erneut versuchen.')),
      );
    }
  }

  bool _refreshing = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _splashTimer = Timer(const Duration(milliseconds: 1400), () {
      setState(() => _splashMinimumElapsed = true);
    });
    if (ref.read(apiClientProvider).mobile != null) _links = AppLinks().uriLinkStream.listen(_callback);
  }

  @override
  void dispose() {
    _splashTimer?.cancel();
    _links?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_refreshing) unawaited(_resume());
  }

  Future<void> _resume() async {
    _refreshing = true;
    try {
      await refreshWorkspace(ref);
    } catch (_) {
      // Keep cached data when offline; the next pull-to-refresh can retry.
    } finally {
      _refreshing = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = ref.watch(languageProvider);
    final router = ref.watch(routerProvider);
    if (!_startupFinished) {
      final appearanceLoading = ref.watch(appearanceReadyProvider).isLoading;
      final sessionLoading = ref.watch(sessionProvider).isLoading;
      _startupFinished = _splashMinimumElapsed && !appearanceLoading && !sessionLoading;
    }
    if (!_startupFinished) {
      return MaterialApp(
        key: const ValueKey('startup'),
        debugShowCheckedModeBanner: false,
        theme: buildTheme(brightness: Brightness.dark),
        locale: Locale(lang),
        supportedLocales: const [Locale('de'), Locale('en')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: const SplashPage(),
      );
    }
    return MaterialApp.router(
      scaffoldMessengerKey: _messenger,
      title: 'Equitensa',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      darkTheme: buildTheme(brightness: Brightness.dark),
      themeMode: ref.watch(appearanceProvider),
      locale: Locale(lang),
      supportedLocales: const [Locale('de'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      // fl_chart still reads the bundled design libraries. Keep their theme in
      // sync until that dependency completes the Flutter 3.50 migration.
      // ignore: deprecated_member_use
      builder: (context, child) => MaterialUiCompatibilityBridge(child: child!),
      routerConfig: router,
    );
  }
}
