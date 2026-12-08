import 'package:flutter_test/flutter_test.dart';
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
}
