import 'package:cloud_firestore/cloud_firestore.dart';

import 'models.dart';

/// Free public Google STUN configuration adapted from HIDELY's CallConfig.
/// Note: STUN-only connectivity does not guarantee traversal on symmetric NATs
/// or strict carrier firewalls; a free self-hosted coturn TURN relay can be
/// appended here later without changing any call code.
class CallConfig {
  CallConfig._();

  static const int ringTimeoutSeconds = 35;
  static const int callTtlSeconds = 45;

  static const List<Map<String, dynamic>> defaultIceServers = [
    {'urls': 'stun:stun.l.google.com:19302'},
    {'urls': 'stun:stun1.l.google.com:19302'},
    {'urls': 'stun:stun2.l.google.com:19302'},
    {'urls': 'stun:stun3.l.google.com:19302'},
  ];

  static Map<String, dynamic> buildPeerConfig() => {
        'iceServers': List<Map<String, dynamic>>.from(defaultIceServers),
        'sdpSemantics': 'unified-plan',
        'bundlePolicy': 'max-bundle',
        'rtcpMuxPolicy': 'require',
      };
}

enum CallType { audio, video }

CallType callTypeFrom(String? s) =>
    s == 'video' ? CallType.video : CallType.audio;

enum CallStatus {
  ringing,
  accepted,
  rejected,
  busy,
  ended,
  missed,
  failed,
}

CallStatus callStatusFrom(String? s) {
  for (final v in CallStatus.values) {
    if (v.name == s) return v;
  }
  return CallStatus.ended;
}

bool isTerminalCallStatus(CallStatus s) =>
    s == CallStatus.rejected ||
    s == CallStatus.busy ||
    s == CallStatus.ended ||
    s == CallStatus.missed ||
    s == CallStatus.failed;

class CallRecord {
  final String id;
  final String callerId;
  final String calleeId;
  final String matchId;
  final CallType callType;
  final CallStatus status;
  final String callerName;
  final String? callerPhoto;
  final Map<String, dynamic>? offer;
  final Map<String, dynamic>? answer;
  final DateTime? createdAt;
  final DateTime? answeredAt;
  final DateTime? endedAt;
  final DateTime? expiresAt;

  const CallRecord({
    required this.id,
    required this.callerId,
    required this.calleeId,
    required this.matchId,
    required this.callType,
    required this.status,
    this.callerName = '',
    this.callerPhoto,
    this.offer,
    this.answer,
    this.createdAt,
    this.answeredAt,
    this.endedAt,
    this.expiresAt,
  });

  bool isExpired({DateTime? now}) {
    final exp = expiresAt;
    if (exp == null) return false;
    return (now ?? DateTime.now()).isAfter(exp);
  }

  factory CallRecord.fromDoc(DocumentSnapshot<Json> d) {
    final m = d.data() ?? <String, dynamic>{};
    return CallRecord(
      id: d.id,
      callerId: (m['callerId'] ?? '') as String,
      calleeId: (m['calleeId'] ?? '') as String,
      matchId: (m['matchId'] ?? '') as String,
      callType: callTypeFrom(m['callType'] as String?),
      status: callStatusFrom(m['status'] as String?),
      callerName: (m['callerName'] ?? '') as String,
      callerPhoto: m['callerPhoto'] as String?,
      offer: m['offer'] is Map
          ? Map<String, dynamic>.from(m['offer'] as Map)
          : null,
      answer: m['answer'] is Map
          ? Map<String, dynamic>.from(m['answer'] as Map)
          : null,
      createdAt: (m['createdAt'] as Timestamp?)?.toDate(),
      answeredAt: (m['answeredAt'] as Timestamp?)?.toDate(),
      endedAt: (m['endedAt'] as Timestamp?)?.toDate(),
      expiresAt: (m['expiresAt'] as Timestamp?)?.toDate(),
    );
  }
}
