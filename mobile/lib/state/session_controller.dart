/// Sign-in state, the unlocked master key and app preferences.
library;

import 'dart:async';

import 'dart:ui' show PlatformDispatcher;

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/config.dart';
import '../core/l10n.dart';
import '../crypto/journal_crypto.dart';
import '../data/account_repository.dart';
import '../data/asset_repository.dart';
import '../data/errors.dart';
import '../data/journal_repository.dart';
import '../data/key_service.dart';
import '../data/local_store.dart';
import '../data/page_repository.dart';

enum SessionStatus { starting, signedOut, locked, unlocked }

const onboardingKey = 'pin-paper-onboarding:v1';

class SessionController extends ChangeNotifier {
  SessionController(this.client, {LocalStore? localStore})
    : keys = KeyService(client),
      journals = JournalRepository(client),
      assets = AssetRepository(client),
      local = localStore ?? LocalStore() {
    pages = PageRepository(client, assets);
  }

  final SupabaseClient client;
  final KeyService keys;
  final JournalRepository journals;
  final AssetRepository assets;
  final LocalStore local;
  late final PageRepository pages;

  SessionStatus status = SessionStatus.starting;
  JournalKey? _masterKey;
  String? pendingRecoveryCode;
  ThemeMode themeMode = ThemeMode.system;
  AppLanguage language = AppLanguage.en;
  bool highSecurity = false;

  /// False until the intro screens were finished or skipped once.
  bool onboardingDone = true;

  /// Which form the auth screen opens with after the intro.
  bool authStartsWithSignup = false;
  StreamSubscription<AuthState>? _authSub;

  String? get userId => _testUserId ?? client.auth.currentUser?.id;
  String? _testUserId;
  String? _testEmail;

  /// Opens the session without Supabase Auth (widget tests and previews).
  @visibleForTesting
  void debugUnlock(String userId, JournalKey key, {String? email}) {
    _testUserId = userId;
    _testEmail = email;
    _masterKey = key;
    status = SessionStatus.unlocked;
    notifyListeners();
  }

  String? get email => _testEmail ?? client.auth.currentUser?.email;
  JournalKey get masterKey {
    final key = _masterKey;
    if (key == null) throw JournalException('Your encryption key is locked. Sign in again to unlock your journals.');
    return key;
  }

  Future<void> start() async {
    final prefs = await SharedPreferences.getInstance();
    themeMode = switch (prefs.getString('pin-paper-theme:v1')) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
    final savedLanguage = prefs.getString('pin-paper-language');
    language =
        savedLanguage == 'tr' || (savedLanguage == null && PlatformDispatcher.instance.locale.languageCode == 'tr')
        ? AppLanguage.tr
        : AppLanguage.en;
    onboardingDone = prefs.getBool(onboardingKey) ?? false;
    highSecurity = await keys.isHighSecurity();
    _authSub = client.auth.onAuthStateChange.listen((event) {
      if (event.event == AuthChangeEvent.signedOut) _lock(signedOut: true);
    });
    final user = client.auth.currentUser;
    if (user == null) {
      status = SessionStatus.signedOut;
    } else {
      _masterKey = await keys.restore(user.id);
      status = _masterKey == null ? SessionStatus.locked : SessionStatus.unlocked;
    }
    notifyListeners();
  }

  /// Returns a message to show, or null when the journals are open.
  Future<String?> signIn(String email, String password) async {
    await client.auth.signInWithPassword(email: email.trim(), password: password);
    return unlock(password);
  }

  Future<String?> unlock(String password) async {
    final id = userId;
    if (id == null) return 'Sign in';
    final result = await keys.unlockWithPassword(id, password);
    _masterKey = result.masterKey;
    pendingRecoveryCode = result.newRecoveryCode;
    status = SessionStatus.unlocked;
    notifyListeners();
    return null;
  }

  Future<void> signUp(String email, String password) async {
    await client.auth.signUp(
      email: email.trim(),
      password: password,
      emailRedirectTo: AppConfig.authRedirectUrl.isEmpty ? null : AppConfig.authRedirectUrl,
    );
  }

  /// Signs in with the email and the new password after the recovery code
  /// has opened the key (the password itself is changed in [KeyService.recover]).
  Future<void> recover({
    required String email,
    required String currentPassword,
    required String recoveryCode,
    required String newPassword,
  }) async {
    if (client.auth.currentUser == null) {
      await client.auth.signInWithPassword(email: email.trim(), password: currentPassword);
    }
    _masterKey = await keys.recover(userId!, recoveryCode, newPassword);
    status = SessionStatus.unlocked;
    notifyListeners();
  }

  void acknowledgeRecoveryCode() {
    pendingRecoveryCode = null;
    notifyListeners();
  }

  Future<void> signOut() async {
    final id = userId;
    if (id != null) await keys.forget(id);
    await client.auth.signOut();
    _lock(signedOut: true);
  }

  /// Permanently deletes the account after re-checking [password], then
  /// forgets everything stored on this device.
  Future<void> deleteAccount(String password) async {
    final id = userId;
    await AccountRepository(client, journals).deleteOwnAccount(password, userId: id, email: email);
    if (id != null) {
      await keys.forget(id);
      await local.clearUser(id);
    }
    try {
      await client.auth.signOut();
    } catch (_) {
      // The user row is already gone; the local session is cleared below.
    }
    _lock(signedOut: true);
  }

  void _lock({required bool signedOut}) {
    _masterKey = null;
    journals.clearKeys();
    assets.clearMemory();
    pendingRecoveryCode = null;
    status = signedOut ? SessionStatus.signedOut : SessionStatus.locked;
    notifyListeners();
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    themeMode = mode;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    if (mode == ThemeMode.system) {
      await prefs.remove('pin-paper-theme:v1');
    } else {
      await prefs.setString('pin-paper-theme:v1', mode == ThemeMode.dark ? 'dark' : 'light');
    }
  }

  /// Remembers that the intro was seen, so it is shown only on first launch.
  Future<void> completeOnboarding({required bool signup}) async {
    onboardingDone = true;
    authStartsWithSignup = signup;
    notifyListeners();
    await (await SharedPreferences.getInstance()).setBool(onboardingKey, true);
  }

  Future<void> setLanguage(AppLanguage value) async {
    language = value;
    notifyListeners();
    await (await SharedPreferences.getInstance()).setString('pin-paper-language', value.name);
  }

  Future<void> setHighSecurity(bool enabled) async {
    highSecurity = enabled;
    notifyListeners();
    await keys.setHighSecurity(enabled, userId);
    final key = _masterKey, id = userId;
    if (!enabled && key != null && id != null) await keys.remember(id, key);
  }

  @override
  void dispose() {
    _authSub?.cancel();
    super.dispose();
  }
}

/// Makes the session available to every screen.
class SessionScope extends InheritedNotifier<SessionController> {
  const SessionScope({super.key, required SessionController controller, required super.child})
    : super(notifier: controller);

  static SessionController of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SessionScope>()!.notifier!;

  static SessionController read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<SessionScope>()!.notifier!;
}

/// Turns any error into a message for the user, in their language.
String friendlyError(BuildContext context, Object error) {
  final message = switch (error) {
    AuthException(:final message) => message,
    JournalException(:final message) => message,
    JournalStorageLimitException(:final message) => message,
    JournalCryptoException(:final message) => message,
    PasswordNoLongerOpensKey() => error.toString(),
    WrongPasswordException() => error.toString(),
    AccountCleanupException() => error.toString(),
    JournalSyncConflictException() => syncConflictMessage,
    _ => 'Something went wrong. Check your connection and try again.',
  };
  return context.t(message);
}
