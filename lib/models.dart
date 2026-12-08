import 'package:cloud_firestore/cloud_firestore.dart';

typedef Json = Map<String, dynamic>;

enum DiscoveryMode { love, casual, friendship, social }

String modeLabel(DiscoveryMode m) {
  switch (m) {
    case DiscoveryMode.love:
      return 'Love';
    case DiscoveryMode.casual:
      return 'Casual';
    case DiscoveryMode.friendship:
      return 'Friendship';
    case DiscoveryMode.social:
      return 'Social';
  }
}

enum RelationshipStatus {
  single,
  divorced,
  separated,
  widowed,
  married,
  partnered,
  privateStatus,
}

RelationshipStatus statusFrom(String? s) {
  for (final r in RelationshipStatus.values) {
    if (r.name == s) return r;
  }
  return RelationshipStatus.single;
}

String statusLabel(RelationshipStatus r) {
  switch (r) {
    case RelationshipStatus.single:
      return 'Single';
    case RelationshipStatus.divorced:
      return 'Divorced';
    case RelationshipStatus.separated:
      return 'Separated';
    case RelationshipStatus.widowed:
      return 'Widowed';
    case RelationshipStatus.married:
      return 'Married';
    case RelationshipStatus.partnered:
      return 'In a relationship';
    case RelationshipStatus.privateStatus:
      return 'Prefer not to say';
  }
}

bool isSecondChancesStatus(RelationshipStatus r) =>
    r == RelationshipStatus.divorced ||
    r == RelationshipStatus.separated ||
    r == RelationshipStatus.widowed;

bool requiresRomanticDisclosure(RelationshipStatus r) =>
    r == RelationshipStatus.married || r == RelationshipStatus.partnered;

enum LookingFor { dating, casual, both }

LookingFor intentFrom(String? s) {
  for (final i in LookingFor.values) {
    if (i.name == s) return i;
  }
  return LookingFor.both;
}

String intentLabel(LookingFor i) {
  switch (i) {
    case LookingFor.dating:
      return 'Dating';
    case LookingFor.casual:
      return 'Casual';
    case LookingFor.both:
      return 'Open to both';
  }
}

/// People only see each other when their intents are compatible.
bool intentCompatible(LookingFor a, LookingFor b) =>
    a == LookingFor.both || b == LookingFor.both || a == b;

const genders = ['man', 'woman', 'nonbinary'];
const interestedOptions = ['men', 'women', 'everyone'];

String genderLabel(String g) {
  switch (g) {
    case 'man':
      return 'Man';
    case 'woman':
      return 'Woman';
    case 'nonbinary':
      return 'Non-binary';
  }
  return g;
}

String interestedLabel(String g) {
  switch (g) {
    case 'men':
      return 'Men';
    case 'women':
      return 'Women';
    case 'everyone':
      return 'Everyone';
  }
  return g;
}

/// Does someone interested in [interestedIn] want a person of [gender]?
bool wants(String interestedIn, String gender) {
  if (interestedIn == 'everyone') return true;
  if (interestedIn == 'men') return gender == 'man';
  if (interestedIn == 'women') return gender == 'woman';
  return false;
}

const kMinAge = 18;
const kMaxAge = 55;

bool isEligibleAge(int age) => age >= kMinAge && age <= kMaxAge;

int ageFrom(DateTime dob) {
  final n = DateTime.now();
  var a = n.year - dob.year;
  if (n.month < dob.month || (n.month == dob.month && n.day < dob.day)) a--;
  return a;
}

const kInterests = <String>[
  'Travel',
  'Music',
  'Movies',
  'Food',
  'Fitness',
  'Sports',
  'Reading',
  'Gaming',
  'Adventure',
  'Art',
  'Photography',
  'Technology',
];

const promptQuestions = <String>[
  'A perfect night looks like',
  'I am weirdly good at',
  'We will get along if',
  'Typical Sunday',
  'Green flag I look for',
  'Unpopular opinion',
  'The way to win me over is',
  'I am looking for',
  'My simple pleasure',
  'Dating me is like',
  'I get way too excited about',
  'Two truths and a lie',
];

