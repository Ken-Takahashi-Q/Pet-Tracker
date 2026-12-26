import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/local/database_providers.dart';
import '../../data/remote/firestore_sync_service.dart';
import '../widgets/home_widget_sync_service.dart';
import '../widgets/pet_photo_image.dart';

/// Authenticated user profile.
class AuthUser {
  const AuthUser({
    required this.id,
    required this.email,
    required this.displayName,
    this.photoUrl,
    this.idToken,
    this.provider = 'google',
  });

  final String id;
  final String email;
  final String displayName;
  final String? photoUrl;
  final String? idToken;
  final String provider;

  String get initial {
    final trimmed = displayName.trim();
    if (trimmed.isNotEmpty) return trimmed[0].toUpperCase();
    final emailTrimmed = email.trim();
    if (emailTrimmed.isNotEmpty) return emailTrimmed[0].toUpperCase();
    return 'P';
  }

  AuthUser copyWith({String? displayName, String? idToken}) {
    return AuthUser(
      id: id,
      email: email,
      displayName: displayName ?? this.displayName,
      photoUrl: photoUrl,
      idToken: idToken ?? this.idToken,
      provider: provider,
    );
  }

  Map<String, dynamic> toMetadataJson() => {
    'id': id,
    'email': email,
    'displayName': displayName,
    'photoUrl': photoUrl,
    'provider': provider,
  };

  factory AuthUser.fromMetadataJson(Map<String, dynamic> json) {
    return AuthUser(
      id: json['id'] as String? ?? '',
      email: json['email'] as String? ?? '',
      displayName: json['displayName'] as String? ?? '',
      photoUrl: json['photoUrl'] as String?,
      provider: json['provider'] as String? ?? 'google',
    );
  }
}

/// UI state for account sign-in and pending email verification.
class AuthState {
  const AuthState({
    this.user,
    this.pendingVerificationEmail,
    this.isLoading = false,
    this.isInitialized = false,
    this.signedOut = false,
    this.errorMessage,
  });

  final AuthUser? user;
  final String? pendingVerificationEmail;
  final bool isLoading;
  final bool isInitialized;
  final bool signedOut;
  final String? errorMessage;

  bool get isSignedIn => user != null;

