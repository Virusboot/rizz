import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:image_picker/image_picker.dart';

import 'cloudinary_config.dart';
import 'models.dart';
import 'demo_data.dart';

/// All Firebase calls live here so the UI stays simple.
class Backend {
  Backend._();

  static FirebaseAuth get auth => FirebaseAuth.instance;
  static FirebaseFirestore get db => FirebaseFirestore.instance;
  static FirebaseStorage get storage => FirebaseStorage.instance;

  static String get uid => auth.currentUser!.uid;

  /// True while an account is being deleted, so the UI does not flash the
  /// onboarding screen when the profile document disappears.
  static final ValueNotifier<bool> deleting = ValueNotifier<bool>(false);

  /// Id of the chat that is open on screen, so its pushes are not shown.
  static String? openChatId;

  static CollectionReference<Json> get users => db.collection('users');
  static CollectionReference<Json> get likes => db.collection('likes');
  static CollectionReference<Json> get matches => db.collection('matches');
  static CollectionReference<Json> get blocks => db.collection('blocks');
  static CollectionReference<Json> get eventsCol => db.collection('events');

  static DocumentReference<Json> userRef(String id) => users.doc(id);

  static String matchIdFor(String a, String b) =>
      a.compareTo(b) < 0 ? '${a}_$b' : '${b}_$a';

  // ---------------------------------------------------------------- errors

  static String friendlyError(Object e) {
    if (e is FirebaseAuthException) {
      switch (e.code) {
        case 'invalid-email':
          return 'That email address does not look right.';
        case 'user-disabled':
          return 'This account has been disabled.';
        case 'user-not-found':
        case 'wrong-password':
        case 'invalid-credential':
          return 'Email or password is incorrect.';
        case 'email-already-in-use':
          return 'An account with this email already exists. Try signing in.';
        case 'weak-password':
          return 'Choose a stronger password (at least 8 characters).';
        case 'too-many-requests':
          return 'Too many attempts. Please wait a bit and try again.';
        case 'network-request-failed':
          return 'No internet connection.';
        case 'operation-not-allowed':
          return 'This sign-in method is not enabled in Firebase Console.';
        case 'invalid-verification-code':
          return 'Invalid OTP code. Please check and try again.';
        case 'session-expired':
          return 'OTP expired. Please request a new code.';
        case 'invalid-phone-number':
          return 'Enter a valid phone number with country code.';
        case 'requires-recent-login':
          return 'Please sign in again and retry.';
        case 'credential-already-in-use':
          return 'This Google account is already linked to another Hookin account.';
        case 'provider-already-linked':
          return 'This sign-in method is already linked to your account.';
        case 'account-exists-with-different-credential':
          return 'An account already exists with this email using a different sign-in method.';
      }
      if (e.message != null && e.message!.contains('CONFIGURATION_NOT_FOUND')) {
        return 'Email/Password sign-in is not turned on in Firebase Console. Enable it in Authentication > Sign-in method.';
      }
      return e.message ?? 'Something went wrong.';
    }
    if (e is GoogleSignInException) {
      switch (e.code) {
        case GoogleSignInExceptionCode.canceled:
          return 'Google sign-in was cancelled.';
        case GoogleSignInExceptionCode.clientConfigurationError:
          return 'Google sign-in is not configured correctly.';
        default:
          return e.description ?? 'Google sign-in failed. Please try again.';
      }
    }
    if (e is FirebaseException) {
      if (e.code == 'permission-denied') {
        return 'You do not have permission to do that.';
      }
      if (e.code == 'unavailable') return 'No internet connection.';
      return e.message ?? 'Something went wrong.';
    }
    final s = e.toString();
    return s.startsWith('Exception: ') ? s.substring(11) : s;
  }

  // ------------------------------------------------------------------ auth

  static Future<void> signUp(String email, String password) async {
    final cred = await auth.createUserWithEmailAndPassword(
        email: email.trim(), password: password);
    try {
      await cred.user?.sendEmailVerification();
    } catch (_) {}
  }

  static Future<void> signIn(String email, String password) async {
    await auth.signInWithEmailAndPassword(
        email: email.trim(), password: password);
  }

  static Future<void>? _googleInit;

  static Future<void> _ensureGoogleSignIn() async {
    try {
      await (_googleInit ??= GoogleSignIn.instance.initialize());
    } catch (_) {
      _googleInit = null;
      rethrow;
    }
  }

  static Future<OAuthCredential> _googleCredential() async {
    await _ensureGoogleSignIn();
    final account = await GoogleSignIn.instance.authenticate();
    final idToken = account.authentication.idToken;
    if (idToken == null || idToken.isEmpty) {
      throw Exception('Google sign-in did not return an ID token.');
    }
    return GoogleAuthProvider.credential(idToken: idToken);
  }

  /// Signs in with native Google Sign-In and exchanges the ID token with Firebase Auth.
  static Future<UserCredential> signInWithGoogle() async =>
      auth.signInWithCredential(await _googleCredential());

  /// Links a Google account to the currently signed-in user where supported.
  static Future<void> linkGoogleAccount() async {
    final user = auth.currentUser;
    if (user == null) throw Exception('No user signed in.');
    await user.linkWithCredential(await _googleCredential());
  }

  static Future<void> resetPassword(String email) =>
      auth.sendPasswordResetEmail(email: email.trim());

  /// Sends a real SMS OTP via Firebase Phone Auth.
  static Future<void> sendPhoneOtp({
    required String phoneNumber,
    int? forceResendingToken,
    required void Function(String verificationId, int? resendToken) onCodeSent,
    required void Function(PhoneAuthCredential credential) onAutoVerified,
    required void Function(String error) onFailed,
  }) async {
    await auth.verifyPhoneNumber(
      phoneNumber: phoneNumber,
      timeout: const Duration(seconds: 60),
      forceResendingToken: forceResendingToken,
      verificationCompleted: onAutoVerified,
      verificationFailed: (e) => onFailed(friendlyError(e)),
      codeSent: (verificationId, resendToken) =>
          onCodeSent(verificationId, resendToken),
      codeAutoRetrievalTimeout: (_) {},
    );
  }