class Prompt {
  final String q;
  final String a;
  const Prompt(this.q, this.a);

  Json toMap() => {'q': q, 'a': a};

  factory Prompt.fromMap(Json m) =>
      Prompt((m['q'] ?? '') as String, (m['a'] ?? '') as String);
}

class AppUser {
  final String uid;
  final String name;
  final int age;
  final String gender;
  final String interestedIn;
  final LookingFor intent;
  final bool openToFriends;
  final RelationshipStatus relationshipStatus;
  final bool showRelationshipStatus;
  final String city;
  final List<Prompt> prompts;
  final List<String> photos;
  final String occupation;
  final String education;
  final String height;
  final List<String> interests;
  final bool isPremium;
  final DateTime? premiumUntil;
  final bool verified;
  final bool verifyPending;
  final bool emailVerified;
  final bool paused;
  final bool suspended;
  final String? suspendReason;
  final bool notify;
  final bool onboarded;
  final int ageMin;
  final int ageMax;
  final bool sameCity;
  final DateTime? createdAt;
  final DateTime? lastActive;
  final DateTime? lastSparkAt;
  final DateTime? boostUntil;
  final DateTime? lastBoostAt;

  const AppUser({
    required this.uid,
    required this.name,
    required this.age,
    required this.gender,
    required this.interestedIn,
    required this.intent,
    this.openToFriends = false,
    this.relationshipStatus = RelationshipStatus.single,
    this.showRelationshipStatus = true,
    required this.city,
    required this.prompts,
    required this.photos,
    this.occupation = '',
    this.education = '',
    this.height = '',
    this.interests = const <String>[],
    this.isPremium = false,
    this.premiumUntil,
    required this.verified,
    required this.verifyPending,
    this.emailVerified = false,
    required this.paused,
    this.suspended = false,
    this.suspendReason,
    required this.notify,
    required this.onboarded,
    required this.ageMin,
    required this.ageMax,
    required this.sameCity,
    this.createdAt,
    this.lastActive,
    this.lastSparkAt,
    this.boostUntil,
    this.lastBoostAt,
  });

  factory AppUser.fromDoc(DocumentSnapshot<Json> d) {
    final m = d.data() ?? <String, dynamic>{};
    final rawPrompts = (m['prompts'] ?? <dynamic>[]) as List;
    return AppUser(
      uid: d.id,
      name: (m['name'] ?? '') as String,
      age: (m['age'] ?? 18) as int,
      gender: (m['gender'] ?? 'man') as String,
      interestedIn: (m['interestedIn'] ?? 'everyone') as String,
      intent: intentFrom(m['intent'] as String?),
      openToFriends: (m['openToFriends'] ?? false) as bool,
      relationshipStatus: statusFrom(m['relationshipStatus'] as String?),
      showRelationshipStatus: (m['showRelationshipStatus'] ?? true) as bool,
      city: (m['city'] ?? '') as String,
      prompts: rawPrompts
          .map((e) => Prompt.fromMap(Map<String, dynamic>.from(e as Map)))
          .toList(),
      photos: List<String>.from((m['photos'] ?? <dynamic>[]) as List),
      occupation: (m['occupation'] ?? '') as String,
      education: (m['education'] ?? '') as String,
      height: (m['height'] ?? '') as String,
      interests: List<String>.from((m['interests'] ?? <dynamic>[]) as List),
      isPremium: (m['isPremium'] ?? false) as bool,
      premiumUntil: (m['premiumUntil'] as Timestamp?)?.toDate(),
      verified: (m['verified'] ?? false) as bool,
      verifyPending: (m['verifyPending'] ?? false) as bool,
      emailVerified: (m['emailVerified'] ?? false) as bool,
      paused: (m['paused'] ?? false) as bool,
      suspended: (m['suspended'] ?? false) as bool,
      suspendReason: m['suspendReason'] as String?,
      notify: (m['notify'] ?? true) as bool,
      onboarded: (m['onboarded'] ?? false) as bool,
      ageMin: (m['ageMin'] ?? 18) as int,
      ageMax: (m['ageMax'] ?? 45) as int,
      sameCity: (m['sameCity'] ?? false) as bool,
      createdAt: (m['createdAt'] as Timestamp?)?.toDate(),
      lastActive: (m['lastActive'] as Timestamp?)?.toDate(),
      lastSparkAt: (m['lastSparkAt'] as Timestamp?)?.toDate(),
      boostUntil: (m['boostUntil'] as Timestamp?)?.toDate(),
      lastBoostAt: (m['lastBoostAt'] as Timestamp?)?.toDate(),
    );
  }

