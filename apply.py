#!/usr/bin/env python3
"""Anchor-based patcher: add Sign in with Apple (Apple devices only: iOS & macOS).

Changes:
  - Create lib/core/widgets/apple_logo.dart (crisp CustomPainter Apple logo)
  - Patch lib/core/l10n/app_strings.dart (TH/EN strings for Apple sign-in)
  - Patch lib/core/auth/auth_provider.dart (isAppleSignInPlatform, AppleAuthAdapter,
    FirebaseAppleAuthAdapter via firebase_auth AppleAuthProvider, offline fallback,
    display-name persistence, non-Google restore guard, Apple token revocation on
    account deletion)
  - Patch lib/features/auth/auth_screen.dart (HIG-compliant Sign in with Apple button
    shown only on iOS/macOS, per-button loading indicator, Apple badge & account view)

Usage:
  python apply.py --dry-run
  python apply.py
  python apply.py --root /path/to/Pet-Tracker
"""

from __future__ import annotations

import argparse
import sys
from dataclasses import dataclass
from pathlib import Path


APPLE_LOGO_DART = """import 'package:flutter/material.dart';

/// Monochrome Apple logo mark painted with crisp cubic Beziers for
/// Sign in with Apple buttons.
class AppleLogoMark extends StatelessWidget {
  const AppleLogoMark({
    super.key,
    this.size = 20,
    required this.color,
  });

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _AppleLogoPainter(color: color),
      ),
    );
  }
}

class _AppleLogoPainter extends CustomPainter {
  const _AppleLogoPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    // Normalized to a 24x24 viewBox matching standard Apple silhouette geometry.
    final sx = size.width / 24.0;
    final sy = size.height / 24.0;

    final body = Path()
      ..moveTo(16.365 * sx, 12.660 * sy)
      ..cubicTo(
        16.338 * sx, 9.936 * sy,
        18.590 * sx, 8.622 * sy,
        18.693 * sx, 8.558 * sy,
      )
      ..cubicTo(
        17.420 * sx, 6.701 * sy,
        15.444 * sx, 6.453 * sy,
        14.749 * sx, 6.425 * sy,
      )
      ..cubicTo(
        13.088 * sx, 6.256 * sy,
        11.482 * sx, 7.419 * sy,
        10.638 * sx, 7.419 * sy,
      )
      ..cubicTo(
        9.778 * sx, 7.419 * sy,
        8.474 * sx, 6.445 * sy,
        7.071 * sx, 6.473 * sy,
      )
      ..cubicTo(
        5.256 * sx, 6.501 * sy,
        3.568 * sx, 7.535 * sy,
        2.637 * sx, 9.152 * sy,
      )
      ..cubicTo(
        0.725 * sx, 12.464 * sy,
        2.150 * sx, 17.340 * sy,
        3.988 * sx, 20.002 * sy,
      )
      ..cubicTo(
        4.906 * sx, 21.309 * sy,
        5.983 * sx, 22.772 * sy,
        7.391 * sx, 22.720 * sy,
      )
      ..cubicTo(
        8.765 * sx, 22.665 * sy,
        9.281 * sx, 21.842 * sy,
        10.941 * sx, 21.842 * sy,
      )
      ..cubicTo(
        12.587 * sx, 21.842 * sy,
        13.067 * sx, 22.720 * sy,
        14.499 * sx, 22.688 * sy,
      )
      ..cubicTo(
        15.975 * sx, 22.665 * sy,
        16.905 * sx, 21.366 * sy,
        17.795 * sx, 20.049 * sy,
      )
      ..cubicTo(
        18.856 * sx, 18.516 * sy,
        19.286 * sx, 17.015 * sy,
        19.307 * sx, 16.938 * sy,
      )
      ..cubicTo(
        19.272 * sx, 16.924 * sy,
        16.397 * sx, 15.826 * sy,
        16.365 * sx, 12.660 * sy,
      )
      ..close();

    final leaf = Path()
      ..moveTo(13.681 * sx, 4.644 * sy)
      ..cubicTo(
        14.426 * sx, 3.729 * sy,
        14.933 * sx, 2.480 * sy,
        14.792 * sx, 1.210 * sy,
      )
      ..cubicTo(
        13.713 * sx, 1.255 * sy,
        12.371 * sx, 1.946 * sy,
        11.601 * sx, 2.842 * sy,
      )
      ..cubicTo(
        10.919 * sx, 3.631 * sy,
        10.312 * sx, 4.922 * sy,
        10.471 * sx, 6.161 * sy,
      )
      ..cubicTo(
        11.678 * sx, 6.254 * sy,
        12.922 * sx, 5.545 * sy,
        13.681 * sx, 4.644 * sy,
      )
      ..close();

    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    canvas.drawPath(body, paint);
    canvas.drawPath(leaf, paint);
  }

  @override
  bool shouldRepaint(covariant _AppleLogoPainter oldDelegate) =>
      oldDelegate.color != color;
}
"""