  static Future<UserCredential> verifyPhoneOtp(
      String verificationId, String smsCode) {
    final cred = PhoneAuthProvider.credential(
      verificationId: verificationId,
      smsCode: smsCode.trim(),
    );
    return auth.signInWithCredential(cred);
  }

  static Future<void> linkPhoneOtp(
      String verificationId, String smsCode) async {
    final user = auth.currentUser;
    if (user == null) throw Exception('No user signed in.');
    final cred = PhoneAuthProvider.credential(
      verificationId: verificationId,
      smsCode: smsCode.trim(),
    );
    await user.linkWithCredential(cred);
  }

  static Future<void> signOut() async {
    // Stop pushes for this account on this phone.
    try {
      final t = await FirebaseMessaging.instance.getToken();
      if (t != null && auth.currentUser != null) {
        await userRef(uid).collection('tokens').doc(t).delete();
      }
    } catch (_) {}
    try {
      await _ensureGoogleSignIn();
      await GoogleSignIn.instance.signOut();
    } catch (_) {}
    await auth.signOut();
  }

  /// Current user's email address
  static String? get userEmail => auth.currentUser?.email;

  static bool get emailVerified => auth.currentUser?.emailVerified ?? false;

  /// Sends email verification link with rate limit handling
  static Future<void> sendEmailVerification() async {
    final user = auth.currentUser;
    if (user == null) throw Exception('No user logged in.');
    try {
      await user.sendEmailVerification();
    } on FirebaseAuthException catch (e) {
      if (e.code == 'too-many-requests') {
        throw Exception(
            'Verification link already sent recently. Please check your inbox or spam folder.');
      }
      rethrow;
    }
  }

  /// Reloads user from Firebase Auth and returns whether email is verified
  static Future<bool> checkEmailVerification() async {
    final user = auth.currentUser;
    if (user == null) return false;
    await user.reload();
    return auth.currentUser?.emailVerified ?? false;
  }

  /// Returns true if the email is verified, otherwise re-sends the link.
  static Future<bool> checkOrSendEmailVerification() async {
    final user = auth.currentUser;
    if (user == null) return false;
    await user.reload();
    final fresh = auth.currentUser;
    if (fresh != null && fresh.emailVerified) {
      return true;
    }
    await fresh?.sendEmailVerification();
    return false;
  }

  // --------------------------------------------------------------- profile

  static Future<AppUser?> getMe() async {
    final d = await userRef(uid).get();
    if (!d.exists) return null;
    return AppUser.fromDoc(d);
  }

  static Future<void> createProfile({
    required String name,
    required DateTime dob,
    required String gender,
    required String interestedIn,
    required LookingFor intent,
    RelationshipStatus relationshipStatus = RelationshipStatus.single,
    bool showRelationshipStatus = true,
    bool openToFriends = false,
    required String city,
    required List<Prompt> prompts,
    required List<String> photos,
  }) async {
    final age = ageFrom(dob);
    if (!isEligibleAge(age)) {
      throw Exception('Hookin is available for adults aged 18 to 55.');
    }
    if (photos.isEmpty) {
      throw Exception('Please add at least 1 photo to create your profile.');
    }
    final effectiveShowStatus =
        requiresRomanticDisclosure(relationshipStatus)
            ? true
            : showRelationshipStatus;
    final publicStatus = effectiveShowStatus
        ? relationshipStatus.name
        : RelationshipStatus.privateStatus.name;
    final batch = db.batch();
    batch.set(userRef(uid), {
      'name': name.trim(),
      'age': age,
      'gender': gender,
      'interestedIn': interestedIn,
      'intent': intent.name,
      'openToFriends': openToFriends,
      'relationshipStatus': publicStatus,
      'showRelationshipStatus': effectiveShowStatus,
      'city': city.trim(),
      'prompts': prompts.map((p) => p.toMap()).toList(),
      'photos': photos,
      'verified': false,
      'verifyPending': false,
      'paused': false,
      'onboarded': true,
      'ageMin': max(18, age - 8),
      'ageMax': min(55, age + 12),
      'sameCity': false,
      'createdAt': FieldValue.serverTimestamp(),
      'lastActive': FieldValue.serverTimestamp(),
      'lastSparkAt': null,
      'boostUntil': null,
      'lastBoostAt': null,
    });
    // Date of birth & unmasked relationship status are private.
    batch.set(userRef(uid).collection('private').doc('info'), {
      'dob': Timestamp.fromDate(dob),
      'relationshipStatus': relationshipStatus.name,
    });
    await batch.commit();
  }

  static Future<void> updateProfile({
    required String name,
    required String city,
    required LookingFor intent,
    required List<Prompt> prompts,
    required List<String> photos,
    bool? openToFriends,
    RelationshipStatus? relationshipStatus,
    bool? showRelationshipStatus,
    String? occupation,
    String? education,
    String? height,
    List<String>? interests,
  }) async {
    final data = <String, dynamic>{
      'name': name.trim(),
      'city': city.trim(),
      'intent': intent.name,
      'prompts': prompts.map((p) => p.toMap()).toList(),
      'photos': photos,
    };
    if (openToFriends != null) {
      data['openToFriends'] = openToFriends;
    }
    if (relationshipStatus != null) {
      final effectiveShow = requiresRomanticDisclosure(relationshipStatus)
          ? true
          : (showRelationshipStatus ?? true);
      data['showRelationshipStatus'] = effectiveShow;
      data['relationshipStatus'] = effectiveShow
          ? relationshipStatus.name
          : RelationshipStatus.privateStatus.name;
      await userRef(uid).collection('private').doc('info').set(
        {'relationshipStatus': relationshipStatus.name},
        SetOptions(merge: true),
      );
    } else if (showRelationshipStatus != null) {
      data['showRelationshipStatus'] = showRelationshipStatus;
      if (!showRelationshipStatus) {
        data['relationshipStatus'] = RelationshipStatus.privateStatus.name;
      }
    }
    if (occupation != null) data['occupation'] = occupation.trim();
    if (education != null) data['education'] = education.trim();
    if (height != null) data['height'] = height.trim();
    if (interests != null) data['interests'] = interests;
    await userRef(uid).update(data);
  }

  static Future<void> setIntent(LookingFor i) =>
      userRef(uid).update({'intent': i.name});