  String? get mainPhoto => photos.isEmpty ? null : photos.first;

  /// One free Spark every 7 days.
  bool get canSpark {
    final t = lastSparkAt;
    return t == null || DateTime.now().difference(t).inDays >= 7;
  }

  int get sparkDaysLeft {
    final t = lastSparkAt;
    if (t == null) return 0;
    final left = 7 - DateTime.now().difference(t).inDays;
    return left < 0 ? 0 : left;
  }

  bool get boosted {
    final t = boostUntil;
    return t != null && t.isAfter(DateTime.now());
  }

  /// One free Boost every 24 hours.
  bool get canBoost {
    final t = lastBoostAt;
    return t == null || DateTime.now().difference(t).inHours >= 24;
  }

  int get boostHoursLeft {
    final t = lastBoostAt;
    if (t == null) return 0;
    final left = 24 - DateTime.now().difference(t).inHours;
    return left < 0 ? 0 : left;
  }

  bool get premiumActive =>
      isPremium &&
      (premiumUntil == null || premiumUntil!.isAfter(DateTime.now()));

  static bool matchesDiscoveryMode(AppUser u, DiscoveryMode mode) {
    switch (mode) {
      case DiscoveryMode.love:
        return u.intent == LookingFor.dating || u.intent == LookingFor.both;
      case DiscoveryMode.casual:
        return u.intent == LookingFor.casual || u.intent == LookingFor.both;
      case DiscoveryMode.friendship:
        return u.openToFriends;
      case DiscoveryMode.social:
        return true;
    }
  }

  static bool matchesSecondChancesFilter(AppUser u) {
    final visible =
        u.showRelationshipStatus || requiresRomanticDisclosure(u.relationshipStatus);
    return visible && isSecondChancesStatus(u.relationshipStatus);
  }

  AppUser copyWith({
    String? name,
    int? age,
    String? gender,
    String? interestedIn,
    LookingFor? intent,
    bool? openToFriends,
    RelationshipStatus? relationshipStatus,
    bool? showRelationshipStatus,
    String? city,
    List<Prompt>? prompts,
    List<String>? photos,
    String? occupation,
    String? education,
    String? height,
    List<String>? interests,
    bool? isPremium,
    DateTime? premiumUntil,
    bool? verified,
    bool? verifyPending,
    bool? emailVerified,
    bool? paused,
    bool? notify,
    bool? onboarded,
    int? ageMin,
    int? ageMax,
    bool? sameCity,
    DateTime? createdAt,
    DateTime? lastActive,
    DateTime? lastSparkAt,
    DateTime? boostUntil,
    DateTime? lastBoostAt,
  }) {
    return AppUser(
      uid: uid,
      name: name ?? this.name,
      age: age ?? this.age,
      gender: gender ?? this.gender,
      interestedIn: interestedIn ?? this.interestedIn,
      intent: intent ?? this.intent,
      openToFriends: openToFriends ?? this.openToFriends,
      relationshipStatus: relationshipStatus ?? this.relationshipStatus,
      showRelationshipStatus:
          showRelationshipStatus ?? this.showRelationshipStatus,
      city: city ?? this.city,
      prompts: prompts ?? this.prompts,
      photos: photos ?? this.photos,
      occupation: occupation ?? this.occupation,
      education: education ?? this.education,
      height: height ?? this.height,
      interests: interests ?? this.interests,
      isPremium: isPremium ?? this.isPremium,
      premiumUntil: premiumUntil ?? this.premiumUntil,
      verified: verified ?? this.verified,
      verifyPending: verifyPending ?? this.verifyPending,
      emailVerified: emailVerified ?? this.emailVerified,
      paused: paused ?? this.paused,
      suspended: suspended,
      suspendReason: suspendReason,
      notify: notify ?? this.notify,
      onboarded: onboarded ?? this.onboarded,
      ageMin: ageMin ?? this.ageMin,
      ageMax: ageMax ?? this.ageMax,
      sameCity: sameCity ?? this.sameCity,
      createdAt: createdAt ?? this.createdAt,
      lastActive: lastActive ?? this.lastActive,
      lastSparkAt: lastSparkAt ?? this.lastSparkAt,
      boostUntil: boostUntil ?? this.boostUntil,
      lastBoostAt: lastBoostAt ?? this.lastBoostAt,
    );
  }
}