@dataclass(frozen=True)
class AnchorEdit:
    description: str
    old: str
    new: str
    already_marker: str


def detect_newline(raw: bytes) -> str:
    if b"\r\n" in raw:
        return "\r\n"
    return "\n"


def read_text_preserve_eol(path: Path) -> tuple[str, str]:
    raw = path.read_bytes()
    eol = detect_newline(raw)
    text = raw.decode("utf-8").replace("\r\n", "\n")
    return text, eol


def write_text_preserve_eol(path: Path, text: str, eol: str) -> None:
    normalized = text.replace("\r\n", "\n")
    if eol == "\r\n":
        normalized = normalized.replace("\n", "\r\n")
    path.write_bytes(normalized.encode("utf-8"))


def apply_edits_to_text(
    rel_path: str, text: str, edits: list[AnchorEdit]
) -> tuple[str, list[str]]:
    logs: list[str] = []
    updated = text
    for edit in edits:
        if edit.already_marker in updated:
            logs.append(f"  [skip] {edit.description} (already applied)")
            continue
        count = updated.count(edit.old)
        if count == 0:
            raise RuntimeError(
                f"Anchor not found in {rel_path} for '{edit.description}'.\n"
                f"Expected snippet starting with: {edit.old[:120]!r}"
            )
        if count > 1:
            raise RuntimeError(
                f"Ambiguous anchor ({count} matches) in {rel_path} for '{edit.description}'."
            )
        updated = updated.replace(edit.old, edit.new, 1)
        logs.append(f"  [edit] {edit.description}")
    return updated, logs


def build_app_strings_edits() -> list[AnchorEdit]:
    return [
        AnchorEdit(
            description="Add continueWithApple bilingual string",
            already_marker="String get continueWithApple =>",
            old="""  String get continueWithGoogle =>
      isThai ? 'ดำเนินการต่อด้วย Google' : 'Continue with Google';""",
            new="""  String get continueWithGoogle =>
      isThai ? 'ดำเนินการต่อด้วย Google' : 'Continue with Google';
  String get continueWithApple =>
      isThai ? 'ดำเนินการต่อด้วย Apple' : 'Continue with Apple';""",
        ),
        AnchorEdit(
            description="Add signedInWithApple bilingual string",
            already_marker="String get signedInWithApple =>",
            old="""  String get signedInWithGoogle =>
      isThai ? 'เชื่อมต่อด้วย Google แล้ว' : 'Signed in with Google';
  String get signedInWithEmail =>
      isThai ? 'เข้าสู่ระบบด้วยอีเมลแล้ว' : 'Signed in with Email';""",
            new="""  String get signedInWithGoogle =>
      isThai ? 'เชื่อมต่อด้วย Google แล้ว' : 'Signed in with Google';
  String get signedInWithApple =>
      isThai ? 'เชื่อมต่อด้วย Apple แล้ว' : 'Signed in with Apple';
  String get signedInWithEmail =>
      isThai ? 'เข้าสู่ระบบด้วยอีเมลแล้ว' : 'Signed in with Email';""",
        ),
    ]