  AuthState copyWith({
    AuthUser? user,
    bool clearUser = false,
    String? pendingVerificationEmail,
    bool clearPendingVerification = false,
    bool? isLoading,
    bool? isInitialized,
    bool? signedOut,
    String? errorMessage,
    bool clearError = false,
  }) {
    return AuthState(
      user: clearUser ? null : (user ?? this.user),
      pendingVerificationEmail: clearPendingVerification
          ? null
          : (pendingVerificationEmail ?? this.pendingVerificationEmail),
      isLoading: isLoading ?? this.isLoading,
      isInitialized: isInitialized ?? this.isInitialized,
      signedOut: signedOut ?? this.signedOut,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

/// Outcome of an email registration or email sign-in request.
class EmailAuthResult {
  const EmailAuthResult.verified(this.user)
    : email = null,
      needsVerification = false;

  const EmailAuthResult.verificationRequired(this.email)
    : user = null,
      needsVerification = true;

  final AuthUser? user;
  final String? email;
  final bool needsVerification;
}

/// Whether native Sign in with Apple should be displayed on this platform.
/// Shown exclusively on Apple devices (iOS and macOS), never on Android or Web.
bool get isAppleSignInPlatform =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.macOS);

/// Abstraction around Google Sign-In so auth flows are cleanly testable.
abstract class GoogleAuthAdapter {
  Future<AuthUser?> signIn();
  Future<AuthUser?> signInSilently();
  Future<void> signOut();
}

/// Abstraction around Sign in with Apple so auth flows are cleanly testable.
abstract class AppleAuthAdapter {
  Future<AuthUser?> signIn();

  /// Re-authenticates the signed-in Apple user to obtain a fresh, single-use
  /// authorization code for token revocation. Returns `null` if the user
  /// cancels the Apple confirmation sheet, or `''` when not on an Apple device.
  Future<String?> reauthenticateForRevocation();

  /// Revokes the user's Sign in with Apple token via Firebase Auth.
  Future<void> revokeAuthorizationCode(String authorizationCode);

  Future<void> signOut();
}

/// Abstraction around Email/Password + verification so auth flows are testable.
abstract class EmailAuthAdapter {
  Future<EmailAuthResult> registerWithEmail({
    required String email,
    required String password,
  });

  Future<EmailAuthResult> signInWithEmail({
    required String email,
    required String password,
  });

  Future<AuthUser?> checkEmailVerified();
  Future<void> resendVerificationEmail();
  Future<void> signOut();
}

/// Production Google Sign-In adapter backed by `google_sign_in` + `firebase_auth`.
class GoogleSignInAdapter implements GoogleAuthAdapter {
  GoogleSignInAdapter();

  // OAuth Web client from this Firebase project's google-services.json.
  // Android needs this as serverClientId when exchanging Google credentials
  // with Firebase Auth. Keep the dart-define override for CI/local variants.
  static const String _webClientId = String.fromEnvironment(
    'GOOGLE_WEB_CLIENT_ID',
    defaultValue: '837973006192-5aj7m5u5qat1ji140rn1o4snrrmq40l0.apps.googleusercontent.com',
  );
  static const String _iosClientId = String.fromEnvironment(
    'GOOGLE_IOS_CLIENT_ID',
    defaultValue: '837973006192-k6u1djpotmm3ki6f08h9f7avbsrosn7s.apps.googleusercontent.com',
  );

  GoogleSignIn? _client;

  GoogleSignIn _ensureClient() {
    return _client ??= GoogleSignIn(
      scopes: const ['email', 'profile'],
      clientId: kIsWeb
          ? (_webClientId.isEmpty ? null : _webClientId)
          : (defaultTargetPlatform == TargetPlatform.iOS &&
                    _iosClientId.isNotEmpty
                ? _iosClientId
                : null),
      serverClientId: kIsWeb
          ? null
          : (_webClientId.isEmpty ? null : _webClientId),
    );
  }

  AuthUser _fromFirebaseUser(User user, {String? idToken}) {
    final email = user.email ?? '';
    final display = (user.displayName?.trim().isNotEmpty ?? false)
        ? user.displayName!.trim()
        : email;
    return AuthUser(
      id: user.uid,
      email: email,
      displayName: display,
      photoUrl: user.photoURL,
      idToken: idToken,
      provider: 'google',
    );
  }

  Future<AuthUser> _toAuthUser(GoogleSignInAccount account) async {
    final auth = await account.authentication;
    if (Firebase.apps.isNotEmpty) {
      final credential = GoogleAuthProvider.credential(
        accessToken: auth.accessToken,
        idToken: auth.idToken,
      );
      final userCred = await FirebaseAuth.instance.signInWithCredential(
        credential,
      );
      final fbUser = userCred.user;
      if (fbUser != null) {
        return _fromFirebaseUser(fbUser, idToken: auth.idToken);
      }
    }
    return AuthUser(
      id: account.id,
      email: account.email,
      displayName: (account.displayName?.trim().isNotEmpty ?? false)
          ? account.displayName!.trim()
          : account.email,
      photoUrl: account.photoUrl,
      idToken: auth.idToken,
      provider: 'google',
    );
  }

  @override
  Future<AuthUser?> signIn() async {
    if (kIsWeb && Firebase.apps.isNotEmpty) {
      final userCred = await FirebaseAuth.instance.signInWithPopup(
        GoogleAuthProvider(),
      );
      final fbUser = userCred.user;
      if (fbUser == null) return null;
      return _fromFirebaseUser(fbUser);
    }
    if (kIsWeb && _webClientId.isEmpty) {
      throw StateError(
        'Missing GOOGLE_WEB_CLIENT_ID. Pass '
        '--dart-define=GOOGLE_WEB_CLIENT_ID=YOUR_CLIENT_ID.apps.googleusercontent.com',
      );
    }
    final account = await _ensureClient().signIn();
    if (account == null) return null;
    return _toAuthUser(account);
  }

  @override
  Future<AuthUser?> signInSilently() async {
    if (Firebase.apps.isEmpty) return null;
    if (kIsWeb && _webClientId.isEmpty) return null;
    final account = await _ensureClient().signInSilently();
    if (account == null) return null;
    return _toAuthUser(account);
  }

  @override
  Future<void> signOut() async {
    if (!kIsWeb && (!kIsWeb || _webClientId.isNotEmpty)) {
      try {
        await _ensureClient().signOut().timeout(const Duration(seconds: 3));
      } catch (_) {}
    }
    if (Firebase.apps.isNotEmpty) {
      try {
        await FirebaseAuth.instance.signOut().timeout(
          const Duration(seconds: 3),
        );
      } catch (_) {}
    }
  }
}

/// Production Email/Password + email-link verification adapter backed by Firebase Auth.
class FirebaseEmailAuthAdapter implements EmailAuthAdapter {
  FirebaseEmailAuthAdapter();

  AuthUser _fromFirebaseUser(User user, String fallbackEmail) {
    final normalized = (user.email ?? fallbackEmail).trim().toLowerCase();
    final localPart = normalized.split('@').first.trim();
    final fallbackDisplay = localPart.isNotEmpty
        ? '${localPart[0].toUpperCase()}${localPart.substring(1)}'
        : normalized;
    final display = (user.displayName?.trim().isNotEmpty ?? false)
        ? user.displayName!.trim()
        : fallbackDisplay;
    return AuthUser(
      id: user.uid,
      email: normalized,
      displayName: display,
      photoUrl: user.photoURL,
      provider: 'email',
    );
  }

  String _friendlyError(FirebaseAuthException e) => switch (e.code) {
    'email-already-in-use' =>
      'An account already exists with that email. Try signing in instead.',
    'invalid-credential' ||
    'wrong-password' ||
    'user-not-found' => 'Incorrect email or password.',
    'weak-password' =>
      'Password is too weak. Please use at least 6 characters.',
    'invalid-email' => 'Please enter a valid email address.',
    'too-many-requests' =>
      'Too many attempts. Please wait a moment and try again.',
    _ => e.message ?? 'Authentication failed (${e.code}).',
  };

  @override
  Future<EmailAuthResult> registerWithEmail({
    required String email,
    required String password,
  }) async {
    final normalized = email.trim().toLowerCase();
    try {
      final cred = await FirebaseAuth.instance.createUserWithEmailAndPassword(
        email: normalized,
        password: password,
      );
      final user = cred.user;
      if (user == null) {
        throw StateError('Could not create user account.');
      }
      await user.sendEmailVerification();
      return EmailAuthResult.verificationRequired(user.email ?? normalized);
    } on FirebaseAuthException catch (e) {
      throw StateError(_friendlyError(e));
    }
  }

  @override
  Future<EmailAuthResult> signInWithEmail({
    required String email,
    required String password,
  }) async {
    final normalized = email.trim().toLowerCase();
    try {
      final cred = await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: normalized,
        password: password,
      );
      final user = cred.user;
      if (user == null) {
        throw StateError('Could not sign in.');
      }
      await user.reload();
      final fresh = FirebaseAuth.instance.currentUser ?? user;
      if (fresh.emailVerified) {
        return EmailAuthResult.verified(_fromFirebaseUser(fresh, normalized));
      }
      try {
        await fresh.sendEmailVerification();
      } catch (_) {
        // Ignore rate-limit errors if a verification link was just sent.
      }
      return EmailAuthResult.verificationRequired(fresh.email ?? normalized);
    } on FirebaseAuthException catch (e) {
      throw StateError(_friendlyError(e));
    }
  }

  @override
  Future<AuthUser?> checkEmailVerified() async {
    final current = FirebaseAuth.instance.currentUser;
    if (current == null) return null;
    await current.reload();
    final fresh = FirebaseAuth.instance.currentUser;
    if (fresh != null && fresh.emailVerified) {
      return _fromFirebaseUser(fresh, fresh.email ?? '');
    }
    return null;
  }

  @override
  Future<void> resendVerificationEmail() async {
    final current = FirebaseAuth.instance.currentUser;
    if (current == null) {
      throw StateError(
        'No pending verification session. Please sign in again.',
      );
    }
    try {
      await current.sendEmailVerification();
    } on FirebaseAuthException catch (e) {
      throw StateError(_friendlyError(e));
    }
  }

  @override
  Future<void> signOut() async {
    if (Firebase.apps.isNotEmpty) {
      try {
        await FirebaseAuth.instance.signOut().timeout(
          const Duration(seconds: 3),
        );
      } catch (_) {}
    }
  }
}

/// Fallback local adapter used when unit tests construct [AuthNotifier] directly
/// without overriding [EmailAuthAdapter].
class _FallbackLocalEmailAuthAdapter implements EmailAuthAdapter {
  @override
  Future<EmailAuthResult> registerWithEmail({
    required String email,
    required String password,
  }) async {
    return EmailAuthResult.verificationRequired(email.trim().toLowerCase());
  }

  @override
  Future<EmailAuthResult> signInWithEmail({
    required String email,
    required String password,
  }) async {
    final normalized = email.trim().toLowerCase();
    final localPart = normalized.split('@').first.trim();
    final displayName = localPart.isNotEmpty
        ? '${localPart[0].toUpperCase()}${localPart.substring(1)}'
        : normalized;
    return EmailAuthResult.verified(
      AuthUser(
        id: 'email:$normalized',
        email: normalized,
        displayName: displayName,
        provider: 'email',
      ),
    );
  }

  @override
  Future<AuthUser?> checkEmailVerified() async => null;

  @override
  Future<void> resendVerificationEmail() async {}