enum ModerationStatus {
  open,
  underReview,
  actionTaken,
  dismissed,
  appealed,
}

String moderationStatusCode(ModerationStatus s) {
  switch (s) {
    case ModerationStatus.open:
      return 'OPEN';
    case ModerationStatus.underReview:
      return 'UNDER_REVIEW';
    case ModerationStatus.actionTaken:
      return 'ACTION_TAKEN';
    case ModerationStatus.dismissed:
      return 'DISMISSED';
    case ModerationStatus.appealed:
      return 'APPEALED';
  }
}

/// Normalizes a phone number, applying [defaultCountryCode] (+91) when no '+' prefix is given.
String normalizePhone(String raw, {String defaultCountryCode = '+91'}) {
  final cleaned = raw.replaceAll(RegExp(r'[\s\-\(\)]'), '');
  if (cleaned.isEmpty) return '';
  if (cleaned.startsWith('+')) return cleaned;
  if (cleaned.startsWith('0') && cleaned.length == 11) {
    return '$defaultCountryCode${cleaned.substring(1)}';
  }
  return '$defaultCountryCode$cleaned';
}

bool isValidE164Phone(String phone) =>
    RegExp(r'^\+[1-9]\d{9,14}$').hasMatch(phone);

class ChatMsg {
  final String id;
  final String sender;
  final String text;
  final String? imageUrl;
  final DateTime? at;
  const ChatMsg(this.id, this.sender, this.text, this.at, {this.imageUrl});

  factory ChatMsg.fromDoc(DocumentSnapshot<Json> d) {
    final m = d.data() ?? <String, dynamic>{};
    return ChatMsg(
      d.id,
      (m['sender'] ?? '') as String,
      (m['text'] ?? '') as String,
      (m['createdAt'] as Timestamp?)?.toDate(),
      imageUrl: m['imageUrl'] as String?,
    );
  }
}

class MatchItem {
  final String id;
  final List<String> users;
  final Json info;
  final String lastMessage;
  final String lastSender;
  final DateTime? lastAt;
  final Map<String, DateTime> readAt;
  final Map<String, DateTime> typing;

  const MatchItem({
    required this.id,
    required this.users,
    required this.info,
    required this.lastMessage,
    required this.lastSender,
    this.lastAt,
    this.readAt = const <String, DateTime>{},
    this.typing = const <String, DateTime>{},
  });

  factory MatchItem.fromDoc(DocumentSnapshot<Json> d) {
    final m = d.data() ?? <String, dynamic>{};
    Map<String, DateTime> parseTimes(dynamic raw) {
      final out = <String, DateTime>{};
      if (raw is Map) {
        raw.forEach((k, v) {
          if (k is String && v is Timestamp) out[k] = v.toDate();
        });
      }
      return out;
    }

    return MatchItem(
      id: d.id,
      users: List<String>.from((m['users'] ?? <dynamic>[]) as List),
      info: Map<String, dynamic>.from((m['info'] ?? <String, dynamic>{}) as Map),
      lastMessage: (m['lastMessage'] ?? '') as String,
      lastSender: (m['lastSender'] ?? '') as String,
      lastAt: (m['lastMessageAt'] as Timestamp?)?.toDate(),
      readAt: parseTimes(m['readAt']),
      typing: parseTimes(m['typing']),
    );
  }

  bool isOtherTyping(String me, {DateTime? now}) {
    final t = typing[otherId(me)];
    if (t == null) return false;
    final ref = now ?? DateTime.now();
    return ref.difference(t).inSeconds < 5;
  }

