import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'auth_screen.dart';
import 'backend.dart';
import 'firebase_options.dart';
import 'models.dart';
import 'notifications.dart';
import 'onboarding.dart';
import 'shell.dart';
import 'theme.dart';
import 'widgets.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  Object? initError;
  try {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  } catch (e) {
    initError = e;
  }
  runApp(RizzApp(initError: initError));
}

class RizzApp extends StatelessWidget {
  final Object? initError;
  const RizzApp({super.key, this.initError});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Hookin',
      debugShowCheckedModeBanner: false,
      navigatorKey: Notifications.navKey,
      scaffoldMessengerKey: Notifications.messengerKey,
      theme: buildTheme(),
      home: initError != null
          ? SetupNeededScreen(error: initError!)
          : const SplashScreen(),
    );
  }
}

/// Screen 1: Splash screen showing only the logo
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    _startTimer();
  }

  Future<void> _startTimer() async {
    await Future.delayed(const Duration(milliseconds: 2000));
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      PageRouteBuilder<void>(
        pageBuilder: (_, __, ___) => const AuthGate(),
        transitionsBuilder: (_, animation, __, child) =>
            FadeTransition(opacity: animation, child: child),
        transitionDuration: const Duration(milliseconds: 400),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: kBg,
      body: Center(
        child: RizzLogo(size: 64),
      ),
    );
  }
}

class Splash extends StatelessWidget {
  const Splash({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: kBg,
      body: Center(child: RizzLogo(size: 64)),
    );
  }
}

class SetupNeededScreen extends StatelessWidget {
  final Object error;
  const SetupNeededScreen({super.key, required this.error});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const RizzLogo(size: 44),
              const SizedBox(height: 24),
              const Text('Firebase is not set up yet',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
              const SizedBox(height: 12),
              const Text(
                'Run "flutterfire configure" in the project folder, then restart the app. See README.md for the full steps.',
                textAlign: TextAlign.center,
                style: TextStyle(color: kMuted),
              ),
              const SizedBox(height: 16),
              Text('$error',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: kMuted, fontSize: 12)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Decides what to show: sign in, onboarding, or the app.
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.userChanges(),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Splash();
        }
        final user = snap.data;
        if (user == null) return const AuthScreen();
        final isPasswordUser =
            user.providerData.any((p) => p.providerId == 'password');
        if (isPasswordUser && !user.emailVerified) {
          return EmailVerificationGateScreen(email: user.email ?? '');
        }
        return ProfileGate(key: ValueKey(user.uid), uid: user.uid);
      },
    );
  }
}

/// Blocks unverified email/password accounts until the user verifies their email.
class EmailVerificationGateScreen extends StatefulWidget {
  final String email;
  const EmailVerificationGateScreen({super.key, required this.email});

  @override
  State<EmailVerificationGateScreen> createState() =>
      _EmailVerificationGateScreenState();
}