  @override
  Future<void> signOut() async {}
}

/// Production Sign in with Apple adapter backed by `firebase_auth`'s native
/// [AppleAuthProvider] on iOS and macOS.
class FirebaseAppleAuthAdapter implements AppleAuthAdapter {
  FirebaseAppleAuthAdapter();

  static const String _fallbackDisplayName = 'Apple User';

  static String? _extractProfileName(Map<String, dynamic>? profile) {
    if (profile == null) return null;
    final direct = (profile['name'] is String)
        ? (profile['name'] as String).trim()
        : null;
    if (direct != null && direct.isNotEmpty) return direct;

    final nameMap = profile['name'] is Map
        ? Map<String, dynamic>.from(profile['name'] as Map)
        : profile;
    final first = (nameMap['firstName'] ?? nameMap['given_name'] ?? '')
        .toString()
        .trim();
    final last = (nameMap['lastName'] ?? nameMap['family_name'] ?? '')
        .toString()
        .trim();
    final combined = [first, last].where((s) => s.isNotEmpty).join(' ').trim();
    return combined.isEmpty ? null : combined;
  }

  static bool _isPrivateRelayEmail(String email) {
    final lower = email.trim().toLowerCase();
    return lower.endsWith('@privaterelay.appleid.com') ||
        lower.endsWith('@private.icloud.com');
  }

  static bool _isCancellation(FirebaseAuthException e) {
    final code = e.code.toLowerCase();
    if (code == 'canceled' ||
        code == 'cancelled' ||
        code == 'web-context-cancelled' ||
        code == 'user-canceled') {
      return true;
    }
    final msg = (e.message ?? '').toLowerCase();
    return msg.contains('canceled') || msg.contains('cancelled');
  }

  String _friendlyError(FirebaseAuthException e) => switch (e.code) {
    'operation-not-allowed' =>
      'Sign in with Apple is not enabled for this app yet.',
    'account-exists-with-different-credential' => 'An account already exists with the same email using a different sign-in method.',
    'network-request-failed' =>
      'Network error. Please check your internet connection and try again.',
    _ => e.message ?? 'Apple sign-in failed (${e.code}).',
  };

  Future<AuthUser> _fromFirebaseUser(
    User user, {
    Map<String, dynamic>? profile,
  }) async {
    final email = (user.email ?? '').trim().toLowerCase();
    var display = (user.displayName ?? '').trim();
    if (display.isEmpty) {
      final fromProfile = _extractProfileName(profile);
      if (fromProfile != null && fromProfile.isNotEmpty) {
        display = fromProfile;
        // Persist first-sign-in name to Firebase profile because Apple only
        // provides fullName on the initial authorization.
        try {
          await user
              .updateDisplayName(display)
              .timeout(const Duration(seconds: 5));
        } catch (_) {}
      }
    }
    if (display.isEmpty) {
      if (email.isNotEmpty && !_isPrivateRelayEmail(email)) {
        final localPart = email.split('@').first.trim();
        display = localPart.isNotEmpty
            ? '${localPart[0].toUpperCase()}${localPart.substring(1)}'
            : _fallbackDisplayName;
      } else {
        display = _fallbackDisplayName;
      }
    }
    return AuthUser(
      id: user.uid,
      email: email,
      displayName: display,
      photoUrl: user.photoURL,
      provider: 'apple',
    );
  }

  @override
  Future<AuthUser?> signIn() async {
    if (!isAppleSignInPlatform) {
      throw StateError(
        'Sign in with Apple is only available on Apple devices.',
      );
    }
    if (Firebase.apps.isEmpty) {
      throw StateError('Firebase is not initialized.');
    }
    final provider = AppleAuthProvider()
      ..addScope('email')
      ..addScope('name');
    try {
      final userCred = await FirebaseAuth.instance.signInWithProvider(provider);
      final fbUser = userCred.user;
      if (fbUser == null) return null;
      return await _fromFirebaseUser(
        fbUser,
        profile: userCred.additionalUserInfo?.profile,
      );
    } on FirebaseAuthException catch (e) {
      if (_isCancellation(e)) return null;
      throw StateError(_friendlyError(e));
    }
  }

  @override
  Future<String?> reauthenticateForRevocation() async {
    if (!isAppleSignInPlatform || Firebase.apps.isEmpty) return '';
    final fbUser = FirebaseAuth.instance.currentUser;
    if (fbUser == null) return '';
    final provider = AppleAuthProvider();
    try {
      final cred = await fbUser.reauthenticateWithProvider(provider);
      return cred.additionalUserInfo?.authorizationCode ?? '';
    } on FirebaseAuthException catch (e) {
      if (_isCancellation(e)) return null;
      throw StateError(_friendlyError(e));
    }
  }

  @override
  Future<void> revokeAuthorizationCode(String authorizationCode) async {
    if (!isAppleSignInPlatform ||
        Firebase.apps.isEmpty ||
        authorizationCode.isEmpty) {
      return;
    }
    await FirebaseAuth.instance
        .revokeTokenWithAuthorizationCode(authorizationCode)
        .timeout(const Duration(seconds: 10));
  }

  @override
  Future<void> signOut() async {
    if (Firebase.apps.isNotEmpty) {
      try {
        await FirebaseAuth.instance.signOut().timeout(
          const Duration(seconds: 3),
        );
      } catch (_) {}
    }
  }
}

/// Fallback local adapter used when unit tests construct [AuthNotifier]
/// directly without overriding [AppleAuthAdapter].
class _FallbackLocalAppleAuthAdapter implements AppleAuthAdapter {
  @override
  Future<AuthUser?> signIn() async => null;

  @override
  Future<String?> reauthenticateForRevocation() async => '';

  @override
  Future<void> revokeAuthorizationCode(String authorizationCode) async {}

  @override
  Future<void> signOut() async {}
}

final googleAuthAdapterProvider = Provider<GoogleAuthAdapter>((ref) {
  return GoogleSignInAdapter();
});

final emailAuthAdapterProvider = Provider<EmailAuthAdapter>((ref) {
  return FirebaseEmailAuthAdapter();
});

final appleAuthAdapterProvider = Provider<AppleAuthAdapter>((ref) {
  return FirebaseAppleAuthAdapter();
});

final authProvider = StateNotifierProvider<AuthNotifier, AuthState>((ref) {
  final db = ref.watch(appDatabaseProvider);
  return AuthNotifier(
    ref.watch(googleAuthAdapterProvider),
    emailAdapter: ref.watch(emailAuthAdapterProvider),
    appleAdapter: ref.watch(appleAuthAdapterProvider),
    onUserAuthenticated: (user, {previousUserId}) async {
      if (previousUserId != null && previousUserId != user.id) {
        await clearHomeWidgetData();
      }
      db.currentUserId = user.id;
      if (previousUserId != null && previousUserId != user.id) {
        await db.claimLocalDataForUser(
          user.id,
          previousUserId: previousUserId,
          claimLocalEmailRecords:
              user.provider == 'google' || user.provider == 'apple',
        );
      }
    },
    onBeforeSignOut: (userId) async {
      return ref.read(firestoreSyncProvider).flushBeforeSignOut(userId);
    },
    onSignedOut: () async {
      db.currentUserId = null;
      clearDecodedPhotoMemoryCaches();
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('household_sharing_v1');
      await prefs.remove('household_notifications_v1');
      unawaited(clearHomeWidgetData());
    },
    onPurgeUserData: (userId) async {
      await db.clearLocalDataForUser(userId);
    },
  );
});

/// Manages Google and Email sign-in state, email verification, local metadata
/// persistence, offline re-login cache, and ownership handoff for sync.
class AuthNotifier extends StateNotifier<AuthState> {
  AuthNotifier(
    this._adapter, {
    EmailAuthAdapter? emailAdapter,
    AppleAuthAdapter? appleAdapter,
    this.onUserAuthenticated,
    this.onBeforeSignOut,
    this.onSignedOut,
    this.onPurgeUserData,
  }) : _emailAdapter = emailAdapter ?? _FallbackLocalEmailAuthAdapter(),
       _appleAdapter = appleAdapter ?? _FallbackLocalAppleAuthAdapter(),
       super(const AuthState()) {
    _ready = _restore();
  }

