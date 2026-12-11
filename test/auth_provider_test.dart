import 'package:flutter_test/flutter_test.dart';
import 'package:pet_tracker/core/auth/auth_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeGoogleAuthAdapter implements GoogleAuthAdapter {
  _FakeGoogleAuthAdapter({this.signInResult, this.error});

  AuthUser? signInResult;
  AuthUser? silentResult;
  Object? error;
  bool signedOutCalled = false;

  @override
  Future<AuthUser?> signIn() async {
    if (error != null) throw error!;
    return signInResult;
  }

  @override
  Future<AuthUser?> signInSilently() async => silentResult;

  @override
  Future<void> signOut() async {
    signedOutCalled = true;
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test(
    'signs in with Google, persists metadata, and signs out cleanly',
    () async {
      const mockUser = AuthUser(
        id: 'google-sub-123',
        email: 'ken@highbridge.work',
        displayName: 'Ken',
        idToken: 'in-memory-id-token',
      );
      final adapter = _FakeGoogleAuthAdapter(signInResult: mockUser);
      final notifier = AuthNotifier(adapter);
      await notifier.ready;

      expect(notifier.state.isInitialized, isTrue);
      expect(notifier.state.isSignedIn, isFalse);

      final ok = await notifier.signInWithGoogle();
      expect(ok, isTrue);
      expect(notifier.state.isInitialized, isTrue);
      expect(notifier.state.isSignedIn, isTrue);
      expect(notifier.state.user?.email, 'ken@highbridge.work');
      expect(notifier.state.user?.idToken, 'in-memory-id-token');
      expect(notifier.state.user?.initial, 'K');

      // A fresh notifier restores metadata without persisting idToken.
      final restoredNotifier = AuthNotifier(_FakeGoogleAuthAdapter());
      await restoredNotifier.ready;
      expect(restoredNotifier.state.isInitialized, isTrue);
      expect(restoredNotifier.state.isSignedIn, isTrue);
      expect(restoredNotifier.state.user?.displayName, 'Ken');
      expect(restoredNotifier.state.user?.idToken, isNull);

      await restoredNotifier.signOut();
      expect(restoredNotifier.state.isInitialized, isTrue);
      expect(restoredNotifier.state.isSignedIn, isFalse);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('auth_user_v1'), isNull);
    },
  );

  test('cancelling Google sign-in does not set errorMessage', () async {
    final notifier = AuthNotifier(_FakeGoogleAuthAdapter(signInResult: null));
    await notifier.ready;

    final ok = await notifier.signInWithGoogle();
    expect(ok, isFalse);
    expect(notifier.state.isSignedIn, isFalse);
    expect(notifier.state.errorMessage, isNull);
    expect(notifier.state.isLoading, isFalse);
  });

  test('records errorMessage when Google sign-in throws', () async {
    final notifier = AuthNotifier(
      _FakeGoogleAuthAdapter(error: StateError('OAuth not configured')),
    );
    await notifier.ready;

    final ok = await notifier.signInWithGoogle();
    expect(ok, isFalse);
    expect(notifier.state.isSignedIn, isFalse);
    expect(notifier.state.errorMessage, contains('OAuth not configured'));
  });

  test(
    'signs in with email, persists metadata across restore, and signs out',
    () async {
      final adapter = _FakeGoogleAuthAdapter();
      final notifier = AuthNotifier(adapter);
      await notifier.ready;

      final ok = await notifier.signInWithEmail(
        email: 'Alice@Example.com',
        password: 'secret123',
      );
      expect(ok, isTrue);
      expect(notifier.state.isSignedIn, isTrue);
      expect(notifier.state.user?.provider, 'email');
      expect(notifier.state.user?.email, 'alice@example.com');
      expect(notifier.state.user?.displayName, 'Alice');

      final restored = AuthNotifier(_FakeGoogleAuthAdapter());
      await restored.ready;
      expect(restored.state.isSignedIn, isTrue);
      expect(restored.state.user?.provider, 'email');
      expect(restored.state.user?.email, 'alice@example.com');

      await restored.signOut();
      expect(restored.state.isSignedIn, isFalse);
      expect(adapter.signedOutCalled, isFalse);
    },
  );

  test(
    'linkGoogleAccount migrates from email to Google and preserves on cancel',
    () async {
      String? handedOffFrom;
      AuthUser? handedOffTo;

      final adapter = _FakeGoogleAuthAdapter(signInResult: null);
      final notifier = AuthNotifier(
        adapter,
        onUserAuthenticated: (user, {previousUserId}) async {
          handedOffFrom = previousUserId;
          handedOffTo = user;
        },
      );
      await notifier.ready;

      await notifier.signInWithEmail(
        email: 'alice@example.com',
        password: 'secret123',
      );
      expect(notifier.state.user?.provider, 'email');

      // Cancelling Google picker leaves email session intact.
      final cancelled = await notifier.linkGoogleAccount();
      expect(cancelled, isFalse);
      expect(notifier.state.user?.provider, 'email');

      // Completing Google picker upgrades session and reports previousUserId.
      adapter.signInResult = const AuthUser(
        id: 'google-sub-777',
        email: 'alice@gmail.com',
        displayName: 'Alice',
      );
      final linked = await notifier.linkGoogleAccount();
      expect(linked, isTrue);
      expect(notifier.state.user?.provider, 'google');
      expect(notifier.state.user?.id, 'google-sub-777');
      expect(handedOffFrom, 'email:alice@example.com');
      expect(handedOffTo?.id, 'google-sub-777');
    },
  );

  test(
    'registerWithEmail requires email verification and activates once verified',
    () async {
      final emailAdapter = _FakeEmailAuthAdapter();
      final notifier = AuthNotifier(
        _FakeGoogleAuthAdapter(),
        emailAdapter: emailAdapter,
      );
      await notifier.ready;

      final registered = await notifier.registerWithEmail(
        email: 'NewUser@Example.com',
        password: 'password123',
      );
      expect(registered, isTrue);
      expect(notifier.state.isSignedIn, isFalse);
      expect(notifier.state.pendingVerificationEmail, 'newuser@example.com');

      // Before clicking link: checkEmailVerification keeps pending state.
      final notYet = await notifier.checkEmailVerification(
        showNotVerifiedError: true,
      );
      expect(notYet, isFalse);
      expect(notifier.state.isSignedIn, isFalse);
      expect(notifier.state.errorMessage, isNotNull);

      // Resend works without signing in.
      final resent = await notifier.resendVerificationEmail();
      expect(resent, isTrue);
      expect(emailAdapter.resendCount, 1);

      // After clicking link in email: checkEmailVerification activates and logs in.
      emailAdapter.verified = true;
      final activated = await notifier.checkEmailVerification();
      expect(activated, isTrue);
      expect(notifier.state.isSignedIn, isTrue);
      expect(notifier.state.pendingVerificationEmail, isNull);
      expect(notifier.state.user?.email, 'newuser@example.com');

      // Cancel pending flow clears state cleanly.
      await notifier.signOut();
      await notifier.registerWithEmail(
        email: 'other@example.com',
        password: 'password123',
      );
      expect(notifier.state.pendingVerificationEmail, 'other@example.com');
      await notifier.cancelPendingVerification();
      expect(notifier.state.pendingVerificationEmail, isNull);
      expect(notifier.state.isSignedIn, isFalse);
    },
  );

  test(
    'unlinkGoogleAccount restores linked email session or signs out cleanly',
    () async {
      final googleAdapter = _FakeGoogleAuthAdapter(
        signInResult: const AuthUser(
          id: 'google-sub-777',
          email: 'ken@gmail.com',
          displayName: 'Ken Google',
          provider: 'google',
        ),
      );
      final emailAdapter = _FakeEmailAuthAdapter()..verified = true;
      final migrations = <(String, String?)>[];
      var signedOutHookCount = 0;

      final notifier = AuthNotifier(
        googleAdapter,
        emailAdapter: emailAdapter,
        onUserAuthenticated: (user, {previousUserId}) async {
          migrations.add((user.id, previousUserId));
        },
        onSignedOut: () {
          signedOutHookCount += 1;
        },
      );

      // 1. Start with an Email session, then link Google, then unlink Google.
      await notifier.signInWithEmail(
        email: 'ken@example.com',
        password: 'password123',
      );
      expect(notifier.state.user?.provider, 'email');
      final emailUserId = notifier.state.user!.id;

      final linked = await notifier.linkGoogleAccount();
      expect(linked, isTrue);
      expect(notifier.state.user?.provider, 'google');
      expect(notifier.state.user?.id, 'google-sub-777');
      expect(migrations.last, ('google-sub-777', emailUserId));

      await notifier.unlinkGoogleAccount();
      expect(googleAdapter.signedOutCalled, isTrue);
      expect(notifier.state.isSignedIn, isTrue);
      expect(notifier.state.user?.provider, 'email');
      expect(notifier.state.user?.id, emailUserId);
      expect(notifier.state.user?.email, 'ken@example.com');
      expect(migrations.last, (emailUserId, 'google-sub-777'));
      expect(signedOutHookCount, 0);

      // 2. Sign out, sign in purely with Google, then unlink Google -> signed out.
      await notifier.signOut();
      googleAdapter.signedOutCalled = false;
      await notifier.signInWithGoogle();
      expect(notifier.state.user?.provider, 'google');

      await notifier.unlinkGoogleAccount();
      expect(googleAdapter.signedOutCalled, isTrue);
      expect(notifier.state.isSignedIn, isFalse);
      expect(notifier.state.user, isNull);
      expect(signedOutHookCount, 2);
    },
  );
}