class _EmailVerificationGateScreenState
    extends State<EmailVerificationGateScreen> {
  bool _busy = false;

  Future<void> _checkVerified() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final ok = await Backend.checkEmailVerification();
      if (!mounted) return;
      if (!ok) {
        toast(context, 'Not verified yet. Open the link in your email first.');
      }
    } catch (e) {
      if (mounted) toast(context, Backend.friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resend() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await Backend.sendEmailVerification();
      if (mounted) toast(context, 'Verification email sent.');
    } catch (e) {
      if (mounted) toast(context, Backend.friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBg,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Icon(Icons.mark_email_unread_outlined,
                      size: 52, color: kBrand),
                  const SizedBox(height: 16),
                  Text('Verify your email',
                      textAlign: TextAlign.center, style: displayStyle(size: 26)),
                  const SizedBox(height: 10),
                  Text(
                    'We sent a verification link to ${widget.email.isEmpty ? 'your email' : widget.email}. Open it, then tap below.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: kMuted, height: 1.4),
                  ),
                  const SizedBox(height: 24),
                  FilledButton(
                    onPressed: _busy ? null : _checkVerified,
                    child: Text(_busy ? 'Checking...' : "I've verified — Continue"),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton(
                    onPressed: _busy ? null : _resend,
                    child: const Text('Resend verification link'),
                  ),
                  const SizedBox(height: 10),
                  TextButton(
                    onPressed: _busy ? null : Backend.signOut,
                    child: const Text('Sign out'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class ProfileGate extends StatefulWidget {
  final String uid;
  const ProfileGate({super.key, required this.uid});

  @override
  State<ProfileGate> createState() => _ProfileGateState();
}

class _ProfileGateState extends State<ProfileGate> {
  late Stream<DocumentSnapshot<Json>> stream =
      Backend.userRef(widget.uid).snapshots();

  void _retry() {
    setState(() {
      stream = Backend.userRef(widget.uid).snapshots();
    });
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: Backend.deleting,
      builder: (context, deleting, _) {
        if (deleting) return const Splash();
        return StreamBuilder<DocumentSnapshot<Json>>(
          stream: stream,
          builder: (context, snap) {
            if (snap.hasError) {
              return Scaffold(
                body: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      EmptyState(
                        icon: Icons.wifi_off,
                        title: 'Could not load your profile',
                        body: Backend.friendlyError(snap.error!),
                        cta: 'Retry',
                        onCta: _retry,
                      ),
                      TextButton(
                        onPressed: Backend.signOut,
                        child: const Text('Sign out'),
                      ),
                    ],
                  ),
                ),
              );
            }
            if (!snap.hasData) return const Splash();
            final doc = snap.data!;
            if (!doc.exists) return const OnboardingScreen();
            final me = AppUser.fromDoc(doc);
            if (me.suspended) return SuspendedScreen(me: me);
            if (!me.onboarded) return const OnboardingScreen();
            return Shell(me: me);
          },
        );
      },
    );
  }
}

/// Shown when an account has been suspended by moderation.
class SuspendedScreen extends StatefulWidget {
  final AppUser me;
  const SuspendedScreen({super.key, required this.me});

  @override
  State<SuspendedScreen> createState() => _SuspendedScreenState();
}

class _SuspendedScreenState extends State<SuspendedScreen> {
  final TextEditingController _appealCtrl = TextEditingController();
  bool _submitting = false;
  bool _submitted = false;

  @override
  void dispose() {
    _appealCtrl.dispose();
    super.dispose();
  }

  Future<void> _submitAppeal() async {
    final reason = _appealCtrl.text.trim();
    if (reason.length < 10) {
      toast(context, 'Please explain why this suspension should be reviewed.');
      return;
    }
    setState(() => _submitting = true);
    try {
      await Backend.submitAppeal(reason);
      if (!mounted) return;
      setState(() => _submitted = true);
      toast(context, 'Appeal submitted for review.');
    } catch (e) {
      if (mounted) toast(context, Backend.friendlyError(e));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final reason = widget.me.suspendReason?.trim();
    return Scaffold(
      backgroundColor: kBg,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Icon(Icons.gpp_bad_outlined, size: 52, color: kBrand),
                  const SizedBox(height: 16),
                  Text(
                    'Account suspended',
                    textAlign: TextAlign.center,
                    style: displayStyle(size: 26),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    (reason != null && reason.isNotEmpty)
                        ? reason
                        : 'Your account was suspended for violating Hookin community guidelines.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: kMuted, height: 1.4),
                  ),
                  const SizedBox(height: 24),
                  if (_submitted)
                    const Text(
                      'Your appeal has been received. Our team will review it.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontWeight: FontWeight.w600),
                    )
                  else ...[
                    TextField(
                      controller: _appealCtrl,
                      maxLines: 3,
                      maxLength: 500,
                      decoration: const InputDecoration(
                        labelText: 'Appeal reason',
                        hintText: 'Share any context for moderation review...',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: _submitting ? null : _submitAppeal,
                      child: Text(_submitting ? 'Submitting...' : 'Submit appeal'),
                    ),
                  ],
                  const SizedBox(height: 12),
                  TextButton(
                    onPressed: Backend.signOut,
                    child: const Text('Sign out'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