  static const String _storageKey = 'auth_user_v1';
  static const String _linkedEmailStorageKey = 'auth_linked_email_v1';
  static const String _knownUsersStorageKey = 'auth_known_users_v1';

  /// Days an account stays restorable after the user requests deletion.
  /// Keep in sync with the deletion copy in `AppStrings` and the web page.
  static const int deletionGraceDays = 30;

  final GoogleAuthAdapter _adapter;
  final EmailAuthAdapter _emailAdapter;
  final AppleAuthAdapter _appleAdapter;
  final Future<void> Function(AuthUser user, {String? previousUserId})?
  onUserAuthenticated;
  final Future<bool> Function(String userId)? onBeforeSignOut;
  final FutureOr<void> Function()? onSignedOut;
  final Future<void> Function(String userId)? onPurgeUserData;
  late final Future<void> _ready;
  bool _userActed = false;

  /// Completes once cached user restoration finishes.
  Future<void> get ready => _ready;

  Future<void> _restore() async {
    try {
      if (Firebase.apps.isNotEmpty) {
        final fbUser = FirebaseAuth.instance.currentUser;
        if (fbUser != null && !fbUser.emailVerified) {
          final isEmailOnly = fbUser.providerData.any(
            (info) => info.providerId == 'password',
          );
          if (isEmailOnly && mounted && !_userActed) {
            state = AuthState(
              pendingVerificationEmail: fbUser.email,
              isInitialized: true,
            );
            return;
          }
        }
      }

      var restoredNonGoogleUser = false;
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      if (raw != null && raw.isNotEmpty && !_userActed) {
        final decoded = jsonDecode(raw) as Map<String, dynamic>;
        final cached = _applyCustomDisplayName(
          prefs,
          AuthUser.fromMetadataJson(decoded),
        );
        if (cached.id.isNotEmpty && mounted && !_userActed) {
          restoredNonGoogleUser = cached.provider != 'google';
          await onUserAuthenticated?.call(cached);
          if (!mounted || _userActed) return;
          state = state.copyWith(
            user: cached,
            isInitialized: true,
            signedOut: false,
          );
        }
      }
      if (!restoredNonGoogleUser) {
        // Offline, silent sign-in can stall; the cached user is already active.
        final silent = await _adapter.signInSilently().timeout(
          const Duration(seconds: 8),
          onTimeout: () => null,
        );
        if (silent != null && mounted && !_userActed) {
          final effectiveSilent = _applyCustomDisplayName(prefs, silent);
          await prefs.setString(
            _storageKey,
            jsonEncode(effectiveSilent.toMetadataJson()),
          );
          await _rememberKnownUser(prefs, effectiveSilent);
          await onUserAuthenticated?.call(effectiveSilent);
          if (!mounted || _userActed) return;
          state = state.copyWith(
            user: effectiveSilent,
            isInitialized: true,
            signedOut: false,
          );
        }
      }
    } catch (_) {
      // Silent restore failure stays non-fatal; cached display profile remains.
    } finally {
      if (mounted && !state.isInitialized) {
        state = state.copyWith(isInitialized: true);
      }
    }
  }

  /// Attempts to silently re-establish a live Firebase session when connectivity
  /// returns after an offline sign-in.
  Future<void> ensureFirebaseSessionForUser(String userId) async {
    if (userId.isEmpty || Firebase.apps.isEmpty) return;
    if (FirebaseAuth.instance.currentUser?.uid == userId) return;
    final current = state.user;
    if (current == null || current.id != userId) return;
    if (current.provider == 'google') {
      try {
        await _adapter.signInSilently().timeout(const Duration(seconds: 6));
      } catch (_) {}
    }
  }

  Future<void> _completeSignIn(
    AuthUser user, {
    String? previousUserId,
    String? emailPasswordForOfflineCache,
    bool isOfflineLogin = false,
  }) async {
    if (!isOfflineLogin) {
      await _cancelPendingDeletion(user.id);
    }
    final prefs = await SharedPreferences.getInstance();
    if (user.provider == 'apple' && user.id.isNotEmpty) {
      final existingCustom = prefs
          .getString(_customDisplayNameKey(user.id))
          ?.trim();
      final incomingName = user.displayName.trim();
      final isMeaningfulName =
          incomingName.isNotEmpty &&
          incomingName != FirebaseAppleAuthAdapter._fallbackDisplayName &&
          incomingName.toLowerCase() != user.email.trim().toLowerCase();
      if ((existingCustom == null || existingCustom.isEmpty) &&
          isMeaningfulName) {
        await prefs.setString(_customDisplayNameKey(user.id), incomingName);
      }
    }
    final effectiveUser = _applyCustomDisplayName(prefs, user);
    await prefs.setString(
      _storageKey,
      jsonEncode(effectiveUser.toMetadataJson()),
    );
    await _rememberKnownUser(
      prefs,
      effectiveUser,
      emailPassword: emailPasswordForOfflineCache,
    );
    await onUserAuthenticated?.call(
      effectiveUser,
      previousUserId: previousUserId,
    );
    if (!mounted) return;
    state = AuthState(user: effectiveUser, isInitialized: true);
  }

  /// Removes the pending-deletion marker for [userId], if one exists.
  Future<void> _cancelPendingDeletion(String userId) async {
    if (Firebase.apps.isEmpty) return;
    final fbUser = FirebaseAuth.instance.currentUser;
    if (fbUser == null || fbUser.uid != userId) return;
    final ref = FirebaseFirestore.instance
        .collection('accountDeletions')
        .doc(userId);
    try {
      final snap = await ref.get().timeout(const Duration(seconds: 6));
      if (snap.exists) await ref.delete();
    } on TimeoutException {
      debugPrint('accountDeletions check skipped: offline timeout');
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied' ||
          e.code == 'unavailable' ||
          e.code == 'deadline-exceeded') {
        debugPrint('accountDeletions check skipped: ${e.code}');
        return;
      }
      rethrow;
    }
  }

