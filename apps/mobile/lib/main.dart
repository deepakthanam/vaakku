import 'dart:async';

import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart' show GlobalWidgetsLocalizations;
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_state.dart';
import 'data/format.dart';
import 'firebase_options.dart';
import 'l10n/app_localizations.dart';
import 'screens/guest.dart';
import 'screens/home.dart';
import 'screens/owner.dart';
import 'screens/sign_in.dart';
import 'ui/theme.dart';
import 'ui/widgets.dart';
import 'ui/words.dart';

// Approval and receipt messages carry a notification block, which the system
// shows by itself; nothing to do while the app is in the background.
@pragma('vm:entry-point')
Future<void> _background(RemoteMessage m) async {}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  await initializeDateFormatting();
  final prefs = await SharedPreferences.getInstance();
  try {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  } catch (e) {
    debugPrint('firebase failed: $e');
    runApp(_StartFailed('$e'));
    return;
  }
  try {
    if (!kIsWeb) {
      await FirebaseAppCheck.instance.activate(
        providerAndroid: kReleaseMode ? const AndroidPlayIntegrityProvider() : const AndroidDebugProvider(),
      );
    } else if (Env.recaptchaKey.isNotEmpty) {
      await FirebaseAppCheck.instance.activate(providerWeb: ReCaptchaV3Provider(Env.recaptchaKey));
    }
  } catch (e) {
    debugPrint('app check off: $e');
  }
  if (!kIsWeb) FirebaseMessaging.onBackgroundMessage(_background);
  runApp(VaakkuApp(AppState(prefs)));
}

final appDelegates = <LocalizationsDelegate<dynamic>>[
  AppLocalizations.delegate,
  ...GlobalMaterialLocalizations.delegates,
  GlobalWidgetsLocalizations.delegate,
];

class _StartFailed extends StatelessWidget {
  const _StartFailed(this.reason);
  final String reason;

  @override
  Widget build(BuildContext context) => MaterialApp(
    theme: vaakkuTheme('en'),
    localizationsDelegates: appDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Builder(
      builder: (context) => Sheet(children: [const Gap(40), Notice(context.t.failed(reason))]),
    ),
  );
}

class VaakkuApp extends StatefulWidget {
  const VaakkuApp(this.state, {super.key});
  final AppState state;

  @override
  State<VaakkuApp> createState() => _VaakkuAppState();
}

class _VaakkuAppState extends State<VaakkuApp> {
  final _nav = GlobalKey<NavigatorState>();
  final _messenger = GlobalKey<ScaffoldMessengerState>();
  final _subs = <StreamSubscription<RemoteMessage>>[];

  @override
  void initState() {
    super.initState();
    if (!kIsWeb || Env.vapidKey.isNotEmpty) unawaited(_listenPush());
  }

  Future<void> _listenPush() async {
    try {
      final fm = FirebaseMessaging.instance;
      if (!await fm.isSupported()) return;
      _subs.add(FirebaseMessaging.onMessageOpenedApp.listen(_opened));
      _subs.add(FirebaseMessaging.onMessage.listen(_foreground));
      final first = await fm.getInitialMessage();
      if (first != null) _opened(first);
    } catch (e) {
      debugPrint('push off: $e');
    }
  }

  void _opened(RemoteMessage m) {
    if (m.data['type'] == 'approval') _nav.currentState?.pushNamed('/owner');
  }

  void _foreground(RemoteMessage m) {
    final context = _nav.currentContext;
    final text = m.notification?.body ?? m.notification?.title ?? m.data['body'] ?? m.data['text'];
    if (context == null || text == null) return;
    final approval = m.data['type'] == 'approval';
    _messenger.currentState?.showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 8),
        content: Text('$text', style: const TextStyle(fontSize: 18)),
        action: approval ? SnackBarAction(label: context.t.open, onPressed: () => _opened(m)) : null,
      ),
    );
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }

  Route<void> _route(RouteSettings s) {
    final name = s.name ?? '/';
    final token = guestTokenFrom(name);
    return MaterialPageRoute(
      settings: s,
      builder: (_) => token != null
          ? GuestScreen(token: token)
          : name.startsWith('/owner')
          ? const _SignedIn(OwnerScreen())
          : const _SignedIn(HomeScreen()),
    );
  }

  @override
  Widget build(BuildContext context) => AppScope(
    state: widget.state,
    child: ListenableBuilder(
      listenable: widget.state,
      builder: (context, _) => MaterialApp(
        title: 'Vaakku',
        debugShowCheckedModeBanner: false,
        navigatorKey: _nav,
        scaffoldMessengerKey: _messenger,
        theme: vaakkuTheme(widget.state.language),
        locale: Locale(widget.state.language),
        localizationsDelegates: appDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        onGenerateRoute: _route,
        // A guest link opens straight on the guest screen, with no home below it.
        onGenerateInitialRoutes: (name) => [
          if (name.startsWith('/owner')) _route(const RouteSettings(name: '/')),
          _route(RouteSettings(name: name)),
        ],
      ),
    ),
  );
}

/// Shows [child] once the phone user and their shops are known.
class _SignedIn extends StatelessWidget {
  const _SignedIn(this.child);
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    if (!s.authKnown) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    if (!s.signedIn) return const SignInScreen();
    if (s.me != null) return child;
    if (s.meError == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    return Sheet(
      children: [
        const Gap(40),
        Notice(errorText(context.t, s.meError!)),
        const Gap(16),
        FilledButton(onPressed: s.loadMe, child: Text(context.t.tryAgain)),
        TextButton(onPressed: s.signOut, child: Text(context.t.signOut)),
      ],
    );
  }
}
