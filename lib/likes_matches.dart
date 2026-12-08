import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:permission_handler/permission_handler.dart';

import 'backend.dart';
import 'call_config.dart';
import 'call_service.dart';
import 'models.dart';
import 'theme.dart';
import 'webrtc_call_screen.dart';
import 'widgets.dart';

// ------------------------------------------------------------ match dialog

/// Shows "It's a match" and opens the chat if the user taps Say hello.
Future<void> showMatchDialog(
  BuildContext context, {
  required AppUser me,
  required AppUser other,
  required String matchId,
}) async {
  final openChat = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: Colors.white,
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        const SizedBox(height: 8),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Avatar(url: me.mainPhoto, radius: 38),
          const SizedBox(width: 12),
          Avatar(url: other.mainPhoto, radius: 38),
        ]),
        const SizedBox(height: 18),
        Text("It's a match", style: displayStyle(size: 26)),
        const SizedBox(height: 6),
        Text('You and ${other.name} like each other.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: kMuted)),
        const SizedBox(height: 18),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: kBrand,
            minimumSize: const Size.fromHeight(48),
            shape: const StadiumBorder(),
          ),
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Say hello'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Keep browsing'),
        ),
      ]),
    ),
  );
  if (openChat == true && context.mounted) {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => ChatScreen(
          matchId: matchId,
          otherId: other.uid,
          otherName: other.name,
          otherPhoto: other.mainPhoto,
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------- likes

class LikesScreen extends StatefulWidget {
  final AppUser me;
  final PoolController pool;
  const LikesScreen({super.key, required this.me, required this.pool});

  @override
  State<LikesScreen> createState() => _LikesScreenState();
}

class _LikesScreenState extends State<LikesScreen> {
  List<LikeItem>? items;
  String? error;
  final Set<String> _processing = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final l = await Backend.likesReceived(widget.me);
      if (!mounted) return;
      setState(() {
        items = l;
        error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => error = Backend.friendlyError(e));
    }
  }

  void _removeLocal(String id) {
    final l = items;
    if (l == null || !mounted) return;
    setState(() => items = l.where((i) => i.user.uid != id).toList());
  }

  Future<void> _likeBack(AppUser u) async {
    if (_processing.contains(u.uid)) return;
    HapticFeedback.mediumImpact();
    setState(() => _processing.add(u.uid));
    try {
      final matchId = await Backend.like(widget.me, u);
      widget.pool.removeUser(u.uid);
      _removeLocal(u.uid);
      if (matchId != null && mounted) {
        await showMatchDialog(context,
            me: widget.me, other: u, matchId: matchId);
      }
    } catch (e) {
      if (mounted) toast(context, Backend.friendlyError(e));
    } finally {
      if (mounted) setState(() => _processing.remove(u.uid));
    }
  }

  Future<void> _pass(AppUser u) async {
    if (_processing.contains(u.uid)) return;
    HapticFeedback.lightImpact();
    setState(() => _processing.add(u.uid));
    try {
      await Backend.pass(u.uid);
      widget.pool.removeUser(u.uid);
      _removeLocal(u.uid);
      if (mounted) toast(context, 'Passed on ${u.name}');
    } catch (e) {
      if (mounted) toast(context, Backend.friendlyError(e));
    } finally {
      if (mounted) setState(() => _processing.remove(u.uid));
    }
  }

  void _open(LikeItem item) {
    final u = item.user;
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => ProfileDetailScreen(
          user: u,
          likeLabel: 'Like back',
          onLike: () => _likeBack(u),
          onPass: () => _pass(u),
          onRemoved: () {
            widget.pool.removeUser(u.uid);
            _removeLocal(u.uid);
          },
        ),
      ),
    );
  }

  Widget _card(LikeItem item) {
    final u = item.user;
    final isWorking = _processing.contains(u.uid);

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: kLine),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(17),
        child: Stack(
          fit: StackFit.expand,
          children: [
            GestureDetector(
              onTap: () => _open(item),
              child: NetImage(url: u.mainPhoto),
            ),
            IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.transparent,
                      Colors.transparent,
                      Colors.black.withOpacity(0.72),
                      Colors.black.withOpacity(0.90),
                    ],
                    stops: const [0.0, 0.45, 0.75, 1.0],
                  ),
                ),
              ),
            ),
            if (item.spark)
              Positioned(
                top: 10,
                left: 10,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: kBrand,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.auto_awesome, size: 12, color: Colors.white),
                      SizedBox(width: 4),
                      Text('Spark',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          )),
                    ],
                  ),
                ),
              ),
            Positioned(
              left: 10,
              right: 10,
              bottom: 10,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  GestureDetector(
                    onTap: () => _open(item),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                '${u.name}, ${u.age}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 15,
                                ),
                              ),
                            ),
                            if (u.verified) ...[
                              const SizedBox(width: 4),
                              const Icon(Icons.verified,
                                  size: 14, color: kBrand),
                            ],
                          ],
                        ),
                        if (item.comment != null &&
                            item.comment!.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            '"${item.comment!}"',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11.5,
                            ),
                          ),
                        ] else if (u.city.isNotEmpty) ...[
                          const SizedBox(height: 1),
                          Text(
                            u.city,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Colors.white.withOpacity(0.78),
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: GestureDetector(
                          onTap: isWorking ? null : () => _pass(u),
                          child: Container(
                            height: 34,
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.18),
                              borderRadius: BorderRadius.circular(17),
                            ),
                            child: const Center(
                              child: Icon(
                                Icons.close_rounded,
                                color: Colors.white,
                                size: 17,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 2,
                        child: GestureDetector(
                          onTap: isWorking ? null : () => _likeBack(u),
                          child: Container(
                            height: 34,
                            decoration: BoxDecoration(
                              color: kBrand,
                              borderRadius: BorderRadius.circular(17),
                            ),
                            child: Center(
                              child: isWorking
                                  ? const SizedBox(
                                      width: 15,
                                      height: 15,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : const Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Icon(
                                          Icons.favorite_rounded,
                                          color: Colors.white,
                                          size: 14,
                                        ),
                                        SizedBox(width: 5),
                                        Text(
                                          'Match',
                                          style: TextStyle(
                                            color: Colors.white,
                                            fontWeight: FontWeight.w700,
                                            fontSize: 12,
                                          ),
                                        ),
                                      ],
                                    ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = items;
    Widget body;
    if (error != null && l == null) {
      body = EmptyState(
        icon: Icons.wifi_off,
        title: 'Could not load',
        body: error!,
        cta: 'Try again',
        onCta: _load,
      );
    } else if (l == null) {
      body = const Center(child: CircularProgressIndicator());
    } else if (l.isEmpty) {
      body = EmptyState(
        icon: Icons.favorite_border,
        title: 'No new likes yet',
        body:
            'When someone likes your profile, they will appear here. Answer prompts or send a Spark to get noticed!',
        cta: 'Refresh',
        onCta: _load,
      );
    } else {
      body = RefreshIndicator(
        onRefresh: _load,
        child: GridView.builder(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 0.68,
          ),
          itemCount: l.length,
          itemBuilder: (_, i) => _card(l[i]),
        ),
      );
    }
    return Column(children: [
      screenTitle(
        'Likes You',
        trailing: (l != null && l.isNotEmpty)
            ? Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: kBrandSoft,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Text(
                  '${l.length}',
                  style: const TextStyle(
                    color: kBrand,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              )
            : null,
      ),
      Expanded(child: body),
    ]);
  }
}

// ----------------------------------------------------------------- matches

class MatchesScreen extends StatefulWidget {
  final AppUser me;
  const MatchesScreen({super.key, required this.me});

  @override
  State<MatchesScreen> createState() => _MatchesScreenState();
}

class _MatchesScreenState extends State<MatchesScreen> {
  late final Stream<List<MatchItem>> stream = Backend.watchMatches();

  AppUser get me => widget.me;

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      screenTitle('Matches'),
      Expanded(
        child: StreamBuilder<List<MatchItem>>(
          stream: stream,
          builder: (context, snap) {
            if (snap.hasError) {
              return EmptyState(
                icon: Icons.wifi_off,
                title: 'Could not load',
                body: Backend.friendlyError(snap.error!),
              );
            }
            if (!snap.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final list = snap.data!;
            if (list.isEmpty) {
              return const EmptyState(
                icon: Icons.chat_bubble_outline,
                title: 'No matches yet',
                body: 'When a like is mutual, you can start chatting here.',
              );
            }
            return ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
              itemCount: list.length,
              itemBuilder: (_, i) {
                final m = list[i];
                final name = m.otherName(me.uid);
                final mine = m.lastSender == me.uid;
                final yourTurn = !mine;
                return ListTile(
                  contentPadding: const EdgeInsets.symmetric(vertical: 4),
                  leading: Avatar(url: m.otherPhoto(me.uid), radius: 28),
                  title: Row(
                    children: [
                      Flexible(
                        child: Text(name,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontWeight: FontWeight.w700, fontSize: 16)),
                      ),
                      if (yourTurn) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: kBrandSoft,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Text(
                            'Your turn',
                            style: TextStyle(
                              color: kBrand,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  subtitle: Text(
                    m.lastMessage.isEmpty
                        ? 'Say hello'
                        : (mine ? 'You: ${m.lastMessage}' : m.lastMessage),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: yourTurn ? kInk : kMuted,
                      fontWeight: yourTurn ? FontWeight.w600 : FontWeight.w400,
                      fontSize: 13.5,
                    ),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded,
                      color: kMuted, size: 20),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => ChatScreen(
                        matchId: m.id,
                        otherId: m.otherId(me.uid),
                        otherName: name,
                        otherPhoto: m.otherPhoto(me.uid),
                      ),
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    ]);
  }
}

// -------------------------------------------------------------------- chat

class ChatScreen extends StatefulWidget {
  final String matchId;
  final String otherId;
  final String otherName;
  final String? otherPhoto;
  const ChatScreen({
    super.key,
    required this.matchId,
    required this.otherId,
    required this.otherName,
    this.otherPhoto,
  });

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> with WidgetsBindingObserver {
  final ctrl = TextEditingController();
  late final Stream<List<ChatMsg>> stream =
      Backend.watchMessages(widget.matchId);
  late final Stream<DocumentSnapshot<Json>> matchStream =
      Backend.matches.doc(widget.matchId).snapshots();
  bool sendingPhoto = false;
  DateTime? _lastTypingWrite;
  Timer? _typingClearTimer;
  String? _lastMarkedMsgId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Backend.openChatId = widget.matchId;
    Backend.markChatRead(widget.matchId);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      _typingClearTimer?.cancel();
      Backend.setTyping(widget.matchId, false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _typingClearTimer?.cancel();
    Backend.setTyping(widget.matchId, false);
    if (Backend.openChatId == widget.matchId) Backend.openChatId = null;
    ctrl.dispose();
    super.dispose();
  }

  void _onChanged(String val) {
    final hasText = val.trim().isNotEmpty;
    if (!hasText) {
      Backend.setTyping(widget.matchId, false);
      return;
    }
    final now = DateTime.now();
    if (_lastTypingWrite == null ||
        now.difference(_lastTypingWrite!).inSeconds >= 2) {
      _lastTypingWrite = now;
      Backend.setTyping(widget.matchId, true);
    }
    _typingClearTimer?.cancel();
    _typingClearTimer = Timer(const Duration(seconds: 4), () {
      Backend.setTyping(widget.matchId, false);
    });
  }

  String _hm(DateTime d) =>
      '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

  Future<void> _send([String? customText]) async {
    final t = (customText ?? ctrl.text).trim();
    if (t.isEmpty) return;
    if (customText == null) ctrl.clear();
    _typingClearTimer?.cancel();
    Backend.setTyping(widget.matchId, false);
    try {
      await Backend.sendMessage(widget.matchId, t, otherId: widget.otherId);
    } catch (e) {
      if (mounted) {
        if (customText == null && ctrl.text.isEmpty) ctrl.text = t;
        toast(context, Backend.friendlyError(e));
      }
    }
  }

  Future<void> _sendPhoto() async {
    if (sendingPhoto) return;
    setState(() => sendingPhoto = true);
    try {
      await Backend.sendImageMessage(widget.matchId, otherId: widget.otherId);
    } catch (e) {
      if (mounted) toast(context, Backend.friendlyError(e));
    }
    if (mounted) setState(() => sendingPhoto = false);
  }

  Future<void> _startCall(CallType type) async {
    final perm = await CallService.ensurePermissions(type);
    if (!mounted) return;
    if (!perm.granted) {
      toast(context, perm.message ?? 'Permission denied');
      if (perm.permanentlyDenied) openAppSettings();
      return;
    }
    try {
      final me = await Backend.getMe();
      final call = await CallService.createCall(
        matchId: widget.matchId,
        calleeId: widget.otherId,
        callType: type,
        callerName: me?.name ?? 'Hookin Match',
        callerPhoto: me?.mainPhoto,
      );
      if (!mounted) return;
      CallService.activeCallId.value = call.id;
      try {
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => WebRtcCallScreen(
              callId: call.id,
              callType: type,
              peerId: widget.otherId,
              peerName: widget.otherName,
              peerPhoto: widget.otherPhoto,
              isOutgoing: true,
            ),
          ),
        );
      } finally {
        if (CallService.activeCallId.value == call.id) {
          CallService.activeCallId.value = null;
        }
      }
    } catch (e) {
      if (mounted) toast(context, Backend.friendlyError(e));
    }
  }

  Future<void> _menu(String v) async {
    if (v == 'unmatch') {
      final ok = await confirmDialog(
        context,
        title: 'Unmatch ${widget.otherName}?',
        body: 'This deletes your chat. You will not see each other in matches.',
        confirmText: 'Unmatch',
        danger: true,
      );
      if (!ok) return;
      try {
        await Backend.removeMatch(widget.matchId);
        if (mounted) Navigator.pop(context);
      } catch (e) {
        if (mounted) toast(context, Backend.friendlyError(e));
      }
      return;
    }
    final done = await showSafetySheet(
      context,
      otherId: widget.otherId,
      otherName: widget.otherName,
      matchId: widget.matchId,
    );
    if (done && mounted) Navigator.pop(context);
  }

  Widget _bubble(ChatMsg m, bool mine, {String? receipt}) {
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints:
            BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.75),
        margin: const EdgeInsets.symmetric(vertical: 3),
        padding: EdgeInsets.symmetric(
            horizontal: m.imageUrl != null ? 6 : 14,
            vertical: m.imageUrl != null ? 6 : 10),
        decoration: BoxDecoration(
          color: mine ? kBrand : kSoft,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(18),
            topRight: const Radius.circular(18),
            bottomLeft: Radius.circular(mine ? 18 : 4),
            bottomRight: Radius.circular(mine ? 4 : 18),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (m.imageUrl != null)
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 240),
                  child: NetImage(url: m.imageUrl),
                ),
              )
            else
              Text(m.text,
                  style: TextStyle(
                      color: mine ? Colors.white : kInk,
                      fontSize: 15,
                      height: 1.3)),
            if (m.at != null || receipt != null)
              Padding(
                padding: EdgeInsets.only(
                    top: 3, right: m.imageUrl != null ? 6 : 0),
                child: Text(
                    [if (m.at != null) _hm(m.at!), if (receipt != null) receipt]
                        .join(' · '),
                    style: TextStyle(
                        fontSize: 10,
                        color: mine ? Colors.white70 : kMuted)),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final me = Backend.uid;
    return StreamBuilder<DocumentSnapshot<Json>>(
      stream: matchStream,
      builder: (context, matchSnap) {
        final match = (matchSnap.hasData && matchSnap.data!.exists)
            ? MatchItem.fromDoc(matchSnap.data!)
            : null;
        final isTyping = match?.isOtherTyping(me) ?? false;
        final isRead = match?.isLastMessageReadByOther(me) ?? false;

        return Scaffold(
          appBar: AppBar(
            backgroundColor: kBg,
            surfaceTintColor: Colors.transparent,
            titleSpacing: 0,
            title: Row(children: [
              Avatar(url: widget.otherPhoto, radius: 18),
              const SizedBox(width: 10),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(widget.otherName,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 16)),
                    if (isTyping)
                      const Text('typing...',
                          style: TextStyle(
                              fontSize: 11.5,
                              color: kBrand,
                              fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
            ]),
            actions: [
              IconButton(
                icon: const Icon(Icons.call_outlined),
                tooltip: 'Audio call',
                onPressed: () => _startCall(CallType.audio),
              ),
              IconButton(
                icon: const Icon(Icons.videocam_outlined),
                tooltip: 'Video call',
                onPressed: () => _startCall(CallType.video),
              ),
              PopupMenuButton<String>(
                onSelected: _menu,
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'unmatch', child: Text('Unmatch')),
                  PopupMenuItem(value: 'safety', child: Text('Report or block')),
                ],
              ),
            ],
          ),
          body: Column(children: [
            Container(
              width: double.infinity,
              decoration: const BoxDecoration(
                color: kSoft,
                border: Border(bottom: BorderSide(color: kLine)),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: const Text(
                'Stay safe: never share OTPs or send money. Meet in public first.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 11.5, color: kMuted),
              ),
            ),
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: () => FocusScope.of(context).unfocus(),
                child: StreamBuilder<List<ChatMsg>>(
                  stream: stream,
                  builder: (context, snap) {
                    if (snap.hasError) {
                      return EmptyState(
                        icon: Icons.chat_bubble_outline,
                        title: 'Chat not available',
                        body: 'This chat may have been closed.',
                        cta: 'Go back',
                        onCta: () => Navigator.pop(context),
                      );
                    }
                    if (!snap.hasData) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    final msgs = snap.data!;
                    if (msgs.isNotEmpty &&
                        msgs.first.sender != me &&
                        msgs.first.id != _lastMarkedMsgId) {
                      _lastMarkedMsgId = msgs.first.id;
                      Backend.markChatRead(widget.matchId);
                    }
                    if (msgs.isEmpty) {
                      return Center(
                        child: Text('Say hi to ${widget.otherName}.',
                            style: const TextStyle(color: kMuted)),
                      );
                    }
                    return ListView.builder(
                      reverse: true,
                      padding: const EdgeInsets.all(16),
                      itemCount: msgs.length,
                      itemBuilder: (_, i) {
                        final m = msgs[i];
                        final mine = m.sender == me;
                        final receipt = (i == 0 && mine)
                            ? (isRead ? 'Read' : 'Sent')
                            : null;
                        return _bubble(m, mine, receipt: receipt);
                      },
                    );
                  },
                ),
              ),
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: Row(
                children: [
                  for (final prompt in const [
                    'Hey! How has your day been?',
                    'Coffee or drinks this weekend?',
                    'Loved your profile',
                    'What is your go-to weekend vibe?',
                  ])
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ActionChip(
                        visualDensity: VisualDensity.compact,
                        backgroundColor: kSoft,
                        side: const BorderSide(color: kLine),
                        shape: const StadiumBorder(),
                        label: Text(prompt,
                            style: const TextStyle(
                                fontSize: 12,
                                color: kInk,
                                fontWeight: FontWeight.w500)),
                        onPressed: () => _send(prompt),
                      ),
                    ),
                ],
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 12, 8),
                child: Row(children: [
                  IconButton(
                    icon: sendingPhoto
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.photo_outlined, color: kMuted),
                    tooltip: 'Send photo',
                    onPressed: sendingPhoto ? null : _sendPhoto,
                  ),
                  Expanded(
                    child: TextField(
                      controller: ctrl,
                      maxLength: 1000,
                      maxLines: 4,
                      minLines: 1,
                      onChanged: _onChanged,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _send(),
                      textCapitalization: TextCapitalization.sentences,
                      decoration: inputDeco('Message').copyWith(
                        counterText: '',
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 18, vertical: 12),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(30),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    style: IconButton.styleFrom(backgroundColor: kBrand),
                    onPressed: () => _send(),
                    icon: const Icon(Icons.arrow_upward),
                  ),
                ]),
              ),
            ),
          ]),
        );
      },
    );
  }
}