  /// Starts the [deletionGraceDays]-day deletion period for the signed-in
  /// account, then signs the user out. A server-side job is expected to erase
  /// the data once the period has passed (see `accountDeletions` in
  /// firestore.rules). Returns false and sets [AuthState.errorMessage] if the
  /// request could not be recorded.
  Future<bool> requestAccountDeletion() async {
    _userActed = true;
    await _ready;
    if (!mounted) return false;
    final user = state.user;
    if (user == null) return false;

    state = state.copyWith(isLoading: true, clearError: true);
    // Unsynced changes must reach the server, or a restore would lose them.
    var backedUp = false;
    try {
      final flush = onBeforeSignOut;
      backedUp =
          flush == null ||
          await flush(
            user.id,
          ).timeout(const Duration(seconds: 20), onTimeout: () => false);
    } catch (_) {}
    if (!mounted) return false;
    try {
      final fbUser = Firebase.apps.isEmpty
          ? null
          : FirebaseAuth.instance.currentUser;
      if (fbUser == null || fbUser.uid != user.id) {
        throw StateError(
          'Deleting an account needs an internet connection and an active '
          'sign-in. Please sign in again and retry.',
        );
      }
      final isAppleAccount =
          user.provider == 'apple' ||
          fbUser.providerData.any((info) => info.providerId == 'apple.com');
      String? appleAuthCode;
      if (isAppleAccount) {
        appleAuthCode = await _appleAdapter.reauthenticateForRevocation();
        if (!mounted) return false;
        if (appleAuthCode == null) {
          // User canceled the Apple confirmation sheet; abort deletion quietly.
          state = state.copyWith(isLoading: false, clearError: true);
          return false;
        }
      }
      // A transaction (unlike a plain set) is never queued while offline, so the
      // request is either recorded now or fails. It cannot be flushed later,
      // after the user has already been signed out.
      final deletionRef = FirebaseFirestore.instance
          .collection('accountDeletions')
          .doc(user.id);
      await FirebaseFirestore.instance.runTransaction((tx) async {
        tx.set(deletionRef, {
          'userId': user.id,
          'email': user.email,
          'requestedAt': FieldValue.serverTimestamp(),
        });
      }, timeout: const Duration(seconds: 15));
      if (isAppleAccount && appleAuthCode != null && appleAuthCode.isNotEmpty) {
        try {
          await _appleAdapter.revokeAuthorizationCode(appleAuthCode);
        } catch (e) {
          debugPrint('Apple token revocation failed: $e');
        }
      }
    } on FirebaseException catch (e) {
      if (!mounted) return false;
      final offline = e.code == 'unavailable' || e.code == 'deadline-exceeded';
      state = state.copyWith(
        isLoading: false,
        errorMessage: offline
            ? 'You are offline. Connect to the internet to delete your account.'
            : _cleanError(e),
      );
      return false;
    } catch (e) {
      if (!mounted) return false;
      state = state.copyWith(isLoading: false, errorMessage: _cleanError(e));
      return false;
    }

    // Keep the local copy if the backup did not finish.
    await signOut(skipFlush: true, purgeLocalUserData: backedUp);
    return true;
  }

