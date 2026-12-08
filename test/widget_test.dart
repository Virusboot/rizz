import 'dart:typed_data';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rizz/backend.dart';
import 'package:rizz/call_config.dart';
import 'package:rizz/call_service.dart';
import 'package:rizz/cloudinary_config.dart';
import 'package:rizz/models.dart';

void main() {
  test('ageFrom counts full years only including leap-year birthdays', () {
    final now = DateTime.now();
    expect(ageFrom(DateTime(now.year - 20, now.month, now.day)), 20);
    // One day before the 20th birthday.
    expect(ageFrom(DateTime(now.year - 20, now.month, now.day + 1)), 19);
    // Leap-year birthday (Feb 29, 2000) is always >= 25 in 2026+.
    expect(ageFrom(DateTime(2000, 2, 29)) >= 25, isTrue);
  });

  test('isEligibleAge enforces 18-55 inclusive boundaries', () {
    expect(isEligibleAge(17), isFalse);
    expect(isEligibleAge(18), isTrue);
    expect(isEligibleAge(35), isTrue);
    expect(isEligibleAge(55), isTrue);
    expect(isEligibleAge(56), isFalse);
  });

  test('wants matches gender to interest', () {
    expect(wants('men', 'man'), isTrue);
    expect(wants('men', 'woman'), isFalse);
    expect(wants('women', 'woman'), isTrue);
    expect(wants('women', 'nonbinary'), isFalse);
    expect(wants('everyone', 'nonbinary'), isTrue);
  });

  test('intent compatibility', () {
    expect(intentCompatible(LookingFor.dating, LookingFor.dating), isTrue);
    expect(intentCompatible(LookingFor.dating, LookingFor.casual), isFalse);
    expect(intentCompatible(LookingFor.both, LookingFor.casual), isTrue);
    expect(intentCompatible(LookingFor.dating, LookingFor.both), isTrue);
  });

  test('intentFrom falls back to both', () {
    expect(intentFrom('dating'), LookingFor.dating);
    expect(intentFrom('casual'), LookingFor.casual);
    expect(intentFrom(null), LookingFor.both);
    expect(intentFrom('nonsense'), LookingFor.both);
  });

  test('RelationshipStatus serialization, Second Chances, and disclosure', () {
    expect(statusFrom('divorced'), RelationshipStatus.divorced);
    expect(statusFrom('unknown'), RelationshipStatus.single);
    expect(isSecondChancesStatus(RelationshipStatus.divorced), isTrue);
    expect(isSecondChancesStatus(RelationshipStatus.separated), isTrue);
    expect(isSecondChancesStatus(RelationshipStatus.widowed), isTrue);
    expect(isSecondChancesStatus(RelationshipStatus.single), isFalse);
    expect(requiresRomanticDisclosure(RelationshipStatus.married), isTrue);
    expect(requiresRomanticDisclosure(RelationshipStatus.partnered), isTrue);
    expect(requiresRomanticDisclosure(RelationshipStatus.single), isFalse);
  });

  test('compatibilityScore reflects shared interests, city, and intent', () {
    const me = AppUser(
      uid: 'u1',
      name: 'Me',
      age: 26,
      gender: 'man',
      interestedIn: 'women',
      intent: LookingFor.dating,
      city: 'Mumbai',
      prompts: [],
      photos: ['p1'],
      interests: ['Travel', 'Music', 'Food'],
      verified: true,
      verifyPending: false,
      paused: false,
      notify: true,
      onboarded: true,
      ageMin: 21,
      ageMax: 35,
      sameCity: false,
    );
    const highMatch = AppUser(
      uid: 'u2',
      name: 'High',
      age: 25,
      gender: 'woman',
      interestedIn: 'men',
      intent: LookingFor.dating,
      city: 'Mumbai',
      prompts: [],
      photos: ['p2'],
      interests: ['Travel', 'Music', 'Food'],
      verified: true,
      verifyPending: false,
      paused: false,
      notify: true,
      onboarded: true,
      ageMin: 22,
      ageMax: 32,
      sameCity: false,
    );
    const lowMatch = AppUser(
      uid: 'u3',
      name: 'Low',
      age: 25,
      gender: 'woman',
      interestedIn: 'men',
      intent: LookingFor.casual,
      city: 'Goa',
      prompts: [],
      photos: ['p3'],
      interests: ['Gaming'],
      verified: false,
      verifyPending: false,
      paused: false,
      notify: true,
      onboarded: true,
      ageMin: 22,
      ageMax: 32,
      sameCity: false,
    );
    expect(compatibilityScore(me, highMatch), greaterThan(compatibilityScore(me, lowMatch)));
  });

  test('DiscoveryMode labels match PRD v2.0', () {
    expect(modeLabel(DiscoveryMode.love), 'Love');
    expect(modeLabel(DiscoveryMode.casual), 'Casual');
    expect(modeLabel(DiscoveryMode.friendship), 'Friendship');
    expect(modeLabel(DiscoveryMode.social), 'Social');
  });

  test('normalizePhone and isValidE164Phone enforce +91 default and E.164', () {
    expect(normalizePhone('9876543210'), '+919876543210');
    expect(normalizePhone('09876543210'), '+919876543210');
    expect(normalizePhone('+1 415 555 0199'), '+14155550199');
    expect(isValidE164Phone('+919876543210'), isTrue);
    expect(isValidE164Phone('9876543210'), isFalse);
    expect(isValidE164Phone('+9112345'), isFalse);
  });

  test('ModerationStatus codes match backend workflow states', () {
    expect(moderationStatusCode(ModerationStatus.open), 'OPEN');
    expect(moderationStatusCode(ModerationStatus.underReview), 'UNDER_REVIEW');
    expect(moderationStatusCode(ModerationStatus.actionTaken), 'ACTION_TAKEN');
    expect(moderationStatusCode(ModerationStatus.dismissed), 'DISMISSED');
    expect(moderationStatusCode(ModerationStatus.appealed), 'APPEALED');
  });

  test('MatchItem typing expires after 5s and read receipts track lastAt', () {
    final now = DateTime.now();
    final activeTyping = MatchItem(
      id: 'm1',
      users: const ['u1', 'u2'],
      info: const {},
      lastMessage: 'Hi',
      lastSender: 'u1',
      lastAt: now.subtract(const Duration(minutes: 1)),
      readAt: {'u2': now},
      typing: {'u2': now.subtract(const Duration(seconds: 2))},
    );
    expect(activeTyping.isOtherTyping('u1', now: now), isTrue);
    expect(activeTyping.isLastMessageReadByOther('u1'), isTrue);

    final staleTyping = MatchItem(
      id: 'm2',
      users: const ['u1', 'u2'],
      info: const {},
      lastMessage: 'Hi',
      lastSender: 'u1',
      lastAt: now,
      readAt: {'u2': now.subtract(const Duration(minutes: 2))},
      typing: {'u2': now.subtract(const Duration(seconds: 8))},
    );
    expect(staleTyping.isOtherTyping('u1', now: now), isFalse);
    expect(staleTyping.isLastMessageReadByOther('u1'), isFalse);
  });

  test('CallConfig uses free Google STUN and unified-plan SDP', () {
    final cfg = CallConfig.buildPeerConfig();
    expect(cfg['sdpSemantics'], 'unified-plan');
    final servers = cfg['iceServers'] as List;
    expect(servers.length, 4);
    expect(servers.first['urls'], contains('stun.l.google.com'));
  });

  test('CallStatus and CallRecord expiry handle call lifecycle', () {
    expect(callStatusFrom('ringing'), CallStatus.ringing);
    expect(callStatusFrom('accepted'), CallStatus.accepted);
    expect(isTerminalCallStatus(CallStatus.ringing), isFalse);
    expect(isTerminalCallStatus(CallStatus.accepted), isFalse);
    expect(isTerminalCallStatus(CallStatus.ended), isTrue);
    expect(isTerminalCallStatus(CallStatus.missed), isTrue);

    final now = DateTime.now();
    final active = CallRecord(
      id: 'c1',
      callerId: 'u1',
      calleeId: 'u2',
      matchId: 'u1_u2',
      callType: CallType.video,
      status: CallStatus.ringing,
      expiresAt: now.add(const Duration(seconds: 30)),
    );
    expect(active.isExpired(now: now), isFalse);

    final expired = CallRecord(
      id: 'c2',
      callerId: 'u1',
      calleeId: 'u2',
      matchId: 'u1_u2',
      callType: CallType.audio,
      status: CallStatus.ringing,
      expiresAt: now.subtract(const Duration(seconds: 5)),
    );
    expect(expired.isExpired(now: now), isTrue);
  });

  test('CallService.canParticipateInCall enforces match and blocks', () {
    expect(
      CallService.canParticipateInCall(
        callerId: 'u1',
        calleeId: 'u2',
        matchUsers: const ['u1', 'u2'],
      ),
      isTrue,
    );
    expect(
      CallService.canParticipateInCall(
        callerId: 'u1',
        calleeId: 'u3',
        matchUsers: const ['u1', 'u2'],
      ),
      isFalse,
    );
    expect(
      CallService.canParticipateInCall(
        callerId: 'u1',
        calleeId: 'u2',
        matchUsers: const ['u1', 'u2'],
        isBlocked: true,
      ),
      isFalse,
    );
    expect(
      CallService.canParticipateInCall(
        callerId: 'u1',
        calleeId: 'u1',
        matchUsers: const ['u1', 'u2'],
      ),
      isFalse,
    );
  });

  test('Backend.friendlyError maps auth errors clearly', () {
    expect(
      Backend.friendlyError(FirebaseAuthException(code: 'wrong-password')),
      'Email or password is incorrect.',
    );
    expect(
      Backend.friendlyError(FirebaseAuthException(code: 'invalid-credential')),
      'Email or password is incorrect.',
    );
    expect(
      Backend.friendlyError(
          FirebaseAuthException(code: 'email-already-in-use')),
      'An account with this email already exists. Try signing in.',
    );
    expect(
      Backend.friendlyError(
          FirebaseAuthException(code: 'requires-recent-login')),
      'Please sign in again and retry.',
    );
    expect(
      Backend.friendlyError(
          FirebaseAuthException(code: 'credential-already-in-use')),
      'This Google account is already linked to another Hookin account.',
    );
  });

  test('Friendship mode separates openToFriends from romantic pool', () {
    const datingOnly = AppUser(
      uid: 'u1',
      name: 'Asha',
      age: 26,
      gender: 'woman',
      interestedIn: 'men',
      intent: LookingFor.dating,
      openToFriends: false,
      city: 'Noida',
      prompts: <Prompt>[],
      photos: <String>['https://example.com/1.jpg'],
      verified: false,
      verifyPending: false,
      paused: false,
      notify: true,
      onboarded: true,
      ageMin: 22,
      ageMax: 35,
      sameCity: false,
    );
    final friendUser = datingOnly.copyWith(openToFriends: true);

    expect(
        AppUser.matchesDiscoveryMode(datingOnly, DiscoveryMode.friendship), isFalse);
    expect(
        AppUser.matchesDiscoveryMode(friendUser, DiscoveryMode.friendship), isTrue);
    expect(AppUser.matchesDiscoveryMode(datingOnly, DiscoveryMode.love), isTrue);
    expect(AppUser.matchesDiscoveryMode(datingOnly, DiscoveryMode.casual), isFalse);
  });

  test('Relationship privacy hides undisclosed status and preserves Second Chances',
      () {
    const hiddenDivorced = AppUser(
      uid: 'u2',
      name: 'Rohan',
      age: 22,
      gender: 'man',
      interestedIn: 'women',
      intent: LookingFor.dating,
      relationshipStatus: RelationshipStatus.divorced,
      showRelationshipStatus: false,
      city: 'Delhi',
      prompts: <Prompt>[],
      photos: <String>['https://example.com/2.jpg'],
      verified: false,
      verifyPending: false,
      paused: false,
      notify: true,
      onboarded: true,
      ageMin: 18,
      ageMax: 55,
      sameCity: false,
    );
    final disclosedDivorced =
        hiddenDivorced.copyWith(showRelationshipStatus: true);
    final disclosedWidowed55 = disclosedDivorced.copyWith(
      age: 55,
      relationshipStatus: RelationshipStatus.widowed,
    );

    expect(AppUser.matchesSecondChancesFilter(hiddenDivorced), isFalse);
    expect(AppUser.matchesSecondChancesFilter(disclosedDivorced), isTrue);
    expect(AppUser.matchesSecondChancesFilter(disclosedWidowed55), isTrue);
  });

  test('Event filtering excludes cancelled, expired, and blocked-host events',
      () {
    final now = DateTime(2026, 12, 8, 12, 0);
    final events = [
      HookinEvent(
        id: 'ok',
        title: 'Coffee',
        category: 'Social',
        city: 'Noida',
        dateTime: now.add(const Duration(days: 1)),
        hostId: 'host_ok',
        hostName: 'Host',
        description: 'Meetup',
      ),
      HookinEvent(
        id: 'cancelled',
        title: 'Cancelled',
        category: 'Social',
        city: 'Noida',
        dateTime: now.add(const Duration(days: 1)),
        hostId: 'host_ok',
        hostName: 'Host',
        description: 'Meetup',
        cancelled: true,
      ),
      HookinEvent(
        id: 'blocked',
        title: 'Blocked',
        category: 'Social',
        city: 'Noida',
        dateTime: now.add(const Duration(days: 1)),
        hostId: 'host_bad',
        hostName: 'Blocked',
        description: 'Meetup',
      ),
      HookinEvent(
        id: 'expired',
        title: 'Expired',
        category: 'Social',
        city: 'Noida',
        dateTime: now.subtract(const Duration(hours: 3)),
        hostId: 'host_ok',
        hostName: 'Host',
        description: 'Meetup',
      ),
    ];

    final filtered = HookinEvent.filterPublicEvents(
      events,
      blockedUserIds: const {'host_bad'},
      now: now,
    );
    expect(filtered.map((e) => e.id).toList(), ['ok']);
  });

  group('Cloudinary image upload validation', () {
    Uint8List makeJpeg(int length) {
      final b = Uint8List(length);
      b[0] = 0xFF;
      b[1] = 0xD8;
      b[2] = 0xFF;
      return b;
    }

    Uint8List makePng(int length) {
      final b = Uint8List(length);
      b.setRange(0, 8, [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
      return b;
    }

    Uint8List makeWebp(int length) {
      final b = Uint8List(length);
      b.setRange(0, 4, [0x52, 0x49, 0x46, 0x46]); // RIFF
      b.setRange(8, 12, [0x57, 0x45, 0x42, 0x50]); // WEBP
      return b;
    }

    test('accepts exactly 6 MiB and rejects > 6 MiB', () {
      final exact = makeJpeg(CloudinaryConfig.maxImageBytes);
      final res = CloudinaryConfig.validateImageUpload(exact);
      expect(res.mimeType, 'image/jpeg');

      final tooBig = makeJpeg(CloudinaryConfig.maxImageBytes + 1);
      expect(
        () => CloudinaryConfig.validateImageUpload(tooBig),
        throwsA(predicate((e) =>
            e.toString().contains('Image must be 6 MB or smaller.'))),
      );
    });

    test('accepts JPG, PNG, and WebP content', () {
      expect(
        CloudinaryConfig.validateImageUpload(makeJpeg(16),
                mimeType: 'image/jpg')
            .mimeType,
        'image/jpeg',
      );
      expect(
        CloudinaryConfig.validateImageUpload(makePng(16),
                mimeType: 'image/png')
            .filename,
        'upload.png',
      );
      expect(
        CloudinaryConfig.validateImageUpload(makeWebp(16),
                mimeType: 'image/webp')
            .filename,
        'upload.webp',
      );
    });

    test('rejects unsupported formats and mismatched MIME types', () {
      final gif = Uint8List.fromList([0x47, 0x49, 0x46, 0x38, 0x39, 0x61]);
      expect(
        () => CloudinaryConfig.validateImageUpload(gif),
        throwsA(predicate((e) => e
            .toString()
            .contains('Only JPG, PNG and WebP images are supported.'))),
      );
      expect(
        () => CloudinaryConfig.validateImageUpload(Uint8List(0)),
        throwsA(predicate((e) => e
            .toString()
            .contains('Only JPG, PNG and WebP images are supported.'))),
      );
      expect(
        () => CloudinaryConfig.validateImageUpload(makeJpeg(16),
            mimeType: 'image/gif'),
        throwsA(predicate((e) => e
            .toString()
            .contains('Only JPG, PNG and WebP images are supported.'))),
      );
      expect(
        () => CloudinaryConfig.validateImageUpload(makeJpeg(16),
            mimeType: 'image/png'),
        throwsA(predicate((e) => e
            .toString()
            .contains('Only JPG, PNG and WebP images are supported.'))),
      );
    });
  });
}
