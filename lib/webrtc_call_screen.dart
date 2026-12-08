import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import 'call_config.dart';
import 'call_service.dart';
import 'models.dart';
import 'theme.dart';
import 'widgets.dart';

/// One-to-one WebRTC Audio & Video Call screen adapted from HIDELY for HOOKIN.
class WebRtcCallScreen extends StatefulWidget {
  final String callId;
  final CallType callType;
  final String peerId;
  final String peerName;
  final String? peerPhoto;
  final bool isOutgoing;

  const WebRtcCallScreen({
    super.key,
    required this.callId,
    required this.callType,
    required this.peerId,
    required this.peerName,
    this.peerPhoto,
    required this.isOutgoing,
  });

  @override
  State<WebRtcCallScreen> createState() => _WebRtcCallScreenState();
}

class _WebRtcCallScreenState extends State<WebRtcCallScreen> {
  bool _micEnabled = true;
  late bool _camEnabled;
  late bool _speakerEnabled;
  bool _isConnected = false;
  bool _hasEnded = false;
  String _statusLabel = '';

  int _secondsElapsed = 0;
  Timer? _timer;
  Timer? _ringTimeoutTimer;
  Timer? _disconnectGraceTimer;

  final RTCVideoRenderer _localRenderer = RTCVideoRenderer();
  final RTCVideoRenderer _remoteRenderer = RTCVideoRenderer();
  MediaStream? _localStream;
  MediaStream? _remoteStream;
  RTCPeerConnection? _peerConnection;

  StreamSubscription<CallRecord?>? _callSub;
  StreamSubscription<QuerySnapshot<Json>>? _candSub;

  bool _hasRemoteDescription = false;
  bool _offerSent = false;
  bool _answerSent = false;
  final List<RTCIceCandidate> _queuedRemoteCandidates = [];
  final Set<String> _processedCandidateIds = {};

  @override
  void initState() {
    super.initState();
    CallService.activeCallId.value = widget.callId;
    _camEnabled = widget.callType == CallType.video;
    _speakerEnabled = widget.callType == CallType.video;
    _statusLabel = widget.isOutgoing ? 'Ringing...' : 'Connecting...';

    _startTimer();
    _startRingTimeout();
    _initCall();
  }

