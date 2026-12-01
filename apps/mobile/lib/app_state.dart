import 'dart:async';

import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'data/api.dart';
import 'data/models.dart';
import 'data/store.dart';
import 'firebase_options.dart';

class FirebaseTokens implements Tokens {
  @override
  Future<String?> idToken({bool refresh = false}) async =>
      FirebaseAuth.instance.currentUser?.getIdToken(refresh);

  @override
  Future<String?> appCheckToken() async {
    try {
      return await FirebaseAppCheck.instance.getToken().timeout(const Duration(seconds: 4));
    } catch (_) {
      return null;
    }
  }
}

class AppState extends ChangeNotifier {
  AppState(this._prefs) : api = Api(Env.gatewayUrl, FirebaseTokens()) {
    language = langCode(
      _prefs.getString('language'),
      langCode(PlatformDispatcher.instance.locale.languageCode),
    );
    _authSub = FirebaseAuth.instance.authStateChanges().listen(_onUser);
  }

  final SharedPreferences _prefs;
  final Api api;
  final store = Store();
  late final StreamSubscription<User?> _authSub;
  StreamSubscription<String>? _tokenSub;

  late String language;
  bool authKnown = false;
  User? user;
  Me? me;
  Object? meError;
  String? _businessId;

  /// Signed in by phone; a guest's anonymous account does not count.
  bool get signedIn => user != null && !user!.isAnonymous;

  Business? get business {
    final l = me?.businesses ?? const <Business>[];
    if (l.isEmpty) return null;
    return l.firstWhere((b) => b.id == _businessId, orElse: () => l.first);
  }

  void pickBusiness(String id) {
    _businessId = id;
    notifyListeners();
  }

  Future<void> _onUser(User? u) async {
    authKnown = true;
    user = u;
    me = null;
    meError = null;
    notifyListeners();
    if (signedIn) await loadMe();
  }

  Future<void> loadMe() async {
    final uid = user?.uid;
    meError = null;
    notifyListeners();
    try {
      final m = await api.me();
      if (uid != user?.uid) return;
      me = m;
      notifyListeners();
      if (m.language != language) unawaited(_saveLanguage());
      unawaited(_registerPush());
    } catch (e) {
      if (uid != user?.uid) return;
      meError = e;
      notifyListeners();
    }
  }

  Future<void> setLanguage(String l) async {
    language = l;
    notifyListeners();
    await _prefs.setString('language', l);
    if (signedIn) await _saveLanguage();
  }

  Future<void> _saveLanguage() async {
    try {
      await api.setLanguage(language);
    } catch (_) {
      // Sent again at the next sign-in or start.
    }
  }

  Future<void> signOut() async {
    await _tokenSub?.cancel();
    _tokenSub = null;
    await FirebaseAuth.instance.signOut();
  }

  Future<void> ensureGuest() async {
    if (FirebaseAuth.instance.currentUser == null) await FirebaseAuth.instance.signInAnonymously();
  }

  // --- push -----------------------------------------------------------------

  Future<void> _registerPush() async {
    if (kIsWeb && Env.vapidKey.isEmpty) return;
    try {
      final fm = FirebaseMessaging.instance;
      if (!await fm.isSupported()) return;
      final p = await fm.requestPermission();
      if (p.authorizationStatus == AuthorizationStatus.denied) return;
      // The protocol registers FCM tokens; the newer register() API returns an
      // installation id, which the gateway does not take.
      // ignore: deprecated_member_use
      final token = await fm.getToken(
        vapidKey: kIsWeb ? Env.vapidKey : null,
        serviceWorkerScriptPath: kIsWeb ? _swPath : null,
      );
      if (token != null) await api.registerFcm(token);
      await _tokenSub?.cancel();
      // ignore: deprecated_member_use
      _tokenSub = fm.onTokenRefresh.listen((t) async {
        try {
          await api.registerFcm(t);
        } catch (_) {}
      });
    } catch (e) {
      debugPrint('push off: $e');
    }
  }

  /// A service worker cannot see dart-defines, so its config travels in the URL.
  static final _swPath = Uri(
    path: 'firebase-messaging-sw.js',
    queryParameters: {
      'apiKey': Env.apiKey,
      'projectId': Env.projectId,
      'messagingSenderId': Env.senderId,
      'appId': Env.appIdWeb,
    },
  ).toString();

  @override
  void dispose() {
    _authSub.cancel();
    _tokenSub?.cancel();
    super.dispose();
  }
}

class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child}) : super(notifier: state);

  static AppState of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;

  static AppState read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AppScope>()!.notifier!;
}
