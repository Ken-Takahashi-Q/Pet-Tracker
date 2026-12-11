import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/local/database_providers.dart';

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

  AuthUser copyWith({
    String? idToken,
  }) {
    return AuthUser(
      id: id,
      email: email,
      displayName: displayName,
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
    this.errorMessage,
  });

  final AuthUser? user;
  final String? pendingVerificationEmail;
  final bool isLoading;
  final bool isInitialized;
  final String? errorMessage;

  bool get isSignedIn => user != null;

  AuthState copyWith({
    AuthUser? user,
    bool clearUser = false,
    String? pendingVerificationEmail,
    bool clearPendingVerification = false,
    bool? isLoading,
    bool? isInitialized,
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

/// Abstraction around Google Sign-In so auth flows are cleanly testable.
abstract class GoogleAuthAdapter {
  Future<AuthUser?> signIn();
  Future<AuthUser?> signInSilently();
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

  static const String _webClientId =
      String.fromEnvironment('GOOGLE_WEB_CLIENT_ID');
  static const String _iosClientId =
      String.fromEnvironment('GOOGLE_IOS_CLIENT_ID');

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
      final userCred =
          await FirebaseAuth.instance.signInWithCredential(credential);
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
      final userCred =
          await FirebaseAuth.instance.signInWithPopup(GoogleAuthProvider());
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
    if (kIsWeb && _webClientId.isEmpty) return null;
    final account = await _ensureClient().signInSilently();
    if (account == null) return null;
    return _toAuthUser(account);
  }

  @override
  Future<void> signOut() async {
    if (!kIsWeb && (!kIsWeb || _webClientId.isNotEmpty)) {
      await _ensureClient().signOut();
    }
    if (Firebase.apps.isNotEmpty) {
      await FirebaseAuth.instance.signOut();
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
        'user-not-found' =>
          'Incorrect email or password.',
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
      throw StateError('No pending verification session. Please sign in again.');
    }
    try {
      await current.sendEmailVerification();
    } on FirebaseAuthException catch (e) {
      throw StateError(_friendlyError(e));
    }
  }

  @override
  Future<void> signOut() async {
    await FirebaseAuth.instance.signOut();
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

final googleAuthAdapterProvider = Provider<GoogleAuthAdapter>((ref) {
  return GoogleSignInAdapter();
});

final emailAuthAdapterProvider = Provider<EmailAuthAdapter>((ref) {
  return FirebaseEmailAuthAdapter();
});

final authProvider = StateNotifierProvider<AuthNotifier, AuthState>((ref) {
  final db = ref.watch(appDatabaseProvider);
  return AuthNotifier(
    ref.watch(googleAuthAdapterProvider),
    emailAdapter: ref.watch(emailAuthAdapterProvider),
    onUserAuthenticated: (user, {previousUserId}) async {
      db.currentUserId = user.id;
      await db.claimLocalDataForUser(
        user.id,
        previousUserId: previousUserId,
        claimLocalEmailRecords:
            user.provider == 'google' && previousUserId != null,
      );
    },
    onSignedOut: () {
      db.currentUserId = null;
    },
  );
});

/// Manages Google and Email sign-in state, email verification, local metadata
/// persistence, and ownership handoff when connecting a Google account for sync.
class AuthNotifier extends StateNotifier<AuthState> {
  AuthNotifier(
    this._adapter, {
    EmailAuthAdapter? emailAdapter,
    this.onUserAuthenticated,
    this.onSignedOut,
  })  : _emailAdapter = emailAdapter ?? _FallbackLocalEmailAuthAdapter(),
        super(const AuthState()) {
    _ready = _restore();
  }

  static const String _storageKey = 'auth_user_v1';
  static const String _linkedEmailStorageKey = 'auth_linked_email_v1';

  final GoogleAuthAdapter _adapter;
  final EmailAuthAdapter _emailAdapter;
  final Future<void> Function(AuthUser user, {String? previousUserId})?
      onUserAuthenticated;
  final VoidCallback? onSignedOut;
  late final Future<void> _ready;
  bool _userActed = false;

  /// Completes once cached user restoration finishes.
  Future<void> get ready => _ready;

  Future<void> _restore() async {
    try {
      if (Firebase.apps.isNotEmpty) {
        final fbUser = FirebaseAuth.instance.currentUser;
        if (fbUser != null && !fbUser.emailVerified) {
          final isEmailOnly = fbUser.providerData
              .any((info) => info.providerId == 'password');
          if (isEmailOnly && mounted && !_userActed) {
            state = AuthState(
              pendingVerificationEmail: fbUser.email,
              isInitialized: true,
            );
            return;
          }
        }
      }

      var restoredEmailUser = false;
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      if (raw != null && raw.isNotEmpty && !_userActed) {
        final decoded = jsonDecode(raw) as Map<String, dynamic>;
        final cached = AuthUser.fromMetadataJson(decoded);
        if (cached.id.isNotEmpty && mounted && !_userActed) {
          restoredEmailUser = cached.provider == 'email';
          await onUserAuthenticated?.call(cached);
          if (!mounted || _userActed) return;
          state = state.copyWith(user: cached, isInitialized: true);
        }
      }
      if (!restoredEmailUser) {
        final silent = await _adapter.signInSilently();
        if (silent != null && mounted && !_userActed) {
          await prefs.setString(
            _storageKey,
            jsonEncode(silent.toMetadataJson()),
          );
          await onUserAuthenticated?.call(silent);
          if (!mounted || _userActed) return;
          state = state.copyWith(user: silent, isInitialized: true);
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

  Future<void> _completeSignIn(
    AuthUser user, {
    String? previousUserId,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _storageKey,
      jsonEncode(user.toMetadataJson()),
    );
    await onUserAuthenticated?.call(
      user,
      previousUserId: previousUserId,
    );
    if (!mounted) return;
    state = AuthState(user: user, isInitialized: true);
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
      state = state.copyWith(
        isLoading: false,
        errorMessage: _cleanError(e),
      );
      return false;
    }
  }

  /// Signs in with an email address and password. Unverified accounts are routed
  /// to the email verification gate instead of entering the app.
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

      await _completeSignIn(result.user!, previousUserId: previousUserId);
      return true;
    } catch (e) {
      if (!mounted) return false;
      state = state.copyWith(
        isLoading: false,
        errorMessage: _cleanError(e),
      );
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
          errorMessage: notVerifiedMessage ??
              'Email not verified yet. Please click the link in your inbox first.',
        );
      }
      return false;
    } catch (e) {
      if (!mounted) return false;
      if (showNotVerifiedError) {
        state = state.copyWith(
          isLoading: false,
          errorMessage: _cleanError(e),
        );
      }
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
      state = state.copyWith(
        isLoading: false,
        errorMessage: _cleanError(e),
      );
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
      state = state.copyWith(
        isLoading: false,
        errorMessage: _cleanError(e),
      );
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
      state = state.copyWith(
        isLoading: false,
        errorMessage: _cleanError(e),
      );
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

    await prefs.remove(_storageKey);
    onSignedOut?.call();
    if (!mounted) return;
    state = const AuthState(isInitialized: true);
  }

  Future<void> signOut() async {
    _userActed = true;
    await _ready;
    if (!mounted) return;

    final isGoogleProvider = state.user?.provider == 'google';
    state = state.copyWith(isLoading: true, clearError: true);
    if (isGoogleProvider) {
      try {
        await _adapter.signOut();
      } catch (_) {
        // Clear local session even if provider signOut throws offline.
      }
    } else {
      try {
        await _emailAdapter.signOut();
      } catch (_) {}
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_storageKey);
    await prefs.remove(_linkedEmailStorageKey);
    onSignedOut?.call();
    if (!mounted) return;
    state = const AuthState(isInitialized: true);
  }

  static String _cleanError(Object error) {
    final text = error.toString();
    const prefix = 'Bad state: ';
    return text.startsWith(prefix) ? text.substring(prefix.length) : text;
  }
}