class _FakeEmailAuthAdapter implements EmailAuthAdapter {
  bool verified = false;
  int resendCount = 0;
  String? _pendingEmail;

  @override
  Future<EmailAuthResult> registerWithEmail({
    required String email,
    required String password,
  }) async {
    _pendingEmail = email.trim().toLowerCase();
    return EmailAuthResult.verificationRequired(_pendingEmail);
  }

  @override
  Future<EmailAuthResult> signInWithEmail({
    required String email,
    required String password,
  }) async {
    final normalized = email.trim().toLowerCase();
    _pendingEmail = normalized;
    if (!verified) {
      return EmailAuthResult.verificationRequired(normalized);
    }
    return EmailAuthResult.verified(
      AuthUser(
        id: 'fb:$normalized',
        email: normalized,
        displayName: 'User',
        provider: 'email',
      ),
    );
  }

  @override
  Future<AuthUser?> checkEmailVerified() async {
    if (!verified || _pendingEmail == null) return null;
    return AuthUser(
      id: 'fb:$_pendingEmail',
      email: _pendingEmail!,
      displayName: 'User',
      provider: 'email',
    );
  }

  @override
  Future<void> resendVerificationEmail() async {
    resendCount += 1;
  }

  @override
  Future<void> signOut() async {
    _pendingEmail = null;
  }
}
