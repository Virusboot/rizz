import 'dart:async';

import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import 'call_config.dart';
import 'call_service.dart';
import 'theme.dart';
import 'webrtc_call_screen.dart';
import 'widgets.dart';

/// Incoming 1-to-1 call screen adapted from HIDELY for HOOKIN.
class IncomingCallScreen extends StatefulWidget {
  final CallRecord call;
  final VoidCallback onClosed;

  const IncomingCallScreen({
    super.key,
    required this.call,
    required this.onClosed,
  });

  @override
  State<IncomingCallScreen> createState() => _IncomingCallScreenState();
}

class _IncomingCallScreenState extends State<IncomingCallScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseCtrl;
  StreamSubscription<CallRecord?>? _callSub;
  Timer? _timeoutTimer;
  bool _handled = false;

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    )..repeat(reverse: true);

    _timeoutTimer = Timer(
      const Duration(seconds: CallConfig.callTtlSeconds),
      () {
        if (mounted && !_handled) _decline(missed: true);
      },
    );

    _callSub = CallService.watchCall(widget.call.id).listen((rec) {
      if (!mounted || _handled) return;
      if (rec == null || isTerminalCallStatus(rec.status)) {
        _handled = true;
        Navigator.of(context).pop();
      }
    });
  }

  @override
  void dispose() {
    _timeoutTimer?.cancel();
    _callSub?.cancel();
    _pulseCtrl.dispose();
    widget.onClosed();
    super.dispose();
  }

  Future<void> _accept() async {
    if (_handled) return;
    final perm = await CallService.ensurePermissions(widget.call.callType);
    if (!mounted) return;
    if (!perm.granted) {
      toast(context, perm.message ?? 'Permission denied');
      if (perm.permanentlyDenied) openAppSettings();
      return;
    }

    _handled = true;
    _timeoutTimer?.cancel();
    final ok = await CallService.acceptCall(widget.call.id);
    if (!mounted) return;
    if (!ok) {
      toast(context, 'Call is no longer available.');
      Navigator.of(context).pop();
      return;
    }

    CallService.activeCallId.value = widget.call.id;
    await Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => WebRtcCallScreen(
          callId: widget.call.id,
          callType: widget.call.callType,
          peerId: widget.call.callerId,
          peerName: widget.call.callerName.isNotEmpty
              ? widget.call.callerName
              : 'Hookin Match',
          peerPhoto: widget.call.callerPhoto,
          isOutgoing: false,
        ),
      ),
    );
  }

  Future<void> _decline({bool missed = false}) async {
    if (_handled) return;
    _handled = true;
    _timeoutTimer?.cancel();
    if (missed) {
      await CallService.endCall(widget.call.id, status: CallStatus.missed);
    } else {
      await CallService.rejectCall(widget.call.id);
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final isVideo = widget.call.callType == CallType.video;
    final name = widget.call.callerName.isNotEmpty
        ? widget.call.callerName
        : 'Hookin Match';

    return Scaffold(
      backgroundColor: kInk,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 32),
          child: Column(
            children: [
              Text(
                isVideo ? 'Incoming video call' : 'Incoming audio call',
                style: const TextStyle(
                  color: Color(0xFFBDBDBD),
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              ScaleTransition(
                scale: Tween<double>(begin: 0.96, end: 1.04)
                    .animate(_pulseCtrl),
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white24, width: 2),
                  ),
                  child: Avatar(url: widget.call.callerPhoto, radius: 60),
                ),
              ),
              const SizedBox(height: 24),
              Text(
                name,
                textAlign: TextAlign.center,
                style: displayStyle(size: 32, color: Colors.white),
              ),
              const SizedBox(height: 8),
              const Text(
                'Hookin encrypted 1-to-1 call',
                style: TextStyle(color: Color(0xFFBDBDBD), fontSize: 13.5),
              ),
              const Spacer(),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _actionCircle(
                    icon: Icons.call_end_rounded,
                    color: const Color(0xFFD9383A),
                    label: 'Decline',
                    onTap: () => _decline(),
                  ),
                  _actionCircle(
                    icon: isVideo
                        ? Icons.videocam_rounded
                        : Icons.call_rounded,
                    color: const Color(0xFF2E7D32),
                    label: 'Accept',
                    onTap: _accept,
                  ),
                ],
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }

  Widget _actionCircle({
    required IconData icon,
    required Color color,
    required String label,
    required VoidCallback onTap,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          onTap: onTap,
          child: Container(
            width: 68,
            height: 68,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            child: Icon(icon, color: Colors.white, size: 30),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          label,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}
