import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show ValueNotifier, kIsWeb;
import 'package:permission_handler/permission_handler.dart';

import 'backend.dart';
import 'call_config.dart';
import 'models.dart';

class CallPermissionResult {
  final bool granted;
  final bool permanentlyDenied;
  final String? message;
  const CallPermissionResult({
    required this.granted,
    this.permanentlyDenied = false,
    this.message,
  });
}

/// Firestore signaling service for 1-to-1 WebRTC calls in HOOKIN.
class CallService {
  CallService._();

  static CollectionReference<Json> get calls => Backend.db.collection('calls');

  /// Tracks the currently active call ID across the app so incoming calls
  /// arriving mid-call are automatically marked busy.
  static final ValueNotifier<String?> activeCallId = ValueNotifier<String?>(null);

  static bool canParticipateInCall({
    required String callerId,
    required String calleeId,
    required List<String> matchUsers,
    bool isBlocked = false,
    bool isSuspended = false,
  }) {
    if (callerId.isEmpty || calleeId.isEmpty || callerId == calleeId) {
      return false;
    }
    if (isBlocked || isSuspended) return false;
    return matchUsers.contains(callerId) && matchUsers.contains(calleeId);
  }

  /// Requests microphone permission always, and camera ONLY for video calls.
  static Future<CallPermissionResult> ensurePermissions(
      CallType callType) async {
    if (kIsWeb) return const CallPermissionResult(granted: true);

    final mic = await Permission.microphone.request();
    if (!mic.isGranted) {
      return CallPermissionResult(
        granted: false,
        permanentlyDenied: mic.isPermanentlyDenied,
        message: mic.isPermanentlyDenied
            ? 'Microphone permission permanently denied. Enable it in Settings.'
            : 'Microphone permission is required for calls.',
      );
    }

    if (callType == CallType.video) {
      final cam = await Permission.camera.request();
      if (!cam.isGranted) {
        return CallPermissionResult(
          granted: false,
          permanentlyDenied: cam.isPermanentlyDenied,
          message: cam.isPermanentlyDenied
              ? 'Camera permission permanently denied. Enable it in Settings.'
              : 'Camera permission is required for video calls.',
        );
      }
    }

    return const CallPermissionResult(granted: true);
  }

  /// Creates a new call document after verifying match & preventing duplicates.
  static Future<CallRecord> createCall({
    required String matchId,
    required String calleeId,
    required CallType callType,
    required String callerName,
    String? callerPhoto,
  }) async {
    final callerId = Backend.uid;
    if (calleeId.startsWith('demo_')) {
      throw Exception('Calling is available with real matched members.');
    }

    final matchDoc = await Backend.matches.doc(matchId).get();
    if (!matchDoc.exists) {
      throw Exception('Match no longer exists.');
    }
    final users =
        List<String>.from((matchDoc.data()?['users'] ?? <dynamic>[]) as List);
    if (!canParticipateInCall(
        callerId: callerId, calleeId: calleeId, matchUsers: users)) {
      throw Exception('You can only call matched members.');
    }

    // Prevent duplicate active ringing/accepted calls across any match for this user.
    final activeSnapshots = await Future.wait([
      calls
          .where('matchId', isEqualTo: matchId)
          .where('status', whereIn: ['ringing', 'accepted'])
          .limit(3)
          .get(),
      calls
          .where('callerId', isEqualTo: callerId)
          .where('status', whereIn: ['ringing', 'accepted'])
          .limit(3)
          .get(),
      calls
          .where('calleeId', isEqualTo: callerId)
          .where('status', whereIn: ['ringing', 'accepted'])
          .limit(3)
          .get(),
    ]);
    final seenIds = <String>{};
    for (final snap in activeSnapshots) {
      for (final d in snap.docs) {
        if (!seenIds.add(d.id)) continue;
        final rec = CallRecord.fromDoc(d);
        if (!rec.isExpired()) {
          throw Exception('A call is already in progress.');
        }
        await endCall(rec.id, status: CallStatus.missed);
      }
    }

    final ref = calls.doc();
    final expiresAt =
        DateTime.now().add(const Duration(seconds: CallConfig.callTtlSeconds));
    await ref.set({
      'callerId': callerId,
      'calleeId': calleeId,
      'matchId': matchId,
      'callType': callType.name,
      'status': CallStatus.ringing.name,
      'callerName': callerName,
      'callerPhoto': callerPhoto ?? '',
      'createdAt': FieldValue.serverTimestamp(),
      'expiresAt': Timestamp.fromDate(expiresAt),
    });
    final created = await ref.get();
    return CallRecord.fromDoc(created);
  }

