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

/// Set while a recovery code was shown but its saving not confirmed (web:
/// lib/recovery-reminder.ts uses the same name in localStorage).
String recoveryUnconfirmedKey(String userId) => 'pin-paper-recovery-unconfirmed:$userId';

/// The confirmation word for the lost-code reset, as on the web.
String resetConfirmWord(AppLanguage language) => language == AppLanguage.tr ? 'SİL' : 'DELETE';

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

  /// A recovery code was shown on this device but saving it was not confirmed.
  bool recoveryUnconfirmed = false;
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
      // The confirmation link opened the app: the session exists, the journals
      // still need the password.
      if (event.event == AuthChangeEvent.signedIn && !_passwordSignIn && status == SessionStatus.signedOut) {
        status = SessionStatus.locked;
        notifyListeners();
      }
    });
    final user = client.auth.currentUser;
    if (user == null) {
      status = SessionStatus.signedOut;
    } else {
      _masterKey = await keys.restore(user.id);
      status = _masterKey == null ? SessionStatus.locked : SessionStatus.unlocked;
      recoveryUnconfirmed = prefs.getString(recoveryUnconfirmedKey(user.id)) != null;
    }
    notifyListeners();
  }

  /// Returns a message to show, or null when the journals are open.
  bool _passwordSignIn = false;

  Future<String?> signIn(String email, String password) async {
    _passwordSignIn = true;
    try {
      await client.auth.signInWithPassword(email: email.trim(), password: password);
    } finally {
      // Auth events arrive asynchronously; keep the guard past this tick.
      Future<void>.delayed(const Duration(seconds: 1), () => _passwordSignIn = false);
    }
    return unlock(password);
  }

  Future<String?> unlock(String password) async {
    final id = userId;
    if (id == null) return 'Sign in';
    final result = await keys.unlockWithPassword(id, password);
    _masterKey = result.masterKey;
    if (result.newRecoveryCode != null) {
      // First sign-in: no save step, the person starts writing right away.
      // Once they have a journal, the library asks them to create a code.
      await _markRecoveryUnconfirmed(id);
    } else {
      recoveryUnconfirmed = (await SharedPreferences.getInstance()).getString(recoveryUnconfirmedKey(id)) != null;
    }
    status = SessionStatus.unlocked;
    notifyListeners();
    return null;
  }

  Future<void> _showRecoveryCode(String userId, String code) async {
    pendingRecoveryCode = code;
    await _markRecoveryUnconfirmed(userId);
  }

  Future<void> _markRecoveryUnconfirmed(String userId) async {
    recoveryUnconfirmed = true;
    await (await SharedPreferences.getInstance()).setString(
      recoveryUnconfirmedKey(userId),
      DateTime.now().toUtc().toIso8601String(),
    );
  }

  /// Sends the password-reset email. The link opens the web recovery page,
  /// which also offers the lost-code reset.
  Future<void> sendPasswordReset(String email) async {
    final redirect = AppConfig.authRedirectUrl;
    await client.auth.resetPasswordForEmail(
      email.trim(),
      redirectTo: redirect.isEmpty ? null : '$redirect?next=/account/recovery',
    );
  }

  /// Settings: replaces the recovery code after checking the password. The
  /// new code is shown by the app like the first one.
  Future<void> rotateRecoveryCode(String password) async {
    final id = userId, mail = email;
    if (id == null || mail == null) throw JournalException('Sign in');
    try {
      await client.auth.signInWithPassword(email: mail, password: password);
    } on AuthException {
      throw WrongPasswordException();
    }
    final code = await keys.rotateRecoveryCode(id, password);
    await _showRecoveryCode(id, code);
    notifyListeners();
  }

  /// No recovery code: with the person's explicit confirmation, sets the new
  /// password, deletes every journal and photo (they can never be opened
  /// again) and starts a fresh encrypted vault on the same account. Each step
  /// can be retried after a failure (web: startFreshVault).
  Future<void> startFreshVault({required String email, String? currentPassword, required String newPassword}) async {
    if (userId == null) {
      await client.auth.signInWithPassword(email: email.trim(), password: currentPassword ?? '');
    }
    final id = userId!;
    try {
      await client.auth.updateUser(UserAttributes(password: newPassword));
    } on AuthException catch (error) {
      // A retry with the same new password is fine.
      if (error.code != 'same_password') rethrow;
    }
    await AccountRepository(client, journals).deleteAllEncryptedContent(id);
    journals.clearKeys();
    assets.clearMemory();
    await local.clearUser(id);
    final result = await keys.startFreshVault(id, newPassword);
    _masterKey = result.masterKey;
    await _showRecoveryCode(id, result.newRecoveryCode!);
    status = SessionStatus.unlocked;
    notifyListeners();
  }

  Future<void> signUp(String email, String password) async {
    await client.auth.signUp(
      email: email.trim(),
      password: password,
      emailRedirectTo: AppConfig.appRedirectUrl,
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

  /// "Remind me later": hides the save screen but keeps the library reminder,
  /// which creates a fresh code (with the password) when the person is ready.
  void postponeRecoveryCode() {
    pendingRecoveryCode = null;
    notifyListeners();
  }

  Future<void> acknowledgeRecoveryCode() async {
    pendingRecoveryCode = null;
    recoveryUnconfirmed = false;
    notifyListeners();
    final id = userId;
    if (id != null) await (await SharedPreferences.getInstance()).remove(recoveryUnconfirmedKey(id));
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
    recoveryUnconfirmed = false;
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