  void _startTimer() {
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _isConnected) {
        setState(() => _secondsElapsed++);
      }
    });
  }

  void _startRingTimeout() {
    if (!widget.isOutgoing) return;
    _ringTimeoutTimer = Timer(
      const Duration(seconds: CallConfig.ringTimeoutSeconds),
      () {
        if (mounted && !_isConnected && !_hasEnded) {
          _finishCall(status: CallStatus.missed, message: 'No answer');
        }
      },
    );
  }

  Future<void> _initCall() async {
    if (!kIsWeb) {
      try {
        await WebRTC.initialize();
      } catch (_) {}
    }
    try {
      await _localRenderer.initialize();
      await _remoteRenderer.initialize();
    } catch (_) {}

    final mediaOk = await _setupLocalMedia();
    if (!mounted || _hasEnded) return;
    if (!mediaOk) {
      await _finishCall(
        status: CallStatus.failed,
        message: 'Could not access microphone or camera.',
      );
      return;
    }

    await _createPeerConnection();
    if (!mounted || _hasEnded) return;

    _listenSignaling();

    if (widget.isOutgoing && !_offerSent) {
      await _sendOffer();
    }
  }

  Future<bool> _setupLocalMedia() async {
    try {
      _applySpeakerphone();
      final constraints = <String, dynamic>{
        'audio': true,
        'video': widget.callType == CallType.video
            ? <String, dynamic>{
                'facingMode': 'user',
                'width': {'ideal': 720},
                'height': {'ideal': 1280},
              }
            : false,
      };
      final stream = await navigator.mediaDevices.getUserMedia(constraints);
      if (!mounted || _hasEnded) {
        for (final t in stream.getTracks()) {
          t.stop();
        }
        await stream.dispose();
        return false;
      }
      _localStream = stream;
      _localRenderer.srcObject = stream;
      if (mounted) setState(() {});
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _createPeerConnection() async {
    if (_peerConnection != null) return;
    final pc = await createPeerConnection(CallConfig.buildPeerConfig());
    _peerConnection = pc;

    pc.onIceCandidate = (candidate) {
      if (candidate.candidate != null && candidate.candidate!.isNotEmpty) {
        CallService.addCandidate(
          widget.callId,
          isCaller: widget.isOutgoing,
          candidate: {
            'candidate': candidate.candidate,
            'sdpMid': candidate.sdpMid,
            'sdpMLineIndex': candidate.sdpMLineIndex,
          },
        );
      }
    };

    pc.onTrack = (event) {
      if (!mounted || _hasEnded) return;
      final stream = event.streams.isNotEmpty ? event.streams.first : null;
      if (stream != null) {
        _remoteStream = stream;
        _remoteRenderer.srcObject = stream;
        _markConnected();
      }
    };

    pc.onConnectionState = (state) {
      if (!mounted || _hasEnded) return;
      if (state == RTCPeerConnectionState.RTCPeerConnectionStateConnected) {
        _disconnectGraceTimer?.cancel();
        _markConnected();
      } else if (state ==
          RTCPeerConnectionState.RTCPeerConnectionStateDisconnected) {
        if (mounted && !_hasEnded) {
          setState(() => _statusLabel = 'Reconnecting...');
        }
        try {
          pc.restartIce();
        } catch (_) {}
        _disconnectGraceTimer?.cancel();
        _disconnectGraceTimer = Timer(const Duration(seconds: 7), () {
          if (mounted && !_hasEnded) {
            _finishCall(status: CallStatus.failed, message: 'Connection lost');
          }
        });
      } else if (state == RTCPeerConnectionState.RTCPeerConnectionStateFailed) {
        _disconnectGraceTimer?.cancel();
        _finishCall(status: CallStatus.failed, message: 'Connection lost');
      }
    };

    if (_localStream != null) {
      for (final track in _localStream!.getTracks()) {
        await pc.addTrack(track, _localStream!);
      }
    }
  }

  void _listenSignaling() {
    _callSub = CallService.watchCall(widget.callId).listen((rec) async {
      if (!mounted || _hasEnded) return;
      if (rec == null) {
        _finishCall(sendEnd: false, message: 'Call ended');
        return;
      }

      if (rec.status == CallStatus.rejected) {
        _finishCall(sendEnd: false, message: 'Call declined');
        return;
      }
      if (rec.status == CallStatus.busy) {
        _finishCall(sendEnd: false, message: '${widget.peerName} is busy');
        return;
      }
      if (isTerminalCallStatus(rec.status)) {
        _finishCall(sendEnd: false, message: 'Call ended');
        return;
      }

      // Callee receives offer -> setRemoteDescription & send answer
      if (!widget.isOutgoing &&
          rec.offer != null &&
          !_hasRemoteDescription &&
          _peerConnection != null) {
        final sdp = rec.offer!['sdp'] as String?;
        final type = rec.offer!['type'] as String?;
        if (sdp != null && type != null) {
          await _peerConnection!
              .setRemoteDescription(RTCSessionDescription(sdp, type));
          if (!mounted || _hasEnded) return;
          _hasRemoteDescription = true;
          await _flushRemoteCandidates();
          if (!mounted || _hasEnded) return;
          if (!_answerSent) await _sendAnswer();
        }
      }

      // Caller receives answer -> setRemoteDescription
      if (widget.isOutgoing &&
          rec.answer != null &&
          !_hasRemoteDescription &&
          _peerConnection != null) {
        final sdp = rec.answer!['sdp'] as String?;
        final type = rec.answer!['type'] as String?;
        if (sdp != null && type != null) {
          await _peerConnection!
              .setRemoteDescription(RTCSessionDescription(sdp, type));
          if (!mounted || _hasEnded) return;
          _hasRemoteDescription = true;
          await _flushRemoteCandidates();
        }
      }
    });

    _candSub = CallService.watchRemoteCandidates(
      widget.callId,
      isCaller: widget.isOutgoing,
    ).listen((snap) async {
      if (!mounted || _hasEnded) return;
      for (final d in snap.docs) {
        if (!mounted || _hasEnded) return;
        if (_processedCandidateIds.contains(d.id)) continue;
        _processedCandidateIds.add(d.id);
        final m = d.data();
        final candStr = m['candidate'] as String?;
        if (candStr == null || candStr.isEmpty) continue;
        final cand = RTCIceCandidate(
          candStr,
          m['sdpMid'] as String?,
          m['sdpMLineIndex'] as int?,
        );
        if (_hasRemoteDescription && _peerConnection != null) {
          try {
            await _peerConnection!.addCandidate(cand);
          } catch (_) {}
        } else {
          _queuedRemoteCandidates.add(cand);
        }
      }
    });
  }

  Future<void> _sendOffer() async {
    if (_peerConnection == null || _offerSent) return;
    _offerSent = true;
    try {
      final offer = await _peerConnection!.createOffer({
        'offerToReceiveAudio': true,
        'offerToReceiveVideo': widget.callType == CallType.video,
      });
      await _peerConnection!.setLocalDescription(offer);
      await CallService.setOffer(widget.callId, {
        'sdp': offer.sdp,
        'type': offer.type,
      });
    } catch (_) {}
  }

  Future<void> _sendAnswer() async {
    if (_peerConnection == null || _answerSent) return;
    _answerSent = true;
    try {
      final answer = await _peerConnection!.createAnswer({
        'offerToReceiveAudio': true,
        'offerToReceiveVideo': widget.callType == CallType.video,
      });
      await _peerConnection!.setLocalDescription(answer);
      await CallService.setAnswer(widget.callId, {
        'sdp': answer.sdp,
        'type': answer.type,
      });
    } catch (_) {}
  }

  Future<void> _flushRemoteCandidates() async {
    if (_peerConnection == null) return;
    for (final c in _queuedRemoteCandidates) {
      try {
        await _peerConnection!.addCandidate(c);
      } catch (_) {}
    }
    _queuedRemoteCandidates.clear();
  }

  void _markConnected() {
    _ringTimeoutTimer?.cancel();
    if (mounted && !_isConnected) {
      setState(() {
        _isConnected = true;
        _statusLabel = 'Connected';
      });
    }
    _applySpeakerphone();
  }

  void _applySpeakerphone() {
    if (kIsWeb) return;
    try {
      Helper.setSpeakerphoneOn(_speakerEnabled);
    } catch (_) {}
  }

  void _toggleMic() {
    final track = _localStream?.getAudioTracks().firstOrNull;
    if (track == null) return;
    track.enabled = !track.enabled;
    setState(() => _micEnabled = track.enabled);
  }

  void _toggleCam() {
    final track = _localStream?.getVideoTracks().firstOrNull;
    if (track == null) return;
    track.enabled = !track.enabled;
    setState(() => _camEnabled = track.enabled);
  }

  Future<void> _switchCamera() async {
    final track = _localStream?.getVideoTracks().firstOrNull;
    if (track == null) return;
    try {
      await Helper.switchCamera(track);
    } catch (_) {}
  }

  void _toggleSpeaker() {
    setState(() => _speakerEnabled = !_speakerEnabled);
    _applySpeakerphone();
  }

  Future<void> _finishCall({
    bool sendEnd = true,
    CallStatus status = CallStatus.ended,
    String? message,
  }) async {
    if (_hasEnded) return;
    _hasEnded = true;
    _timer?.cancel();
    _ringTimeoutTimer?.cancel();
    _disconnectGraceTimer?.cancel();
    _callSub?.cancel();
    _candSub?.cancel();
    if (CallService.activeCallId.value == widget.callId) {
      CallService.activeCallId.value = null;
    }

    if (sendEnd) {
      await CallService.endCall(widget.callId, status: status);
    }
    await _disposeMedia();
    if (mounted) {
      if (message != null) toast(context, message);
      Navigator.of(context).pop();
    }
  }

  Future<void> _disposeMedia() async {
    try {
      for (final t in _localStream?.getTracks() ?? <MediaStreamTrack>[]) {
        t.stop();
      }
      _localRenderer.srcObject = null;
      _remoteRenderer.srcObject = null;
      await _localStream?.dispose();
      await _remoteStream?.dispose();
      await _peerConnection?.close();
      await _localRenderer.dispose();
      await _remoteRenderer.dispose();
    } catch (_) {}
  }

  @override
  void dispose() {
    if (!_hasEnded) {
      _hasEnded = true;
      _timer?.cancel();
      _ringTimeoutTimer?.cancel();
      _disconnectGraceTimer?.cancel();
      _callSub?.cancel();
      _candSub?.cancel();
      if (CallService.activeCallId.value == widget.callId) {
        CallService.activeCallId.value = null;
      }
      CallService.endCall(widget.callId);
      _disposeMedia();
    }
    super.dispose();
  }

  String _formatDuration(int s) {
    final m = (s ~/ 60).toString().padLeft(2, '0');
    final sec = (s % 60).toString().padLeft(2, '0');
    return '$m:$sec';
  }

  @override
  Widget build(BuildContext context) {
    final isVideo = widget.callType == CallType.video;
    return Scaffold(
      backgroundColor: kInk,
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (isVideo && _isConnected)
            RTCVideoView(
              _remoteRenderer,
              objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
            )
          else
            SafeArea(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Avatar(url: widget.peerPhoto, radius: 56),
                  const SizedBox(height: 20),
                  Text(
                    widget.peerName,
                    style: displayStyle(size: 30, color: Colors.white),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _isConnected
                        ? _formatDuration(_secondsElapsed)
                        : _statusLabel,
                    style: const TextStyle(
                      color: Color(0xFFB5A9AC),
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),

          if (isVideo && _camEnabled)
            Positioned(
              top: MediaQuery.of(context).padding.top + 16,
              right: 16,
              width: 108,
              height: 156,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: RTCVideoView(
                  _localRenderer,
                  mirror: true,
                  objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                ),
              ),
            ),

          if (isVideo && _isConnected)
            Positioned(
              top: MediaQuery.of(context).padding.top + 20,
              left: 20,
              right: 140,
              child: Align(
                alignment: Alignment.centerLeft,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.black54,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Text(
                    '${widget.peerName} · ${_formatDuration(_secondsElapsed)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ),

          Positioned(
            left: 20,
            right: 20,
            bottom: MediaQuery.of(context).padding.bottom + 28,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _ctrlBtn(
                  icon: _micEnabled ? Icons.mic_rounded : Icons.mic_off_rounded,
                  active: !_micEnabled,
                  onTap: _toggleMic,
                ),
                _ctrlBtn(
                  icon: _speakerEnabled
                      ? Icons.volume_up_rounded
                      : Icons.hearing_rounded,
                  active: _speakerEnabled,
                  onTap: _toggleSpeaker,
                ),
                if (isVideo) ...[
                  _ctrlBtn(
                    icon: _camEnabled
                        ? Icons.videocam_rounded
                        : Icons.videocam_off_rounded,
                    active: !_camEnabled,
                    onTap: _toggleCam,
                  ),
                  _ctrlBtn(
                    icon: Icons.cameraswitch_rounded,
                    active: false,
                    onTap: _switchCamera,
                  ),
                ],
                GestureDetector(
                  onTap: () => _finishCall(status: CallStatus.ended),
                  child: Container(
                    width: 60,
                    height: 60,
                    decoration: const BoxDecoration(
                      color: Color(0xFFD9383A),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.call_end_rounded,
                        color: Colors.white, size: 26),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _ctrlBtn({
    required IconData icon,
    required bool active,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 52,
        height: 52,
        decoration: BoxDecoration(
          color: active ? Colors.white : Colors.white.withOpacity(0.16),
          shape: BoxShape.circle,
        ),
        child: Icon(
          icon,
          color: active ? kInk : Colors.white,
          size: 22,
        ),
      ),
    );
  }
}