  static Stream<List<CallRecord>> watchIncomingCalls(String myUid) {
    return calls
        .where('calleeId', isEqualTo: myUid)
        .where('status', isEqualTo: CallStatus.ringing.name)
        .snapshots()
        .map((s) {
      // Allow a 15s skew buffer for minor device clock differences.
      final bufferedNow = DateTime.now().subtract(const Duration(seconds: 15));
      return s.docs
          .map(CallRecord.fromDoc)
          .where((c) => !c.isExpired(now: bufferedNow))
          .toList();
    });
  }

  static Future<List<CallRecord>> fetchRecentMissedCalls(
    String myUid, {
    required DateTime since,
  }) async {
    try {
      final snap = await calls
          .where('calleeId', isEqualTo: myUid)
          .where('status', isEqualTo: CallStatus.missed.name)
          .limit(10)
          .get();
      return snap.docs
          .map(CallRecord.fromDoc)
          .where((c) => c.createdAt != null && c.createdAt!.isAfter(since))
          .toList();
    } catch (_) {
      return const <CallRecord>[];
    }
  }

  static Stream<CallRecord?> watchCall(String callId) {
    return calls.doc(callId).snapshots().map((d) {
      if (!d.exists) return null;
      return CallRecord.fromDoc(d);
    });
  }

  static Future<bool> acceptCall(String callId) {
    return Backend.db.runTransaction<bool>((tx) async {
      final ref = calls.doc(callId);
      final snap = await tx.get(ref);
      if (!snap.exists) return false;
      final rec = CallRecord.fromDoc(snap);
      if (rec.status != CallStatus.ringing || rec.isExpired()) return false;
      tx.update(ref, {
        'status': CallStatus.accepted.name,
        'answeredAt': FieldValue.serverTimestamp(),
      });
      return true;
    });
  }

  static Future<void> rejectCall(String callId) async {
    try {
      await calls.doc(callId).update({
        'status': CallStatus.rejected.name,
        'endedAt': FieldValue.serverTimestamp(),
      });
    } catch (_) {}
    await cleanupCandidates(callId);
  }

  static Future<void> markBusy(String callId) async {
    try {
      await calls.doc(callId).update({
        'status': CallStatus.busy.name,
        'endedAt': FieldValue.serverTimestamp(),
      });
    } catch (_) {}
    await cleanupCandidates(callId);
  }

  static Future<void> endCall(
    String callId, {
    CallStatus status = CallStatus.ended,
  }) async {
    try {
      await calls.doc(callId).update({
        'status': status.name,
        'endedAt': FieldValue.serverTimestamp(),
      });
    } catch (_) {}
    await cleanupCandidates(callId);
  }

  static Future<void> setOffer(String callId, Map<String, dynamic> sdp) =>
      calls.doc(callId).update({'offer': sdp});

  static Future<void> setAnswer(String callId, Map<String, dynamic> sdp) =>
      calls.doc(callId).update({'answer': sdp});

  static Future<void> addCandidate(
    String callId, {
    required bool isCaller,
    required Map<String, dynamic> candidate,
  }) async {
    final col = isCaller ? 'callerCandidates' : 'calleeCandidates';
    try {
      await calls.doc(callId).collection(col).add(candidate);
    } catch (_) {
      // Ignore late ICE candidates after call enters a terminal state.
    }
  }

  static Stream<QuerySnapshot<Json>> watchRemoteCandidates(
    String callId, {
    required bool isCaller,
  }) {
    final col = isCaller ? 'calleeCandidates' : 'callerCandidates';
    return calls.doc(callId).collection(col).snapshots();
  }

  static Future<void> cleanupCandidates(String callId) async {
    for (final col in const ['callerCandidates', 'calleeCandidates']) {
      try {
        while (true) {
          final snap = await calls.doc(callId).collection(col).limit(100).get();
          if (snap.docs.isEmpty) break;
          final batch = Backend.db.batch();
          for (final d in snap.docs) {
            batch.delete(d.reference);
          }
          await batch.commit();
        }
      } catch (_) {}
    }
  }
}