def build_auth_provider_edits() -> list[AnchorEdit]:
    return [
        AnchorEdit(
            description="Add isAppleSignInPlatform helper and AppleAuthAdapter",
            already_marker="abstract class AppleAuthAdapter",
            old="""/// Abstraction around Google Sign-In so auth flows are cleanly testable.
abstract class GoogleAuthAdapter {
  Future<AuthUser?> signIn();
  Future<AuthUser?> signInSilently();
  Future<void> signOut();
}""",
            new="""/// Whether native Sign in with Apple should be displayed on this platform.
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
}""",
        ),
        AnchorEdit(
            description="Add FirebaseAppleAuthAdapter and fallback local adapter + provider",
            already_marker="class FirebaseAppleAuthAdapter implements AppleAuthAdapter",
            old="""final googleAuthAdapterProvider = Provider<GoogleAuthAdapter>((ref) {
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
      if (previousUserId != null && previousUserId != user.id) {
        await clearHomeWidgetData();
      }
      db.currentUserId = user.id;
      if (previousUserId != null && previousUserId != user.id) {
        await db.claimLocalDataForUser(
          user.id,
          previousUserId: previousUserId,
          claimLocalEmailRecords: user.provider == 'google',
        );
      }
    },""",
            new="""/// Production Sign in with Apple adapter backed by `firebase_auth`'s native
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
        'account-exists-with-different-credential' =>
          'An account already exists with the same email using a different sign-in method.',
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
      throw StateError('Sign in with Apple is only available on Apple devices.');
    }
    if (Firebase.apps.isEmpty) {
      throw StateError('Firebase is not initialized.');
    }
    final provider = AppleAuthProvider()
      ..addScope('email')
      ..addScope('name');
    try {
      final userCred =
          await FirebaseAuth.instance.signInWithProvider(provider);
      final fbUser = userCred.user;
      if (fbUser == null) return null;
      return _fromFirebaseUser(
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
        await FirebaseAuth.instance
            .signOut()
            .timeout(const Duration(seconds: 3));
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
    },""",
        ),
        AnchorEdit(
            description="Accept optional appleAdapter in AuthNotifier constructor",
            already_marker="AppleAuthAdapter? appleAdapter,",
            old="""class AuthNotifier extends StateNotifier<AuthState> {
  AuthNotifier(
    this._adapter, {
    EmailAuthAdapter? emailAdapter,
    this.onUserAuthenticated,
    this.onBeforeSignOut,
    this.onSignedOut,
    this.onPurgeUserData,
  })  : _emailAdapter = emailAdapter ?? _FallbackLocalEmailAuthAdapter(),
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
  final EmailAuthAdapter _emailAdapter;""",
            new="""class AuthNotifier extends StateNotifier<AuthState> {
  AuthNotifier(
    this._adapter, {
    EmailAuthAdapter? emailAdapter,
    AppleAuthAdapter? appleAdapter,
    this.onUserAuthenticated,
    this.onBeforeSignOut,
    this.onSignedOut,
    this.onPurgeUserData,
  })  : _emailAdapter = emailAdapter ?? _FallbackLocalEmailAuthAdapter(),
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
  final AppleAuthAdapter _appleAdapter;""",
        ),
        AnchorEdit(
            description="Prevent Google silent sign-in from overwriting restored Apple sessions",
            already_marker="var restoredNonGoogleUser = false;",
            old="""      var restoredEmailUser = false;
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      if (raw != null && raw.isNotEmpty && !_userActed) {
        final decoded = jsonDecode(raw) as Map<String, dynamic>;
        final cached = _applyCustomDisplayName(
          prefs,
          AuthUser.fromMetadataJson(decoded),
        );
        if (cached.id.isNotEmpty && mounted && !_userActed) {
          restoredEmailUser = cached.provider == 'email';
          await onUserAuthenticated?.call(cached);
          if (!mounted || _userActed) return;
          state = state.copyWith(
            user: cached,
            isInitialized: true,
            signedOut: false,
          );
        }
      }
      if (!restoredEmailUser) {""",
            new="""      var restoredNonGoogleUser = false;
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
      if (!restoredNonGoogleUser) {""",
        ),
        AnchorEdit(
            description="Persist first-login Apple display name in _completeSignIn",
            already_marker="if (user.provider == 'apple' && user.id.isNotEmpty)",
            old="""    final prefs = await SharedPreferences.getInstance();
    final effectiveUser = _applyCustomDisplayName(prefs, user);""",
            new="""    final prefs = await SharedPreferences.getInstance();
    if (user.provider == 'apple' && user.id.isNotEmpty) {
      final existingCustom =
          prefs.getString(_customDisplayNameKey(user.id))?.trim();
      final incomingName = user.displayName.trim();
      final isMeaningfulName = incomingName.isNotEmpty &&
          incomingName != FirebaseAppleAuthAdapter._fallbackDisplayName &&
          incomingName.toLowerCase() != user.email.trim().toLowerCase();
      if ((existingCustom == null || existingCustom.isEmpty) &&
          isMeaningfulName) {
        await prefs.setString(_customDisplayNameKey(user.id), incomingName);
      }
    }
    final effectiveUser = _applyCustomDisplayName(prefs, user);""",
        ),
        AnchorEdit(
            description="Re-authenticate and revoke Apple token during requestAccountDeletion",
            already_marker="final isAppleAccount =",
            old="""      final fbUser =
          Firebase.apps.isEmpty ? null : FirebaseAuth.instance.currentUser;
      if (fbUser == null || fbUser.uid != user.id) {
        throw StateError(
          'Deleting an account needs an internet connection and an active '
          'sign-in. Please sign in again and retry.',
        );
      }
      // A transaction (unlike a plain set) is never queued while offline, so the
      // request is either recorded now or fails. It cannot be flushed later,
      // after the user has already been signed out.
      final deletionRef = FirebaseFirestore.instance
          .collection('accountDeletions')
          .doc(user.id);
      await FirebaseFirestore.instance.runTransaction(
        (tx) async {
          tx.set(deletionRef, {
            'userId': user.id,
            'email': user.email,
            'requestedAt': FieldValue.serverTimestamp(),
          });
        },
        timeout: const Duration(seconds: 15),
      );""",
            new="""      final fbUser =
          Firebase.apps.isEmpty ? null : FirebaseAuth.instance.currentUser;
      if (fbUser == null || fbUser.uid != user.id) {
        throw StateError(
          'Deleting an account needs an internet connection and an active '
          'sign-in. Please sign in again and retry.',
        );
      }
      final isAppleAccount = user.provider == 'apple' ||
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
      await FirebaseFirestore.instance.runTransaction(
        (tx) async {
          tx.set(deletionRef, {
            'userId': user.id,
            'email': user.email,
            'requestedAt': FieldValue.serverTimestamp(),
          });
        },
        timeout: const Duration(seconds: 15),
      );
      if (isAppleAccount && appleAuthCode != null && appleAuthCode.isNotEmpty) {
        try {
          await _appleAdapter.revokeAuthorizationCode(appleAuthCode);
        } catch (e) {
          debugPrint('Apple token revocation failed: $e');
        }
      }""",
        ),
        AnchorEdit(
            description="Add signInWithApple method on AuthNotifier",
            already_marker="Future<bool> signInWithApple() async",
            old="""  /// Links a Google account to an active email session and migrates all local""",
            new="""  /// Launches native Sign in with Apple (Apple devices only). Cancelling the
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
          errorMessage:
              'You are offline. Connect to the internet to sign in with Apple for the first time.',
        );
        return false;
      }
      state = state.copyWith(
        isLoading: false,
        errorMessage: _cleanError(e),
      );
      return false;
    }
  }

  /// Links a Google account to an active email session and migrates all local""",
        ),
        AnchorEdit(
            description="Sign out Apple adapter in signOut()",
            already_marker="final isAppleProvider = currentUser?.provider == 'apple';",
            old="""    final currentUser = state.user;
    final isGoogleProvider = currentUser?.provider == 'google';
    state = state.copyWith(isLoading: true, clearError: true);

    try {
      if (!skipFlush && currentUser != null && onBeforeSignOut != null) {
        // Best-effort flush when online; when offline, local SQLite records for
        // currentUser remain intact and will sync on next sign-in.
        try {
          await onBeforeSignOut!(currentUser.id).timeout(
            const Duration(seconds: 3),
            onTimeout: () => false,
          );
        } catch (_) {}
        if (!mounted) return;
      }

      if (isGoogleProvider) {
        try {
          await _adapter.signOut().timeout(const Duration(seconds: 4));
        } catch (_) {
          // Clear local session even if provider signOut throws or stalls offline.
        }
      } else {
        try {
          await _emailAdapter.signOut().timeout(const Duration(seconds: 4));
        } catch (_) {}
      }""",
            new="""    final currentUser = state.user;
    final isGoogleProvider = currentUser?.provider == 'google';
    final isAppleProvider = currentUser?.provider == 'apple';
    state = state.copyWith(isLoading: true, clearError: true);

    try {
      if (!skipFlush && currentUser != null && onBeforeSignOut != null) {
        // Best-effort flush when online; when offline, local SQLite records for
        // currentUser remain intact and will sync on next sign-in.
        try {
          await onBeforeSignOut!(currentUser.id).timeout(
            const Duration(seconds: 3),
            onTimeout: () => false,
          );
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
      }""",
        ),
        AnchorEdit(
            description="Generalize offline provider lookup for Google and Apple",
            already_marker="static Future<AuthUser?> _findOfflineProviderUser(String provider)",
            old="""  static Future<AuthUser?> _findOfflineGoogleUser() async {
    final prefs = await SharedPreferences.getInstance();
    final map = _readKnownUsersMap(prefs);
    AuthUser? bestUser;
    var bestTimestamp = -1;
    for (final entry in map.values) {
      if (entry is! Map<String, dynamic>) continue;
      final userRaw = entry['user'];
      if (userRaw is! Map<String, dynamic>) continue;
      final candidate = AuthUser.fromMetadataJson(userRaw);
      if (candidate.provider != 'google' || candidate.id.isEmpty) continue;
      final ts = (entry['updatedAt'] as num?)?.toInt() ?? 0;
      if (ts >= bestTimestamp) {
        bestTimestamp = ts;
        bestUser = candidate;
      }
    }
    return bestUser;
  }""",
            new="""  static Future<AuthUser?> _findOfflineGoogleUser() =>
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
  }""",
        ),
    ]