  static Future<void> updatePrefs({
    required String interestedIn,
    required int ageMin,
    required int ageMax,
    required bool sameCity,
  }) {
    return userRef(uid).update({
      'interestedIn': interestedIn,
      'ageMin': ageMin,
      'ageMax': ageMax,
      'sameCity': sameCity,
    });
  }

  static Future<void> setPaused(bool v) =>
      userRef(uid).update({'paused': v});

  static Future<void> setNotifications(bool v) =>
      userRef(uid).update({'notify': v});

  /// Called once per app open: refreshes lastActive and keeps age current.
  static Future<void> onAppOpen(AppUser me) async {
    final updates = <String, dynamic>{
      'lastActive': FieldValue.serverTimestamp(),
    };
    try {
      final p = await userRef(me.uid).collection('private').doc('info').get();
      final ts = p.data()?['dob'];
      if (ts is Timestamp) {
        final age = ageFrom(ts.toDate());
        if (age != me.age && isEligibleAge(age)) updates['age'] = age;
      }
    } catch (_) {}
    try {
      await userRef(me.uid).update(updates);
    } catch (_) {}
  }

  static Future<void> boost() {
    return userRef(uid).update({
      'boostUntil':
          Timestamp.fromDate(DateTime.now().add(const Duration(minutes: 30))),
      'lastBoostAt': FieldValue.serverTimestamp(),
    });
  }

  // ---------------------------------------------------------------- photos