  /// Registers a new email/password account and sends a verification email.
  Future<bool> registerWithEmail({
    required String email,
    required String password,
  }) async {
    _userActed = true;
    await _ready;
    if (!mounted) return false;

    final previousUserId = state.user?.id;
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final result = await _emailAdapter.registerWithEmail(
        email: email,
        password: password,
      );
      if (!mounted) return false;

      if (!result.needsVerification && result.user != null) {
        await _completeSignIn(result.user!, previousUserId: previousUserId);
        return true;
      }

      state = AuthState(
        pendingVerificationEmail: result.email ?? email.trim().toLowerCase(),
        isInitialized: true,
      );
      return true;
    } catch (e) {
      if (!mounted) return false;
      state = state.copyWith(isLoading: false, errorMessage: _cleanError(e));
      return false;
    }
  }

  /// Signs in with an email address and password. Unverified accounts are routed
  /// to the email verification gate instead of entering the app. When offline,
  /// allows signing back into an account previously verified on this device.
  Future<bool> signInWithEmail({
    required String email,
    required String password,
  }) async {
    _userActed = true;
    await _ready;
    if (!mounted) return false;

    final previousUserId = state.user?.id;
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final result = await _emailAdapter.signInWithEmail(
        email: email,
        password: password,
      );
      if (!mounted) return false;

      if (result.needsVerification || result.user == null) {
        state = AuthState(
          pendingVerificationEmail: result.email ?? email.trim().toLowerCase(),
          isInitialized: true,
        );
        return false;
      }

      await _completeSignIn(
        result.user!,
        previousUserId: previousUserId,
        emailPasswordForOfflineCache: password,
      );
      return true;
    } catch (e) {
      if (!mounted) return false;
      if (_isOfflineAuthError(e)) {
        final offlineOutcome = await _tryOfflineEmailSignIn(
          email: email,
          password: password,
        );
        if (!mounted) return false;
        if (offlineOutcome.user != null) {
          await _completeSignIn(
            offlineOutcome.user!,
            previousUserId: previousUserId,
            isOfflineLogin: true,
          );
          return true;
        }
        if (offlineOutcome.wrongPassword) {
          state = state.copyWith(
            isLoading: false,
            errorMessage: 'Incorrect email or password.',
          );
          return false;
        }
        state = state.copyWith(
          isLoading: false,
          errorMessage: 'You are offline. Connect to the internet to sign in to this account for the first time.',
        );
        return false;
      }
      state = state.copyWith(isLoading: false, errorMessage: _cleanError(e));
      return false;
    }
  }

  /// Polls or checks whether the user clicked the verification link in their
  /// email. When verified, automatically activates and signs the user in.
  Future<bool> checkEmailVerification({
    bool showNotVerifiedError = false,
    String? notVerifiedMessage,
  }) async {
    await _ready;
    if (!mounted || state.pendingVerificationEmail == null) return false;

    if (showNotVerifiedError) {
      state = state.copyWith(isLoading: true, clearError: true);
    }

    try {
      final verifiedUser = await _emailAdapter.checkEmailVerified();
      if (!mounted) return false;

      if (verifiedUser != null) {
        await _completeSignIn(verifiedUser);
        return true;
      }

      if (showNotVerifiedError) {
        state = state.copyWith(
          isLoading: false,
          errorMessage: notVerifiedMessage ?? 'Email not verified yet. Please click the link in your inbox first.',
        );
      }
      return false;
    } catch (e) {
      if (!mounted) return false;
      if (showNotVerifiedError) {
        state = state.copyWith(isLoading: false, errorMessage: _cleanError(e));
      }
      return false;
    }
  }

  /// Sends Firebase's password-reset email for an Email/Password account.
  /// A missing account is treated as success to avoid exposing registered emails.
  Future<bool> sendPasswordResetEmail({required String email}) async {
    _userActed = true;
    await _ready;
    if (!mounted) return false;

    state = state.copyWith(isLoading: true, clearError: true);
    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(
        email: email.trim().toLowerCase(),
      );
      if (!mounted) return false;
      state = state.copyWith(isLoading: false, clearError: true);
      return true;
    } on FirebaseAuthException catch (e) {
      if (!mounted) return false;
      if (e.code == 'user-not-found') {
        state = state.copyWith(isLoading: false, clearError: true);
        return true;
      }
      final message = switch (e.code) {
        'invalid-email' => 'Please enter a valid email address.',
        'too-many-requests' =>
          'Too many attempts. Please wait a moment and try again.',
        'network-request-failed' =>
          'Network error. Check your connection and try again.',
        _ => 'Could not send the reset email. Please try again.',
      };
      state = state.copyWith(isLoading: false, errorMessage: message);
      return false;
    } catch (_) {
      if (!mounted) return false;
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'Could not send the reset email. Please try again.',
      );
      return false;
    }
  }

  Future<bool> resendVerificationEmail() async {
    await _ready;
    if (!mounted) return false;

    state = state.copyWith(isLoading: true, clearError: true);
    try {
      await _emailAdapter.resendVerificationEmail();
      if (!mounted) return true;
      state = state.copyWith(isLoading: false, clearError: true);
      return true;
    } catch (e) {
      if (!mounted) return false;
      state = state.copyWith(isLoading: false, errorMessage: _cleanError(e));
      return false;
    }
  }

  Future<void> cancelPendingVerification() async {
    await _ready;
    if (!mounted) return;
    try {
      await _emailAdapter.signOut();
    } catch (_) {}
    state = const AuthState(isInitialized: true);
  }

  /// Launches Google Sign-In. Cancelling the picker leaves state unchanged without error.
  /// When offline, falls back to a Google account previously authenticated on this device.
  Future<bool> signInWithGoogle() async {
    _userActed = true;
    await _ready;
    if (!mounted) return false;

    final previousUserId = state.user?.id;
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final signedInUser = await _adapter.signIn();
      if (!mounted) return false;

      if (signedInUser == null) {
        state = state.copyWith(isLoading: false);
        return false;
      }

      await _completeSignIn(signedInUser, previousUserId: previousUserId);
      return true;
    } catch (e) {
      if (!mounted) return false;
      if (_isOfflineAuthError(e)) {
        final offlineGoogleUser = await _findOfflineGoogleUser();
        if (!mounted) return false;
        if (offlineGoogleUser != null) {
          await _completeSignIn(
            offlineGoogleUser,
            previousUserId: previousUserId,
            isOfflineLogin: true,
          );
          return true;
        }
        state = state.copyWith(
          isLoading: false,
          errorMessage: 'You are offline. Connect to the internet to sign in with Google for the first time.',
        );
        return false;
      }
      state = state.copyWith(isLoading: false, errorMessage: _cleanError(e));
      return false;
    }
  }

  /// Launches native Sign in with Apple (Apple devices only). Cancelling the
  /// Apple sheet leaves state unchanged without error. When offline, falls back
  /// to an Apple account previously authenticated on this device.
  Future<bool> signInWithApple() async {
    _userActed = true;
    await _ready;
    if (!mounted) return false;

    final previousUserId = state.user?.id;
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final signedInUser = await _appleAdapter.signIn();
      if (!mounted) return false;

      if (signedInUser == null) {
        state = state.copyWith(isLoading: false);
        return false;
      }

      await _completeSignIn(signedInUser, previousUserId: previousUserId);
      return true;
    } catch (e) {
      if (!mounted) return false;
      if (_isOfflineAuthError(e)) {
        final offlineAppleUser = await _findOfflineProviderUser('apple');
        if (!mounted) return false;
        if (offlineAppleUser != null) {
          await _completeSignIn(
            offlineAppleUser,
            previousUserId: previousUserId,
            isOfflineLogin: true,
          );
          return true;
        }
        state = state.copyWith(
          isLoading: false,
          errorMessage: 'You are offline. Connect to the internet to sign in with Apple for the first time.',
        );
        return false;
      }
      state = state.copyWith(isLoading: false, errorMessage: _cleanError(e));
      return false;
    }
  }

  /// Links a Google account to an active email session and migrates all local
  /// records to the Google user ID for sync without losing existing data.
  Future<bool> linkGoogleAccount() async {
    _userActed = true;
    await _ready;
    if (!mounted) return false;

    final previousUser = state.user;
    final previousUserId = previousUser?.id;
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final googleUser = await _adapter.signIn();
      if (!mounted) return false;

      if (googleUser == null) {
        state = state.copyWith(isLoading: false);
        return false;
      }

      if (previousUser != null && previousUser.provider == 'email') {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(
          _linkedEmailStorageKey,
          jsonEncode(previousUser.toMetadataJson()),
        );
      }

      await _completeSignIn(googleUser, previousUserId: previousUserId);
      return true;
    } catch (e) {
      if (!mounted) return false;
      state = state.copyWith(isLoading: false, errorMessage: _cleanError(e));
      return false;
    }
  }

  /// Unlinks the Google account while keeping all local data intact.
  ///
  /// If this Google session was linked from an Email account on this device,
  /// restores the Email session and migrates local records back to its user ID;
  /// otherwise disconnects Google and returns to the sign-in screen.
  Future<void> unlinkGoogleAccount() async {
    _userActed = true;
    await _ready;
    if (!mounted) return;
    final currentUser = state.user;
    if (currentUser == null || currentUser.provider != 'google') return;

    final previousGoogleId = currentUser.id;
    state = state.copyWith(isLoading: true, clearError: true);

    if (Firebase.apps.isNotEmpty) {
      try {
        await FirebaseAuth.instance.currentUser?.unlink('google.com');
      } catch (_) {
        // Ignore if Google wasn't linked as a Firebase provider on this device.
      }
    }

    try {
      await _adapter.signOut();
    } catch (_) {
      // Clear local Google link even if Google signOut throws offline.
    }

    final prefs = await SharedPreferences.getInstance();
    final linkedEmailRaw = prefs.getString(_linkedEmailStorageKey);
    AuthUser? restoredEmailUser;
    if (linkedEmailRaw != null && linkedEmailRaw.isNotEmpty) {
      try {
        restoredEmailUser = AuthUser.fromMetadataJson(
          jsonDecode(linkedEmailRaw) as Map<String, dynamic>,
        );
      } catch (_) {
        // Ignore corrupt cached link metadata and fall back to signed-out.
      }
    }

    await prefs.remove(_linkedEmailStorageKey);
    if (restoredEmailUser != null) {
      await _completeSignIn(
        restoredEmailUser,
        previousUserId: previousGoogleId,
      );
      return;
    }

    await _clearUserPrefs(prefs);
    await onSignedOut?.call();
    if (!mounted) return;
    state = const AuthState(isInitialized: true, signedOut: true);
  }

  static Future<void> _clearUserPrefs(
    SharedPreferences prefs, {
    String? purgeUserId,
  }) async {
    await prefs.remove(_storageKey);
    await prefs.remove(_linkedEmailStorageKey);
    if (purgeUserId != null && purgeUserId.isNotEmpty) {
      await prefs.remove('selected_household_$purgeUserId');
      await prefs.remove('pet_order_$purgeUserId');
      await prefs.remove('pet_order_v1');
      await _forgetKnownUser(prefs, purgeUserId);
    }
  }

  Future<void> signOut({
    bool skipFlush = false,
    bool purgeLocalUserData = false,
  }) async {
    _userActed = true;
    await _ready.timeout(const Duration(seconds: 2), onTimeout: () {});
    if (!mounted) return;

    final currentUser = state.user;
    final isGoogleProvider = currentUser?.provider == 'google';
    final isAppleProvider = currentUser?.provider == 'apple';
    state = state.copyWith(isLoading: true, clearError: true);

    try {
      if (!skipFlush && currentUser != null && onBeforeSignOut != null) {
        // Best-effort flush when online; when offline, local SQLite records for
        // currentUser remain intact and will sync on next sign-in.
        try {
          await onBeforeSignOut!(currentUser.id)
              .timeout(const Duration(seconds: 3), onTimeout: () => false);
        } catch (_) {}
        if (!mounted) return;
      }

      if (isGoogleProvider) {
        try {
          await _adapter.signOut().timeout(const Duration(seconds: 4));
        } catch (_) {
          // Clear local session even if provider signOut throws or stalls offline.
        }
      } else if (isAppleProvider) {
        try {
          await _appleAdapter.signOut().timeout(const Duration(seconds: 4));
        } catch (_) {}
      } else {
        try {
          await _emailAdapter.signOut().timeout(const Duration(seconds: 4));
        } catch (_) {}
      }

      final prefs = await SharedPreferences.getInstance();
      await _clearUserPrefs(
        prefs,
        purgeUserId: purgeLocalUserData ? currentUser?.id : null,
      );
      if (purgeLocalUserData &&
          currentUser != null &&
          onPurgeUserData != null) {
        try {
          await onPurgeUserData!(currentUser.id);
        } catch (_) {}
      }
      try {
        await onSignedOut?.call();
      } catch (_) {}
    } finally {
      if (mounted) {
        state = const AuthState(isInitialized: true, signedOut: true);
      }
    }
  }

  static bool _isOfflineAuthError(Object error) {
    if (error is TimeoutException) return true;
    if (error is FirebaseException) {
      const offlineCodes = {
        'network-request-failed',
        'unavailable',
        'deadline-exceeded',
      };
      if (offlineCodes.contains(error.code)) return true;
    }
    final lower = error.toString().toLowerCase();
    return lower.contains('network-request-failed') ||
        lower.contains('network_error') ||
        lower.contains('socketexception') ||
        lower.contains('failed host lookup') ||
        lower.contains('unavailable') ||
        lower.contains('network is unreachable') ||
        lower.contains('connection failed') ||
        lower.contains('timed out');
  }

  static Map<String, dynamic> _readKnownUsersMap(SharedPreferences prefs) {
    final raw = prefs.getString(_knownUsersStorageKey);
    if (raw == null || raw.isEmpty) return <String, dynamic>{};
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map<String, dynamic> ? decoded : <String, dynamic>{};
    } catch (_) {
      return <String, dynamic>{};
    }
  }

  static Future<void> _rememberKnownUser(
    SharedPreferences prefs,
    AuthUser user, {
    String? emailPassword,
  }) async {
    if (user.id.isEmpty) return;
    final map = _readKnownUsersMap(prefs);
    final prev = map[user.id] is Map<String, dynamic>
        ? map[user.id] as Map<String, dynamic>
        : const <String, dynamic>{};
    var salt = prev['passwordSalt'] as String?;
    var hash = prev['passwordHash'] as String?;
    if (emailPassword != null && emailPassword.isNotEmpty) {
      salt = _generateSalt();
      hash = _sha256Hex('$salt:$emailPassword');
    }
    final entry = <String, dynamic>{
      'user': user.toMetadataJson(),
      'updatedAt': DateTime.now().millisecondsSinceEpoch,
    };
    if (salt != null) entry['passwordSalt'] = salt;
    if (hash != null) entry['passwordHash'] = hash;
    map[user.id] = entry;
    await prefs.setString(_knownUsersStorageKey, jsonEncode(map));
  }

  static Future<void> _forgetKnownUser(
    SharedPreferences prefs,
    String userId,
  ) async {
    final map = _readKnownUsersMap(prefs);
    if (map.remove(userId) != null) {
      await prefs.setString(_knownUsersStorageKey, jsonEncode(map));
    }
  }

  static Future<({AuthUser? user, bool wrongPassword})> _tryOfflineEmailSignIn({
    required String email,
    required String password,
  }) async {
    final normalized = email.trim().toLowerCase();
    final prefs = await SharedPreferences.getInstance();
    final map = _readKnownUsersMap(prefs);
    for (final entry in map.values) {
      if (entry is! Map<String, dynamic>) continue;
      final userRaw = entry['user'];
      if (userRaw is! Map<String, dynamic>) continue;
      final candidate = AuthUser.fromMetadataJson(userRaw);
      if (candidate.provider != 'email' ||
          candidate.email.trim().toLowerCase() != normalized) {
        continue;
      }
      final salt = entry['passwordSalt'] as String?;
      final expectedHash = entry['passwordHash'] as String?;
      if (salt == null || expectedHash == null) {
        return (user: null, wrongPassword: false);
      }
      final actualHash = _sha256Hex('$salt:$password');
      if (actualHash == expectedHash) {
        return (user: candidate, wrongPassword: false);
      }
      return (user: null, wrongPassword: true);
    }
    return (user: null, wrongPassword: false);
  }

  static Future<AuthUser?> _findOfflineGoogleUser() =>
      _findOfflineProviderUser('google');

  static Future<AuthUser?> _findOfflineProviderUser(String provider) async {
    final prefs = await SharedPreferences.getInstance();
    final map = _readKnownUsersMap(prefs);
    AuthUser? bestUser;
    var bestTimestamp = -1;
    for (final entry in map.values) {
      if (entry is! Map<String, dynamic>) continue;
      final userRaw = entry['user'];
      if (userRaw is! Map<String, dynamic>) continue;
      final candidate = AuthUser.fromMetadataJson(userRaw);
      if (candidate.provider != provider || candidate.id.isEmpty) continue;
      final ts = (entry['updatedAt'] as num?)?.toInt() ?? 0;
      if (ts >= bestTimestamp) {
        bestTimestamp = ts;
        bestUser = candidate;
      }
    }
    return bestUser;
  }

  static String _generateSalt() {
    final rng = Random.secure();
    final bytes = List<int>.generate(16, (_) => rng.nextInt(256));
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  static String _sha256Hex(String input) {
    const k = <int>[
      0x428a2f98,
      0x71374491,
      0xb5c0fbcf,
      0xe9b5dba5,
      0x3956c25b,
      0x59f111f1,
      0x923f82a4,
      0xab1c5ed5,
      0xd807aa98,
      0x12835b01,
      0x243185be,
      0x550c7dc3,
      0x72be5d74,
      0x80deb1fe,
      0x9bdc06a7,
      0xc19bf174,
      0xe49b69c1,
      0xefbe4786,
      0x0fc19dc6,
      0x240ca1cc,
      0x2de92c6f,
      0x4a7484aa,
      0x5cb0a9dc,
      0x76f988da,
      0x983e5152,
      0xa831c66d,
      0xb00327c8,
      0xbf597fc7,
      0xc6e00bf3,
      0xd5a79147,
      0x06ca6351,
      0x14292967,
      0x27b70a85,
      0x2e1b2138,
      0x4d2c6dfc,
      0x53380d13,
      0x650a7354,
      0x766a0abb,
      0x81c2c92e,
      0x92722c85,
      0xa2bfe8a1,
      0xa81a664b,
      0xc24b8b70,
      0xc76c51a3,
      0xd192e819,
      0xd6990624,
      0xf40e3585,
      0x106aa070,
      0x19a4c116,
      0x1e376c08,
      0x2748774c,
      0x34b0bcb5,
      0x391c0cb3,
      0x4ed8aa4a,
      0x5b9cca4f,
      0x682e6ff3,
      0x748f82ee,
      0x78a5636f,
      0x84c87814,
      0x8cc70208,
      0x90befffa,
      0xa4506ceb,
      0xbef9a3f7,
      0xc67178f2,
    ];
    int rotr(int x, int n) =>
        ((x & 0xffffffff) >>> n) | ((x << (32 - n)) & 0xffffffff);

    final msg = utf8.encode(input);
    final bitLen = msg.length * 8;
    final padLen = ((msg.length + 9 + 63) ~/ 64) * 64;
    final padded = Uint8List(padLen)..setAll(0, msg);
    padded[msg.length] = 0x80;
    final bd = ByteData.sublistView(padded);
    bd.setUint32(padLen - 8, (bitLen ~/ 0x100000000) & 0xffffffff);
    bd.setUint32(padLen - 4, bitLen & 0xffffffff);

    var h0 = 0x6a09e667;
    var h1 = 0xbb67ae85;
    var h2 = 0x3c6ef372;
    var h3 = 0xa54ff53a;
    var h4 = 0x510e527f;
    var h5 = 0x9b05688c;
    var h6 = 0x1f83d9ab;
    var h7 = 0x5be0cd19;
    final w = Uint32List(64);

    for (var offset = 0; offset < padLen; offset += 64) {
      for (var i = 0; i < 16; i++) {
        w[i] = bd.getUint32(offset + i * 4);
      }
      for (var i = 16; i < 64; i++) {
        final s0 = rotr(w[i - 15], 7) ^ rotr(w[i - 15], 18) ^ (w[i - 15] >>> 3);
        final s1 = rotr(w[i - 2], 17) ^ rotr(w[i - 2], 19) ^ (w[i - 2] >>> 10);
        w[i] = (w[i - 16] + s0 + w[i - 7] + s1) & 0xffffffff;
      }
      var a = h0, b = h1, c = h2, d = h3, e = h4, f = h5, g = h6, h = h7;
      for (var i = 0; i < 64; i++) {
        final s1 = rotr(e, 6) ^ rotr(e, 11) ^ rotr(e, 25);
        final ch = (e & f) ^ ((~e) & g);
        final temp1 = (h + s1 + ch + k[i] + w[i]) & 0xffffffff;
        final s0 = rotr(a, 2) ^ rotr(a, 13) ^ rotr(a, 22);
        final maj = (a & b) ^ (a & c) ^ (b & c);
        final temp2 = (s0 + maj) & 0xffffffff;
        h = g;
        g = f;
        f = e;
        e = (d + temp1) & 0xffffffff;
        d = c;
        c = b;
        b = a;
        a = (temp1 + temp2) & 0xffffffff;
      }
      h0 = (h0 + a) & 0xffffffff;
      h1 = (h1 + b) & 0xffffffff;
      h2 = (h2 + c) & 0xffffffff;
      h3 = (h3 + d) & 0xffffffff;
      h4 = (h4 + e) & 0xffffffff;
      h5 = (h5 + f) & 0xffffffff;
      h6 = (h6 + g) & 0xffffffff;
      h7 = (h7 + h) & 0xffffffff;
    }

    return [
      h0,
      h1,
      h2,
      h3,
      h4,
      h5,
      h6,
      h7,
    ].map((v) => v.toRadixString(16).padLeft(8, '0')).join();
  }

  static String _customDisplayNameKey(String userId) =>
      'auth_display_name_$userId';

  static AuthUser _applyCustomDisplayName(
    SharedPreferences prefs,
    AuthUser user,
  ) {
    if (user.id.isEmpty) return user;
    final custom = prefs.getString(_customDisplayNameKey(user.id))?.trim();
    if (custom != null && custom.isNotEmpty) {
      return user.copyWith(displayName: custom);
    }
    return user;
  }

  /// Updates the signed-in user's in-app display name, persists it locally,
  /// and best-effort mirrors it to Firebase Auth.
  Future<bool> updateDisplayName(String newName) async {
    await _ready;
    if (!mounted) return false;
    final current = state.user;
    final trimmed = newName.trim();
    if (current == null || trimmed.isEmpty) return false;

    final updated = current.copyWith(displayName: trimmed);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_customDisplayNameKey(current.id), trimmed);
    await prefs.setString(_storageKey, jsonEncode(updated.toMetadataJson()));

    final knownRaw = prefs.getString('auth_known_users_v1');
    if (knownRaw != null && knownRaw.isNotEmpty) {
      try {
        final decoded = jsonDecode(knownRaw);
        if (decoded is Map<String, dynamic>) {
          final existing = decoded[current.id];
          if (existing is Map<String, dynamic>) {
            existing['user'] = updated.toMetadataJson();
            decoded[current.id] = existing;
            await prefs.setString('auth_known_users_v1', jsonEncode(decoded));
          }
        }
      } catch (_) {}
    }

    if (mounted) {
      state = state.copyWith(user: updated, clearError: true);
    }

    if (Firebase.apps.isNotEmpty) {
      final fbUser = FirebaseAuth.instance.currentUser;
      if (fbUser != null && fbUser.uid == current.id) {
        try {
          await fbUser
              .updateDisplayName(trimmed)
              .timeout(const Duration(seconds: 5));
        } catch (_) {}
      }
    }
    return true;
  }

  static String _cleanError(Object error) {
    final text = error.toString();
    const prefix = 'Bad state: ';
    return text.startsWith(prefix) ? text.substring(prefix.length) : text;
  }
}