  bool isLastMessageReadByOther(String me) {
    if (lastSender != me || lastAt == null) return false;
    final otherRead = readAt[otherId(me)];
    if (otherRead == null) return false;
    return !otherRead.isBefore(lastAt!);
  }

  String otherId(String me) =>
      users.firstWhere((u) => u != me, orElse: () => me);

  Json _infoFor(String me) {
    final o = info[otherId(me)];
    return o is Map ? Map<String, dynamic>.from(o) : <String, dynamic>{};
  }

  String otherName(String me) => (_infoFor(me)['name'] ?? 'Match') as String;

  String? otherPhoto(String me) {
    final p = _infoFor(me)['photo'];
    return (p is String && p.isNotEmpty) ? p : null;
  }
}

class BlockedUser {
  final String id;
  final String name;
  const BlockedUser(this.id, this.name);
}

class LikeItem {
  final AppUser user;
  final bool spark;
  final DateTime? at;
  final String? comment;
  const LikeItem(this.user, this.spark, this.at, {this.comment});
}

class HookinEvent {
  final String id;
  final String title;
  final String category;
  final String city;
  final DateTime dateTime;
  final String hostId;
  final String hostName;
  final String description;
  final List<String> attendees;
  final int maxAttendees;
  final bool cancelled;
  final String? imageUrl;

  const HookinEvent({
    required this.id,
    required this.title,
    required this.category,
    required this.city,
    required this.dateTime,
    required this.hostId,
    required this.hostName,
    required this.description,
    this.attendees = const <String>[],
    this.maxAttendees = 24,
    this.cancelled = false,
    this.imageUrl,
  });

  factory HookinEvent.fromDoc(DocumentSnapshot<Json> d) {
    final m = d.data() ?? <String, dynamic>{};
    return HookinEvent(
      id: d.id,
      title: (m['title'] ?? '') as String,
      category: (m['category'] ?? 'Social') as String,
      city: (m['city'] ?? '') as String,
      dateTime: (m['dateTime'] as Timestamp?)?.toDate() ?? DateTime.now(),
      hostId: (m['hostId'] ?? '') as String,
      hostName: (m['hostName'] ?? 'Hookin Host') as String,
      description: (m['description'] ?? '') as String,
      attendees: List<String>.from((m['attendees'] ?? <dynamic>[]) as List),
      maxAttendees: (m['maxAttendees'] ?? 24) as int,
      cancelled: (m['cancelled'] ?? false) as bool,
      imageUrl: m['imageUrl'] as String?,
    );
  }

  HookinEvent copyWith({List<String>? attendees, bool? cancelled}) =>
      HookinEvent(
        id: id,
        title: title,
        category: category,
        city: city,
        dateTime: dateTime,
        hostId: hostId,
        hostName: hostName,
        description: description,
        attendees: attendees ?? this.attendees,
        maxAttendees: maxAttendees,
        cancelled: cancelled ?? this.cancelled,
        imageUrl: imageUrl,
      );

  static List<HookinEvent> filterPublicEvents(
    Iterable<HookinEvent> events, {
    Set<String> blockedUserIds = const <String>{},
    DateTime? now,
  }) {
    final cutoff = (now ?? DateTime.now()).subtract(const Duration(hours: 2));
    return events
        .where((e) =>
            !e.cancelled &&
            !blockedUserIds.contains(e.hostId) &&
            !e.dateTime.isBefore(cutoff))
        .toList();
  }
}

/// Computes a deterministic compatibility percentage (65–98%) based on
/// shared interests, relationship intent, location, and profile completeness.
int compatibilityScore(AppUser me, AppUser other) {
  var score = 68;
  if (intentCompatible(me.intent, other.intent)) score += 8;
  if (me.city.trim().isNotEmpty &&
      me.city.trim().toLowerCase() == other.city.trim().toLowerCase()) {
    score += 7;
  }
  if (other.verified) score += 4;
  final shared = me.interests
      .where((i) => other.interests.contains(i))
      .length;
  score += (shared * 4).clamp(0, 12);
  if (score > 98) score = 98;
  return score;
}