  static Future<String> _uploadToCloudinary(
    Uint8List bytes, {
    required String folder,
  }) async {
    if (!CloudinaryConfig.isConfigured) {
      throw Exception(
        'Image upload is not configured yet. Add your free Cloudinary cloudName and unsigned uploadPreset in lib/cloudinary_config.dart.',
      );
    }
    final cloud = CloudinaryConfig.cloudName.trim();
    final preset = CloudinaryConfig.uploadPreset.trim();
    final uri = Uri.parse('https://api.cloudinary.com/v1_1/$cloud/image/upload');
    final boundary = '----HookinBoundary${DateTime.now().millisecondsSinceEpoch}';

    final body = BytesBuilder();
    void addField(String name, String value) {
      body.add(utf8.encode(
        '--$boundary\r\n'
        'Content-Disposition: form-data; name="$name"\r\n\r\n'
        '$value\r\n',
      ));
    }

    addField('upload_preset', preset);
    addField('folder', 'hookin/$folder');
    body.add(utf8.encode(
      '--$boundary\r\n'
      'Content-Disposition: form-data; name="file"; filename="upload.jpg"\r\n'
      'Content-Type: image/jpeg\r\n\r\n',
    ));
    body.add(bytes);
    body.add(utf8.encode('\r\n--$boundary--\r\n'));

    final client = HttpClient();
    try {
      final req = await client.postUrl(uri);
      req.headers.set(
        HttpHeaders.contentTypeHeader,
        'multipart/form-data; boundary=$boundary',
      );
      req.add(body.toBytes());
      final res = await req.close();
      final resText = await res.transform(utf8.decoder).join();
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw Exception('Image upload failed (${res.statusCode}).');
      }
      final decoded = jsonDecode(resText) as Map<String, dynamic>;
      final url = decoded['secure_url'] as String?;
      if (url == null || url.isEmpty) {
        throw Exception('Image upload did not return a URL.');
      }
      return url;
    } finally {
      client.close(force: true);
    }
  }

  static Future<String?> pickAndUploadPhoto() async {
    final x = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 720,
      maxHeight: 960,
      imageQuality: 72,
    );
    if (x == null) return null;
    final bytes = await x.readAsBytes();
    if (bytes.length > 6 * 1024 * 1024) {
      throw Exception('Photo must be smaller than 6 MB.');
    }
    return _uploadToCloudinary(bytes, folder: 'photos/$uid');
  }

  static Future<void> deletePhotoFile(String url) async {
    if (!url.startsWith('http')) return;
    if (!url.contains('firebasestorage.googleapis.com')) return;
    try {
      await storage.refFromURL(url).delete();
    } catch (_) {}
  }

  /// Takes a selfie and submits the profile for verification review.
  static Future<bool> submitSelfie(
      {ImageSource source = ImageSource.camera}) async {
    final x = await ImagePicker().pickImage(
      source: source,
      preferredCameraDevice: CameraDevice.front,
      maxWidth: 1080,
      imageQuality: 85,
    );
    if (x == null) return false;
    final bytes = await x.readAsBytes();
    if (bytes.length > 6 * 1024 * 1024) {
      throw Exception('Selfie must be smaller than 6 MB.');
    }
    final selfieUrl =
        await _uploadToCloudinary(bytes, folder: 'verifications/$uid');
    await userRef(uid).collection('private').doc('info').set({
      'verificationSelfieUrl': selfieUrl,
      'verificationSubmittedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
    await userRef(uid).update({'verifyPending': true});
    return true;
  }

  // ------------------------------------------------------------- discovery

  /// People I have blocked. Blocked people cannot look up who blocked them;
  /// the database rules simply refuse their likes.
  static Future<Set<String>> _blockedIds() async {
    final s = await blocks.where('blocker', isEqualTo: uid).get();
    return s.docs.map((d) => d.data()['blocked'] as String).toSet();
  }

  static Future<Set<String>> _likedIds() async {
    final s = await likes.where('from', isEqualTo: uid).get();
    return s.docs.map((d) => d.data()['to'] as String).toSet();
  }

  static Future<Set<String>> _passedIds() async {
    final s = await userRef(uid).collection('passes').get();
    return s.docs.map((d) => d.id).toSet();
  }

  static bool _sameCity(AppUser a, AppUser b) =>
      a.city.trim().toLowerCase() == b.city.trim().toLowerCase();

  static bool _eligible(
    AppUser me,
    AppUser u, {
    DiscoveryMode mode = DiscoveryMode.social,
  }) {
    if (u.suspended) return false;
    if (u.photos.isEmpty) return false;
    if (mode == DiscoveryMode.friendship) {
      if (!u.openToFriends) return false;
      if (u.age < me.ageMin || u.age > me.ageMax) return false;
      if (me.age < u.ageMin || me.age > u.ageMax) return false;
      if ((me.sameCity || u.sameCity) && !_sameCity(me, u)) return false;
      return true;
    }
    if (!wants(me.interestedIn, u.gender)) return false;
    if (!wants(u.interestedIn, me.gender)) return false;
    if (u.age < me.ageMin || u.age > me.ageMax) return false;
    if (me.age < u.ageMin || me.age > u.ageMax) return false;
    if (!intentCompatible(me.intent, u.intent)) return false;
    if ((me.sameCity || u.sameCity) && !_sameCity(me, u)) return false;
    return true;
  }

  static double _score(AppUser me, AppUser u) {
    var s = 0.0;
    if (u.verified) s += 3;
    if (_sameCity(me, u)) s += 2;
    if (u.boosted) s += 6;
    final now = DateTime.now();
    final la = u.lastActive;
    if (la != null && now.difference(la).inDays < 3) s += 1.5;
    final ca = u.createdAt;
    if (ca != null && now.difference(ca).inDays < 7) s += 1;
    s += min(u.photos.length, 4) * 0.25;
    s += min(u.prompts.length, 3) * 0.25;
    return s;
  }

  /// People who match my preferences and I have not liked, passed or blocked.
  static Future<List<AppUser>> candidates(
    AppUser me, {
    DiscoveryMode mode = DiscoveryMode.social,
  }) async {
    final sets = await Future.wait<Set<String>>(
        [_blockedIds(), _likedIds(), _passedIds()]);
    final exclude = <String>{me.uid, ...sets[0], ...sets[1], ...sets[2]};

    Query<Json> q = users
        .where('onboarded', isEqualTo: true)
        .where('paused', isEqualTo: false);
    if (mode == DiscoveryMode.friendship) {
      q = q.where('openToFriends', isEqualTo: true);
    } else {
      if (me.interestedIn == 'men') {
        q = q.where('gender', isEqualTo: 'man');
      } else if (me.interestedIn == 'women') {
        q = q.where('gender', isEqualTo: 'woman');
      }
      // Newest first, in pages. Keep paging until there are enough people.
      q = q.orderBy('createdAt', descending: true);
    }

    final rnd = Random();
    final scored = <MapEntry<AppUser, double>>[];
    DocumentSnapshot<Json>? cursor;
    try {
      for (var page = 0; page < 3; page++) {
        var pq = q.limit(50);
        if (cursor != null) pq = pq.startAfterDocument(cursor);
        final snap = await pq.get();
        for (final d in snap.docs) {
          if (exclude.contains(d.id)) continue;
          final u = AppUser.fromDoc(d);
          if (!_eligible(me, u, mode: mode)) continue;
          scored.add(MapEntry(u, _score(me, u) + rnd.nextDouble() * 2));
        }
        if (snap.docs.length < 50 || scored.length >= 40) break;
        cursor = snap.docs.last;
      }
    } on FirebaseException catch (e) {
      if (e.code != 'failed-precondition' && e.code != 'permission-denied') {
        rethrow;
      }
    }
    scored.sort((a, b) => b.value.compareTo(a.value));
    final result = scored.map((e) => e.key).toList();
    if (!kDebugMode) return result;
    final demoCandidates = kDemoProfiles.where((u) {
      if (exclude.contains(u.uid)) return false;
      if (!_eligible(me, u, mode: mode)) return false;
      return true;
    }).toList();
    return [...result, ...demoCandidates];
  }

  static Future<AppUser?> _safeUser(String id) async {
    if (id.startsWith('demo_')) {
      if (!kDebugMode) return null;
      try {
        return kDemoProfiles.firstWhere((u) => u.uid == id);
      } catch (_) {
        return null;
      }
    }
    try {
      final d = await userRef(id).get();
      if (!d.exists) return null;
      final u = AppUser.fromDoc(d);
      return (u.onboarded && !u.suspended) ? u : null;
    } catch (_) {
      return null;
    }
  }

  /// People who liked me and I have not answered yet.
  static Future<List<LikeItem>> likesReceived([AppUser? me]) async {
    final sets = await Future.wait<Set<String>>(
        [_blockedIds(), _likedIds(), _passedIds()]);
    final exclude = <String>{...sets[0], ...sets[1], ...sets[2]};

    final out = <LikeItem>[];
    try {
      final snap = await likes.where('to', isEqualTo: uid).get();
      final docs = snap.docs
          .where((d) => !exclude.contains(d.data()['from'] as String))
          .toList();
      docs.sort((a, b) {
        final sa = (a.data()['spark'] ?? false) as bool;
        final sb = (b.data()['spark'] ?? false) as bool;
        if (sa != sb) return sa ? -1 : 1;
        final ta = (a.data()['createdAt'] as Timestamp?)?.toDate();
        final tb = (b.data()['createdAt'] as Timestamp?)?.toDate();
        return (tb ?? DateTime.now()).compareTo(ta ?? DateTime.now());
      });

      final limited = docs.take(60).toList();
      final people = await Future.wait<AppUser?>(
          limited.map((d) => _safeUser(d.data()['from'] as String)));
      for (var i = 0; i < limited.length; i++) {
        final u = people[i];
        if (u == null) continue;
        final m = limited[i].data();
        out.add(LikeItem(
          u,
          (m['spark'] ?? false) as bool,
          (m['createdAt'] as Timestamp?)?.toDate(),
          comment: m['comment'] as String?,
        ));
      }
    } on FirebaseException catch (e) {
      if (e.code != 'failed-precondition' && e.code != 'permission-denied') {
        rethrow;
      }
    }

    // If fewer than 3 real likes, provide demo likes matching the user's preferences
    if (kDebugMode && out.length < 3) {
      final myUser = me ?? await getMe();
      final showGender = myUser?.interestedIn;
      final candidates = kDemoProfiles.where((d) {
        if (exclude.contains(d.uid)) return false;
        if (showGender != null && !wants(showGender, d.gender)) return false;
        return true;
      }).toList();

      for (var i = 0; i < candidates.length && out.length < 3; i++) {
        final d = candidates[i];
        if (out.any((item) => item.user.uid == d.uid)) continue;
        // Mark the first demo like with spark: true for an exciting VIP demo experience!
        final isSpark = out.isEmpty && i == 0;
        out.add(LikeItem(
          d,
          isSpark,
          DateTime.now().subtract(Duration(hours: (i + 1) * 2 + 1)),
        ));
      }
    }

    return out;
  }

  // ---------------------------------------------------------- like / match

  /// Likes [other]. Returns the match id if it became a match, else null.
  /// Runs in a transaction so two people liking at once still match.
  static Future<String?> like(AppUser me, AppUser other,
      {bool spark = false, String? comment}) async {
    if (spark && !me.canSpark) {
      throw Exception('You have already used this week\'s Spark.');
    }
    final myId = uid;
    final cleanComment = comment?.trim();
    try {
      return await _likeTx(myId, me, other, spark, cleanComment);
    } on FirebaseException catch (e) {
      if (other.uid.startsWith('demo_')) {
        final id = matchIdFor(myId, other.uid);
        try {
          await likes.doc('${myId}_${other.uid}').set({
            'from': myId,
            'to': other.uid,
            'spark': spark,
            if (cleanComment != null && cleanComment.isNotEmpty)
              'comment': cleanComment,
            'createdAt': FieldValue.serverTimestamp(),
          });
        } catch (_) {}
        try {
          await matches.doc(id).set({
            'users': [myId, other.uid],
            'info': {
              myId: {'name': me.name, 'photo': me.mainPhoto ?? ''},
              other.uid: {'name': other.name, 'photo': other.mainPhoto ?? ''},
            },
            'createdAt': FieldValue.serverTimestamp(),
            'lastMessage': (cleanComment != null && cleanComment.isNotEmpty)
                ? cleanComment
                : 'Hey! Nice to connect with you!',
            'lastSender': (cleanComment != null && cleanComment.isNotEmpty)
                ? myId
                : other.uid,
            'lastMessageAt': FieldValue.serverTimestamp(),
          });
          if (cleanComment != null && cleanComment.isNotEmpty) {
            await matches.doc(id).collection('messages').doc().set({
              'sender': myId,
              'text': cleanComment,
              'createdAt': FieldValue.serverTimestamp(),
            });
            _scheduleDemoReply(id, other.uid, cleanComment);
          } else {
            await matches.doc(id).collection('messages').doc().set({
              'sender': other.uid,
              'text': 'Hey! Nice to connect with you! How is your day going?',
              'createdAt': FieldValue.serverTimestamp(),
            });
          }
        } catch (_) {}
        if (spark) {
          try {
            await userRef(myId).update({'lastSparkAt': FieldValue.serverTimestamp()});
          } catch (_) {}
        }
        return id;
      }
      // The database refuses likes to people who blocked you. Move on quietly.
      if (e.code == 'permission-denied') {
        try {
          await pass(other.uid);
        } catch (_) {}
        return null;
      }
      rethrow;
    }
  }

  static Future<String?> _likeTx(
      String myId, AppUser me, AppUser other, bool spark, String? comment) {
    return db.runTransaction<String?>((tx) async {
      final theirs = await tx.get(likes.doc('${other.uid}_$myId'));
      final id = matchIdFor(myId, other.uid);
      final existingMatch = await tx.get(matches.doc(id));
      tx.set(likes.doc('${myId}_${other.uid}'), {
        'from': myId,
        'to': other.uid,
        'spark': spark,
        if (comment != null && comment.isNotEmpty) 'comment': comment,
        'createdAt': FieldValue.serverTimestamp(),
      });
      if (spark) {
        tx.update(userRef(myId), {'lastSparkAt': FieldValue.serverTimestamp()});
      }
      final isDemo = other.uid.startsWith('demo_');
      if (!theirs.exists && !isDemo) return null;
      if (existingMatch.exists) return id;
      final hasComment = comment != null && comment.isNotEmpty;
      tx.set(matches.doc(id), {
        'users': [myId, other.uid],
        'info': {
          myId: {'name': me.name, 'photo': me.mainPhoto ?? ''},
          other.uid: {'name': other.name, 'photo': other.mainPhoto ?? ''},
        },
        'createdAt': FieldValue.serverTimestamp(),
        'lastMessage': hasComment
            ? comment
            : (isDemo ? 'Hey! Nice to connect with you!' : ''),
        'lastSender': hasComment ? myId : (isDemo ? other.uid : ''),
        'lastMessageAt': FieldValue.serverTimestamp(),
      });
      if (hasComment) {
        tx.set(matches.doc(id).collection('messages').doc(), {
          'sender': myId,
          'text': comment,
          'createdAt': FieldValue.serverTimestamp(),
        });
      } else if (isDemo) {
        tx.set(matches.doc(id).collection('messages').doc(), {
          'sender': other.uid,
          'text': 'Hey! Nice to connect with you! How is your day going?',
          'createdAt': FieldValue.serverTimestamp(),
        });
      }
      return id;
    });
  }

  static Future<void> pass(String otherId) => userRef(uid)
      .collection('passes')
      .doc(otherId)
      .set({'createdAt': FieldValue.serverTimestamp()});

  static Future<void> undoPass(String otherId) =>
      userRef(uid).collection('passes').doc(otherId).delete();

  // ------------------------------------------------------------------ chat

  static Stream<List<MatchItem>> watchMatches() {
    return matches.where('users', arrayContains: uid).snapshots().map((s) {
      final l = s.docs.map(MatchItem.fromDoc).toList();
      l.sort((a, b) =>
          (b.lastAt ?? DateTime.now()).compareTo(a.lastAt ?? DateTime.now()));
      return l;
    });
  }

  static Stream<List<ChatMsg>> watchMessages(String matchId) {
    return matches
        .doc(matchId)
        .collection('messages')
        .orderBy('createdAt', descending: true)
        .limit(200)
        .snapshots()
        .map((s) => s.docs.map(ChatMsg.fromDoc).toList());
  }

  static final List<String> _demoReplies = [
    "Hey, good to connect with you. How's your day going?",
    "I love that. What are your favorite things to do on weekends?",
    "Totally agree with you. By the way, coffee or tea?",
    "That sounds great. Tell me, what's your go-to weekend plan?",
    "You seem really fun to talk to. What kind of music or movies do you like?",
    "I was actually just thinking about that. Great minds think alike.",
    "Such a good vibe. We should definitely share our favorite food spots sometime.",
  ];

  static void _scheduleDemoReply(
      String matchId, String demoId, String userMessage) {
    Future.delayed(const Duration(milliseconds: 1600), () async {
      try {
        final rnd = Random();
        final replyText = _demoReplies[rnd.nextInt(_demoReplies.length)];
        final mRef = matches.doc(matchId);
        final batch = db.batch();
        batch.set(mRef.collection('messages').doc(), {
          'sender': demoId,
          'text': replyText,
          'createdAt': FieldValue.serverTimestamp(),
        });
        batch.update(mRef, {
          'lastMessage':
              replyText.length > 80 ? replyText.substring(0, 80) : replyText,
          'lastSender': demoId,
          'lastMessageAt': FieldValue.serverTimestamp(),
        });
        await batch.commit();
      } catch (_) {}
    });
  }

  static Future<void> sendMessage(String matchId, String text,
      {String? otherId}) async {
    final t = text.trim();
    if (t.isEmpty) return;
    if (t.length > 1000) throw Exception('Message is too long.');
    final mRef = matches.doc(matchId);
    final batch = db.batch();
    batch.set(mRef.collection('messages').doc(), {
      'sender': uid,
      'text': t,
      'createdAt': FieldValue.serverTimestamp(),
    });
    batch.update(mRef, {
      'lastMessage': t.length > 80 ? t.substring(0, 80) : t,
      'lastSender': uid,
      'lastMessageAt': FieldValue.serverTimestamp(),
    });
    await batch.commit();

    if (kDebugMode && otherId != null && otherId.startsWith('demo_')) {
      _scheduleDemoReply(matchId, otherId, t);
    }
  }

  static Future<void> markChatRead(String matchId) async {
    try {
      await matches.doc(matchId).update({
        'readAt.$uid': FieldValue.serverTimestamp(),
      });
    } catch (_) {}
  }

  static Future<void> setTyping(String matchId, bool typing) async {
    try {
      await matches.doc(matchId).update({
        'typing.$uid':
            typing ? FieldValue.serverTimestamp() : FieldValue.delete(),
      });
    } catch (_) {}
  }

  static Future<void> sendImageMessage(String matchId,
      {String? otherId}) async {
    final x = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 1080,
      maxHeight: 1440,
      imageQuality: 80,
    );
    if (x == null) return;
    final bytes = await x.readAsBytes();
    if (bytes.length > 5 * 1024 * 1024) {
      throw Exception('Image must be smaller than 5 MB.');
    }
    final mediaUrl =
        await _uploadToCloudinary(bytes, folder: 'chat_media/$matchId/$uid');

    final mRef = matches.doc(matchId);
    final batch = db.batch();
    batch.set(mRef.collection('messages').doc(), {
      'sender': uid,
      'text': 'Photo',
      'imageUrl': mediaUrl,
      'createdAt': FieldValue.serverTimestamp(),
    });
    batch.update(mRef, {
      'lastMessage': 'Sent a photo',
      'lastSender': uid,
      'lastMessageAt': FieldValue.serverTimestamp(),
    });
    await batch.commit();

    if (kDebugMode && otherId != null && otherId.startsWith('demo_')) {
      _scheduleDemoReply(matchId, otherId, 'Nice photo!');
    }
  }

  static Future<void> _deleteRefs(List<DocumentReference<Json>> refs,
      {int chunk = 400}) async {
    for (var i = 0; i < refs.length; i += chunk) {
      final batch = db.batch();
      for (final r in refs.skip(i).take(chunk)) {
        batch.delete(r);
      }
      await batch.commit();
    }
  }

  static Future<void> _deletePairLikes(String a, String b) async {
    for (final docId in ['${a}_$b', '${b}_$a']) {
      try {
        await likes.doc(docId).delete();
      } catch (_) {}
    }
  }

  /// Deletes a match, its messages, and mutual like docs. Used for unmatch and block.
  static Future<void> removeMatch(String matchId) async {
    final matchDoc = await matches.doc(matchId).get();
    final usersList = matchDoc.exists
        ? List<String>.from((matchDoc.data()?['users'] ?? <dynamic>[]) as List)
        : <String>[];
    while (true) {
      final msgs =
          await matches.doc(matchId).collection('messages').limit(200).get();
      if (msgs.docs.isEmpty) break;
      // Small batches: each message delete runs a rules lookup, and a
      // batch may only do 20 lookups.
      await _deleteRefs(msgs.docs.map((d) => d.reference).toList(), chunk: 10);
    }
    if (matchDoc.exists) {
      await matches.doc(matchId).delete();
    }
    if (usersList.length == 2) {
      await _deletePairLikes(usersList[0], usersList[1]);
    }
  }

  // ---------------------------------------------------------------- events

  static final Set<String> _localDemoRsvps = <String>{};
  static final List<HookinEvent> _localCreatedEvents = <HookinEvent>[];

  static Future<List<HookinEvent>> events() async {
    final blocked = await _blockedIds();
    final raw = <HookinEvent>[
      ...(kDebugMode ? _localCreatedEvents : const <HookinEvent>[])
    ];
    final cutoff = Timestamp.fromDate(
        DateTime.now().subtract(const Duration(hours: 2)));
    final snap = await eventsCol
        .where('dateTime', isGreaterThanOrEqualTo: cutoff)
        .orderBy('dateTime')
        .limit(40)
        .get();
    for (final d in snap.docs) {
      raw.add(HookinEvent.fromDoc(d));
    }

    if (kDebugMode) {
      for (final e in kDemoEvents) {
        if (raw.any((x) => x.id == e.id)) continue;
        final joined = _localDemoRsvps.contains(e.id);
        final list = joined ? <String>[...e.attendees, uid] : e.attendees;
        raw.add(e.copyWith(attendees: list));
      }
    }
    final out = HookinEvent.filterPublicEvents(raw, blockedUserIds: blocked);
    out.sort((a, b) => a.dateTime.compareTo(b.dateTime));
    return out;
  }

  static Future<void> toggleEventRsvp(HookinEvent e, bool join) async {
    if (e.cancelled) throw Exception('This event has been cancelled.');
    if (e.dateTime.isBefore(DateTime.now().subtract(const Duration(hours: 2)))) {
      throw Exception('This event has already ended.');
    }
    if (join &&
        !e.attendees.contains(uid) &&
        e.attendees.length >= e.maxAttendees) {
      throw Exception('This event is at full capacity.');
    }
    if (kDebugMode && (e.id.startsWith('demo_') || e.id.startsWith('local_'))) {
      if (join) {
        _localDemoRsvps.add(e.id);
      } else {
        _localDemoRsvps.remove(e.id);
      }
      final idx = _localCreatedEvents.indexWhere((x) => x.id == e.id);
      if (idx != -1) {
        final cur = _localCreatedEvents[idx];
        final next = join
            ? <String>{...cur.attendees, uid}.toList()
            : cur.attendees.where((id) => id != uid).toList();
        _localCreatedEvents[idx] = cur.copyWith(attendees: next);
      }
      return;
    }
    await db.runTransaction<void>((tx) async {
      final ref = eventsCol.doc(e.id);
      final snap = await tx.get(ref);
      if (!snap.exists) throw Exception('Event not found.');
      final data = snap.data()!;
      if ((data['cancelled'] ?? false) as bool) {
        throw Exception('This event has been cancelled.');
      }
      final eventAt = (data['dateTime'] as Timestamp?)?.toDate();
      if (eventAt != null &&
          eventAt.isBefore(DateTime.now().subtract(const Duration(hours: 2)))) {
        throw Exception('This event has already ended.');
      }
      final attendees =
          List<String>.from((data['attendees'] ?? <dynamic>[]) as List);
      final maxCap = (data['maxAttendees'] ?? 24) as int;
      if (join) {
        if (attendees.contains(uid)) return;
        if (attendees.length >= maxCap) {
          throw Exception('This event is at full capacity.');
        }
        attendees.add(uid);
      } else {
        attendees.remove(uid);
      }
      tx.update(ref, {'attendees': attendees});
    });
  }

  static Future<void> createEvent({
    required AppUser host,
    required String title,
    required String category,
    required String city,
    required String description,
    required DateTime dateTime,
  }) async {
    await eventsCol.add({
      'title': title.trim(),
      'category': category,
      'city': city.trim(),
      'description': description.trim(),
      'dateTime': Timestamp.fromDate(dateTime),
      'hostId': host.uid,
      'hostName': host.name,
      'attendees': [host.uid],
      'maxAttendees': 24,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  static Future<void> cancelEvent(String eventId) async {
    if (eventId.startsWith('local_')) {
      final idx = _localCreatedEvents.indexWhere((x) => x.id == eventId);
      if (idx != -1) {
        _localCreatedEvents[idx] =
            _localCreatedEvents[idx].copyWith(cancelled: true);
      }
      return;
    }
    await eventsCol.doc(eventId).update({'cancelled': true});
  }

  static Future<void> updateEvent({
    required String eventId,
    required String title,
    required String category,
    required String city,
    required String description,
    required DateTime dateTime,
  }) async {
    final doc = await eventsCol.doc(eventId).get();
    if (!doc.exists) throw Exception('Event not found.');
    if (doc.data()?['hostId'] != uid) {
      throw Exception('Only the host can edit this event.');
    }
    await eventsCol.doc(eventId).update({
      'title': title.trim(),
      'category': category,
      'city': city.trim(),
      'description': description.trim(),
      'dateTime': Timestamp.fromDate(dateTime),
    });
  }

  static Future<void> deleteEvent(String eventId) async {
    if (eventId.startsWith('local_')) {
      _localCreatedEvents.removeWhere((x) => x.id == eventId);
      return;
    }
    final doc = await eventsCol.doc(eventId).get();
    if (!doc.exists) return;
    if (doc.data()?['hostId'] != uid) {
      throw Exception('Only the host can delete this event.');
    }
    await eventsCol.doc(eventId).delete();
  }

  static Future<void> reportEvent(String eventId, String reason,
      {String? explanation}) async {
    await db.collection('reports').add({
      'reporter': uid,
      'reportedEvent': eventId,
      'reason': reason,
      if (explanation != null && explanation.trim().isNotEmpty)
        'explanation': explanation.trim(),
      'type': 'event',
      'status': moderationStatusCode(ModerationStatus.open),
      'auditTrail': [
        {
          'action': 'REPORT_CREATED',
          'by': uid,
          'at': DateTime.now().toUtc().toIso8601String(),
        }
      ],
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  // ---------------------------------------------------------------- safety

  static Future<void> block(String otherId) async {
    await blocks.doc('${uid}_$otherId').set({
      'blocker': uid,
      'blocked': otherId,
      'createdAt': FieldValue.serverTimestamp(),
    });
    await _deletePairLikes(uid, otherId);
    await removeMatch(matchIdFor(uid, otherId));
  }

  static Future<void> unblock(String otherId) =>
      blocks.doc('${uid}_$otherId').delete();

  static Future<List<BlockedUser>> blockedList() async {
    final s = await blocks.where('blocker', isEqualTo: uid).get();
    final ids = s.docs.map((d) => d.data()['blocked'] as String).toList();
    final people = await Future.wait<AppUser?>(ids.map(_safeUser));
    final out = <BlockedUser>[];
    for (var i = 0; i < ids.length; i++) {
      out.add(BlockedUser(ids[i], people[i]?.name ?? 'Hookin member'));
    }
    return out;
  }

  /// Files a report. If it came from a chat, the last messages are attached
  /// as evidence because the chat is deleted when the user is blocked.
  static Future<void> report(String otherId, String reason,
      {String? matchId, String? explanation}) async {
    final evidence = <Json>[];
    if (matchId != null) {
      try {
        final s = await matches
            .doc(matchId)
            .collection('messages')
            .orderBy('createdAt', descending: true)
            .limit(10)
            .get();
        for (final d in s.docs) {
          final m = d.data();
          evidence.add({'sender': m['sender'], 'text': m['text']});
        }
      } catch (_) {}
    }
    await db.collection('reports').add({
      'reporter': uid,
      'reported': otherId,
      'reason': reason,
      if (explanation != null && explanation.trim().isNotEmpty)
        'explanation': explanation.trim(),
      'type': matchId != null ? 'message' : 'profile',
      'matchId': matchId,
      'evidence': evidence,
      'status': moderationStatusCode(ModerationStatus.open),
      'auditTrail': [
        {
          'action': 'REPORT_CREATED',
          'by': uid,
          'at': DateTime.now().toUtc().toIso8601String(),
        }
      ],
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  static Future<void> submitAppeal(String reason) async {
    await db.collection('reports').add({
      'reporter': uid,
      'type': 'appeal',
      'reason': reason.trim(),
      'status': moderationStatusCode(ModerationStatus.appealed),
      'auditTrail': [
        {
          'action': 'APPEAL_SUBMITTED',
          'by': uid,
          'at': DateTime.now().toUtc().toIso8601String(),
        }
      ],
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  // --------------------------------------------------------------- account

  /// Permanently deletes the account and its Firebase/Firestore data.
  /// Note: Cloudinary unsigned uploads do not support client-side deletion
  /// without an API secret, so previously uploaded CDN URLs are not deleted.
  static Future<void> deleteAccount([String? password]) async {
    final user = auth.currentUser;
    if (user == null) return;
    final hasPassword =
        user.providerData.any((p) => p.providerId == 'password');
    final hasGoogle =
        user.providerData.any((p) => p.providerId == 'google.com');
    final email = user.email;
    if (hasPassword && email != null) {
      if (password == null || password.isEmpty) {
        throw Exception('Enter your password to confirm deletion.');
      }
      await user.reauthenticateWithCredential(
          EmailAuthProvider.credential(email: email, password: password));
    } else if (hasGoogle) {
      await user.reauthenticateWithCredential(await _googleCredential());
    } else {
      final lastSignIn = user.metadata.lastSignInTime;
      final stale = lastSignIn == null ||
          DateTime.now().difference(lastSignIn).inMinutes >= 5;
      if (stale) {
        throw Exception(
          'Please sign out and sign in again before deleting your account.',
        );
      }
    }

    deleting.value = true;
    final partialFailures = <String>[];
    try {
      final id = user.uid;

      final ms = await matches.where('users', arrayContains: id).get();
      for (final m in ms.docs) {
        try {
          await removeMatch(m.id);
        } catch (_) {
          partialFailures.add('match:${m.id}');
        }
      }

      // Clean up call documents & candidate subcollections where this user participated.
      final callerCalls =
          await db.collection('calls').where('callerId', isEqualTo: id).get();
      final calleeCalls =
          await db.collection('calls').where('calleeId', isEqualTo: id).get();
      for (final c in [...callerCalls.docs, ...calleeCalls.docs]) {
        for (final sub in const ['callerCandidates', 'calleeCandidates']) {
          try {
            final candSnap = await c.reference.collection(sub).limit(400).get();
            if (candSnap.docs.isNotEmpty) {
              await _deleteRefs(candSnap.docs.map((d) => d.reference).toList(),
                  chunk: 10);
            }
          } catch (_) {
            partialFailures.add('call_candidates:${c.id}');
          }
        }
        try {
          await c.reference.delete();
        } catch (_) {
          partialFailures.add('call:${c.id}');
        }
      }

      // Delete events hosted by this user, and remove this user from other events' attendees.
      final hostedEvents =
          await eventsCol.where('hostId', isEqualTo: id).get();
      final hostedIds = hostedEvents.docs.map((d) => d.id).toSet();
      if (hostedEvents.docs.isNotEmpty) {
        try {
          await _deleteRefs(
              hostedEvents.docs.map((d) => d.reference).toList(),
              chunk: 10);
        } catch (_) {
          partialFailures.add('hosted_events');
        }
      }

      final rsvpedEvents =
          await eventsCol.where('attendees', arrayContains: id).get();
      for (final ev in rsvpedEvents.docs) {
        if (hostedIds.contains(ev.id)) continue;
        try {
          await db.runTransaction<void>((tx) async {
            final snap = await tx.get(ev.reference);
            if (!snap.exists) return;
            final attendees = List<String>.from(
                (snap.data()?['attendees'] ?? <dynamic>[]) as List);
            if (attendees.remove(id)) {
              tx.update(ev.reference, {'attendees': attendees});
            }
          });
        } catch (_) {
          partialFailures.add('event_rsvp:${ev.id}');
        }
      }

      final sent = await likes.where('from', isEqualTo: id).get();
      final recv = await likes.where('to', isEqualTo: id).get();
      await _deleteRefs([
        ...sent.docs.map((d) => d.reference),
        ...recv.docs.map((d) => d.reference),
      ]);

      final passes = await userRef(id).collection('passes').get();
      final tokens = await userRef(id).collection('tokens').get();
      final myBlocks = await blocks.where('blocker', isEqualTo: id).get();
      await _deleteRefs([
        ...passes.docs.map((d) => d.reference),
        ...tokens.docs.map((d) => d.reference),
        ...myBlocks.docs.map((d) => d.reference),
      ]);

      await _deleteRefs([
        userRef(id).collection('private').doc('info'),
        userRef(id),
      ]);
      await user.delete();
      try {
        await _ensureGoogleSignIn();
        await GoogleSignIn.instance.signOut();
      } catch (_) {}
      if (partialFailures.isNotEmpty) {
        debugPrint(
            'Account deleted with partial cleanup warnings: ${partialFailures.join(', ')}');
      }
    } finally {
      deleting.value = false;
    }
  }
}

/// Shared list of people to show in Discover and Sparks.
class PoolController extends ChangeNotifier {
  List<AppUser> pool = <AppUser>[];
  bool loading = true;
  String? error;
  AppUser? lastPassed;
  bool _disposed = false;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> load(
    AppUser me, {
    DiscoveryMode mode = DiscoveryMode.social,
  }) async {
    loading = true;
    error = null;
    _notify();
    try {
      pool = await Backend.candidates(me, mode: mode);
    } catch (e) {
      error = Backend.friendlyError(e);
    }
    loading = false;
    _notify();
  }

  void removeUser(String id) {
    pool = pool.where((u) => u.uid != id).toList();
    _notify();
  }

  void passed(AppUser u) {
    lastPassed = u;
    removeUser(u.uid);
  }

  AppUser? undoPass() {
    final u = lastPassed;
    if (u == null) return null;
    pool = [u, ...pool];
    lastPassed = null;
    _notify();
    return u;
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