def build_auth_screen_edits() -> list[AnchorEdit]:
    return [
        AnchorEdit(
            description="Import AppleLogoMark widget",
            already_marker="import '../../core/widgets/apple_logo.dart';",
            old="""import '../../core/widgets/google_logo.dart';""",
            new="""import '../../core/widgets/apple_logo.dart';
import '../../core/widgets/google_logo.dart';""",
        ),
        AnchorEdit(
            description="Track active social sign-in provider for button spinner",
            already_marker="String? _activeSocialProvider;",
            old="""  bool _showEmailForm = false;
  bool _isRegisterMode = true;
  bool _obscurePassword = true;""",
            new="""  bool _showEmailForm = false;
  bool _isRegisterMode = true;
  bool _obscurePassword = true;
  String? _activeSocialProvider;""",
        ),
        AnchorEdit(
            description="Add Sign in with Apple button on Apple devices only",
            already_marker="ValueKey('apple_sign_in_button')",
            old="""        PressableScale(
          onTap: auth.isLoading
              ? null
              : () => ref.read(authProvider.notifier).signInWithGoogle(),
          child: Container(
            height: 52,
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(26),
              gradient: const LinearGradient(
                colors: [AppColors.ctaStart, AppColors.ctaEnd],
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFFC86E50).withValues(alpha: 0.28),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Center(
              child: auth.isLoading
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: AppColors.ink,
                      ),
                    )
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const GoogleLogoBadge(size: 26),
                        const SizedBox(width: 10),
                        Flexible(
                          child: Text(
                            s.continueWithGoogle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTheme.headingStyle(
                              fontSize: 16,
                              color: AppColors.ink,
                            ),
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ),""",
            new="""        PressableScale(
          onTap: auth.isLoading
              ? null
              : () async {
                  setState(() => _activeSocialProvider = 'google');
                  try {
                    await ref.read(authProvider.notifier).signInWithGoogle();
                  } finally {
                    if (mounted) setState(() => _activeSocialProvider = null);
                  }
                },
          child: Container(
            height: 52,
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(26),
              gradient: const LinearGradient(
                colors: [AppColors.ctaStart, AppColors.ctaEnd],
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFFC86E50).withValues(alpha: 0.28),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Center(
              child: auth.isLoading && _activeSocialProvider != 'apple'
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: AppColors.ink,
                      ),
                    )
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const GoogleLogoBadge(size: 26),
                        const SizedBox(width: 10),
                        Flexible(
                          child: Text(
                            s.continueWithGoogle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTheme.headingStyle(
                              fontSize: 16,
                              color: AppColors.ink,
                            ),
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ),
        if (isAppleSignInPlatform) ...[
          const SizedBox(height: 12),
          _buildAppleSignInButton(theme: theme, s: s, auth: auth),
        ],""",
        ),
        AnchorEdit(
            description="Add _buildAppleSignInButton helper following Apple HIG",
            already_marker="Widget _buildAppleSignInButton(",
            old="""  Widget _buildEmailFormStep({""",
            new="""  Widget _buildAppleSignInButton({
    required ThemeData theme,
    required AppStrings s,
    required AuthState auth,
  }) {
    final isDark = theme.brightness == Brightness.dark;
    final bgColor = isDark ? Colors.white : Colors.black;
    final fgColor = isDark ? Colors.black : Colors.white;
    final showSpinner = auth.isLoading && _activeSocialProvider == 'apple';

    return PressableScale(
      key: const ValueKey('apple_sign_in_button'),
      onTap: auth.isLoading
          ? null
          : () async {
              setState(() => _activeSocialProvider = 'apple');
              try {
                await ref.read(authProvider.notifier).signInWithApple();
              } finally {
                if (mounted) setState(() => _activeSocialProvider = null);
              }
            },
      child: Container(
        height: 52,
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(26),
          color: bgColor,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.16 : 0.22),
              blurRadius: 14,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: Center(
          child: showSpinner
              ? SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: fgColor,
                  ),
                )
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AppleLogoMark(size: 20, color: fgColor),
                    const SizedBox(width: 10),
                    Flexible(
                      child: Text(
                        s.continueWithApple,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.headingStyle(
                          fontSize: 16,
                          color: fgColor,
                        ),
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _buildEmailFormStep({""",
        ),
        AnchorEdit(
            description="Show Apple provider badge in account view",
            already_marker="'apple' => s.signedInWithApple,",
            old="""    final providerBadge = user.provider == 'email'
        ? s.signedInWithEmail
        : s.signedInWithGoogle;""",
            new="""    final providerBadge = switch (user.provider) {
      'email' => s.signedInWithEmail,
      'apple' => s.signedInWithApple,
      _ => s.signedInWithGoogle,
    };""",
        ),
        AnchorEdit(
            description="Hide Unlink Google button for Apple-signed-in accounts",
            already_marker="if (user.provider == 'google') ...[",
            old="""                  _BackupCard(enabled: !auth.isLoading, userId: user.id),
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 44,
                    child: OutlinedButton.icon(
                      onPressed: auth.isLoading
                          ? null
                          : () => _confirmUnlinkGoogle(context, ref, s),
                      icon: const Icon(Icons.link_off_rounded, size: 18),
                      label: Text(s.unlinkGoogleAccount),
                    ),
                  ),""",
            new="""                  _BackupCard(enabled: !auth.isLoading, userId: user.id),
                  if (user.provider == 'google') ...[
                    const SizedBox(height: 10),
                    SizedBox(
                      height: 44,
                      child: OutlinedButton.icon(
                        onPressed: auth.isLoading
                            ? null
                            : () => _confirmUnlinkGoogle(context, ref, s),
                        icon: const Icon(Icons.link_off_rounded, size: 18),
                        label: Text(s.unlinkGoogleAccount),
                      ),
                    ),
                  ],""",
        ),
    ]


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Apply Sign in with Apple (Apple devices only) patch to Pet-Tracker."
    )
    parser.add_argument(
        "--root",
        type=Path,
        default=Path("."),
        help="Project root directory (default: current directory).",
    )
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="Validate all anchors and show planned changes without modifying files.",
    )
    args = parser.parse_args(argv)
    root: Path = args.root.resolve()

    new_file_path = root / "lib" / "core" / "widgets" / "apple_logo.dart"
    file_plans: list[tuple[str, list[AnchorEdit]]] = [
        ("lib/core/l10n/app_strings.dart", build_app_strings_edits()),
        ("lib/core/auth/auth_provider.dart", build_auth_provider_edits()),
        ("lib/features/auth/auth_screen.dart", build_auth_screen_edits()),
    ]

    staged_writes: list[tuple[Path, str, str, list[str]]] = []

    if new_file_path.exists():
        existing_text, existing_eol = read_text_preserve_eol(new_file_path)
        if existing_text == APPLE_LOGO_DART:
            staged_writes.append(
                (
                    new_file_path,
                    APPLE_LOGO_DART,
                    existing_eol,
                    ["  [skip] lib/core/widgets/apple_logo.dart (already up to date)"],
                )
            )
        else:
            staged_writes.append(
                (
                    new_file_path,
                    APPLE_LOGO_DART,
                    existing_eol,
                    ["  [update] lib/core/widgets/apple_logo.dart"],
                )
            )
    else:
        staged_writes.append(
            (
                new_file_path,
                APPLE_LOGO_DART,
                "\n",
                ["  [create] lib/core/widgets/apple_logo.dart"],
            )
        )

    for rel_path, edits in file_plans:
        full_path = root / rel_path
        if not full_path.is_file():
            print(f"ERROR: Missing target file: {full_path}", file=sys.stderr)
            return 1
        text, eol = read_text_preserve_eol(full_path)
        try:
            updated, logs = apply_edits_to_text(rel_path, text, edits)
        except RuntimeError as err:
            print(f"ERROR: {err}", file=sys.stderr)
            return 1
        staged_writes.append((full_path, updated, eol, logs))

    mode = "DRY-RUN" if args.dry_run else "APPLY"
    print(f"=== Pet-Tracker Sign in with Apple Patch ({mode}) ===")
    print(f"Root: {root}")
    for path, updated, eol, logs in staged_writes:
        rel = path.relative_to(root).as_posix()
        eol_label = "CRLF" if eol == "\r\n" else "LF"
        print(f"\n* {rel} ({eol_label})")
        for line in logs:
            print(line)
        if not args.dry_run:
            path.parent.mkdir(parents=True, exist_ok=True)
            write_text_preserve_eol(path, updated, eol)

    if args.dry_run:
        print("\nDry-run passed. No files were modified.")
    else:
        print("\nPatch applied successfully.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())