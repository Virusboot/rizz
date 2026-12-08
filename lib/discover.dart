import 'package:flutter/material.dart';

import 'backend.dart';
import 'events.dart';
import 'likes_matches.dart';
import 'models.dart';
import 'profile.dart';
import 'theme.dart';
import 'widgets.dart';

// ---------------------------------------------------------------- discover

class DiscoverScreen extends StatefulWidget {
  final AppUser me;
  final PoolController pool;
  const DiscoverScreen({super.key, required this.me, required this.pool});

  @override
  State<DiscoverScreen> createState() => _DiscoverScreenState();
}

class _DiscoverScreenState extends State<DiscoverScreen> {
  DiscoveryMode mode = DiscoveryMode.love;
  final Set<String> filters = <String>{};
  bool busy = false;

  static const chipDefs = <String, String>{
    'secondChances': 'Second Chances',
    'verified': 'Verified',
    'active': 'Active today',
    'new': 'New here',
  };

  bool _passes(AppUser u) {
    final now = DateTime.now();
    if (mode == DiscoveryMode.love &&
        !(u.intent == LookingFor.dating || u.intent == LookingFor.both)) {
      return false;
    }
    if (mode == DiscoveryMode.casual &&
        !(u.intent == LookingFor.casual || u.intent == LookingFor.both)) {
      return false;
    }
    if (filters.contains('secondChances') &&
        !(isSecondChancesStatus(u.relationshipStatus) || u.age >= 30)) {
      return false;
    }
    if (filters.contains('verified') && !u.verified) return false;
    if (filters.contains('active')) {
      final la = u.lastActive;
      if (la == null || now.difference(la).inHours > 24) return false;
    }
    if (filters.contains('new')) {
      final ca = u.createdAt;
      if (ca == null || now.difference(ca).inDays > 7) return false;
    }
    return true;
  }

  Future<void> _like(AppUser u, {bool spark = false, String? comment}) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final matchId =
          await Backend.like(widget.me, u, spark: spark, comment: comment);
      widget.pool.removeUser(u.uid);
      if (spark && mounted) {
        toast(context, 'Spark sent to ${u.name}');
      }
      if (matchId != null && mounted) {
        await showMatchDialog(context,
            me: widget.me, other: u, matchId: matchId);
      }
    } catch (e) {
      if (mounted) toast(context, Backend.friendlyError(e));
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> _likeWithComment(AppUser u, String? target) async {
    if (busy) return;
    final res = await showCommentLikeSheet(
      context,
      user: u,
      targetTitle: target,
      canSpark: widget.me.canSpark,
    );
    if (res == null || !mounted) return;
    await _like(
      u,
      spark: res.spark,
      comment: res.comment.isEmpty ? null : res.comment,
    );
  }

  Future<void> _pass(AppUser u) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await Backend.pass(u.uid);
      widget.pool.passed(u);
    } catch (e) {
      if (mounted) toast(context, Backend.friendlyError(e));
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> _undo() async {
    final last = widget.pool.lastPassed;
    if (last == null || busy) return;
    try {
      await Backend.undoPass(last.uid);
      widget.pool.undoPass();
    } catch (e) {
      if (mounted) toast(context, Backend.friendlyError(e));
    }
  }

  Future<void> _safety(AppUser u) async {
    final done =
        await showSafetySheet(context, otherId: u.uid, otherName: u.name);
    if (done) widget.pool.removeUser(u.uid);
  }

  void _openPrefs() {
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => PreferencesScreen(me: widget.me, pool: widget.pool),
      ),
    );
  }

  Widget _chips() {
    final keys = chipDefs.keys.toList();
    return SizedBox(
      height: 38,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        scrollDirection: Axis.horizontal,
        itemCount: keys.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          final k = keys[i];
          final sel = filters.contains(k);
          return ChoiceChip(
            label: Text(chipDefs[k]!),
            selected: sel,
            showCheckmark: false,
            visualDensity: VisualDensity.compact,
            selectedColor: kInk,
            backgroundColor: Colors.white,
            side: BorderSide(color: sel ? kInk : kLine),
            shape: const StadiumBorder(),
            labelStyle: TextStyle(
              color: sel ? Colors.white : kInk,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
            onSelected: (_) => setState(() {
              if (sel) {
                filters.remove(k);
              } else {
                filters.add(k);
              }
            }),
          );
        },
      ),
    );
  }

  Widget _content(PoolController pool) {
    final list = pool.pool.where(_passes).toList();
    if (pool.loading && pool.pool.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (pool.error != null && pool.pool.isEmpty) {
      return EmptyState(
        icon: Icons.wifi_off,
        title: 'Could not load',
        body: pool.error!,
        cta: 'Try again',
        onCta: () => pool.load(widget.me),
      );
    }
    if (list.isEmpty) {
      final filtered = filters.isNotEmpty && pool.pool.isNotEmpty;
      return EmptyState(
        icon: Icons.travel_explore,
        title: filtered ? 'No one matches these filters' : 'You are all caught up',
        body: filtered
            ? 'Try removing a filter to see more people.'
            : 'New people join every day. Widen your age range in preferences or check back soon.',
        cta: filtered ? 'Clear filters' : 'Refresh',
        onCta: filtered
            ? () => setState(filters.clear)
            : () => pool.load(widget.me),
      );
    }
    final u = list.first;
    return Stack(children: [
      ListView(
        key: ValueKey(u.uid),
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 100),
        children: [
          ProfileBody(
            user: u,
            matchPercent: compatibilityScore(widget.me, u),
            onLike: () => _like(u),
            onLikeWithTarget: (t) => _likeWithComment(u, t),
          ),
        ],
      ),
      Positioned(
        left: 24,
        bottom: 16,
        child: RoundButton(
          icon: Icons.close_rounded,
          iconColor: kInk,
          elevation: 2,
          onTap: () => _pass(u),
        ),
      ),
      Positioned(
        right: 24,
        bottom: 16,
        child: RoundButton(
          icon: Icons.favorite_rounded,
          color: kBrand,
          iconColor: Colors.white,
          elevation: 3,
          onTap: () => _like(u),
        ),
      ),
    ]);
  }

  Widget _modeBar() {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: kSoft,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: kLine),
      ),
      child: Row(
        children: [
          for (final m in DiscoveryMode.values)
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => setState(() => mode = m),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(
                    color: mode == m ? kBrand : Colors.transparent,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    modeLabel(m),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: mode == m ? Colors.white : kMuted,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      AnimatedBuilder(
        animation: widget.pool,
        builder: (context, _) {
          final list = widget.pool.pool.where(_passes).toList();
          final current = list.isNotEmpty ? list.first : null;
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
            child: Row(children: [
              const RizzLogo(size: 24),
              const Spacer(),
              if (mode != DiscoveryMode.social &&
                  widget.pool.lastPassed != null)
                IconButton(
                  icon: const Icon(Icons.undo_rounded, size: 22),
                  tooltip: 'Undo pass',
                  onPressed: _undo,
                ),
              if (mode != DiscoveryMode.social && current != null)
                IconButton(
                  icon: const Icon(Icons.more_horiz_rounded, size: 22),
                  tooltip: 'Safety options',
                  onPressed: () => _safety(current),
                ),
              IconButton(
                icon: const Icon(Icons.tune_rounded, size: 22),
                tooltip: 'Preferences',
                onPressed: _openPrefs,
              ),
            ]),
          );
        },
      ),
      _modeBar(),
      if (mode == DiscoveryMode.social)
        Expanded(child: EventsScreen(me: widget.me))
      else ...[
        _chips(),
        const SizedBox(height: 4),
        Expanded(
          child: AnimatedBuilder(
            animation: widget.pool,
            builder: (context, _) => _content(widget.pool),
          ),
        ),
      ],
    ]);
  }
}

// ------------------------------------------------------------------ sparks

class SparksScreen extends StatefulWidget {
  final AppUser me;
  final PoolController pool;
  const SparksScreen({super.key, required this.me, required this.pool});

  @override
  State<SparksScreen> createState() => _SparksScreenState();
}

class _SparksScreenState extends State<SparksScreen> {
  late AppUser me;
  bool busy = false;

  Future<void> _refillSpark([AppUser? u]) async {
    await Backend.resetSpark();
    final fresh = await Backend.getMe();
    if (!mounted) return;
    if (fresh != null) {
      setState(() => me = fresh);
      toast(context, 'Free Spark refilled');
      if (u != null) {
        await _confirmSpark(u);
      }
    }
  }

  @override
  void initState() {
    super.initState();
    me = widget.me;
  }

  @override
  void didUpdateWidget(SparksScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.me != oldWidget.me) {
      setState(() => me = widget.me);
    }
  }

  Future<void> _confirmSpark(AppUser u) async {
    if (busy) return;

    if (!me.canSpark) {
      final refill = await showModalBottomSheet<bool>(
        context: context,
        backgroundColor: Colors.white,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        builder: (ctx) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 20),
                  decoration: BoxDecoration(
                    color: kLine,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: kBrandSoft,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.auto_awesome, color: kBrand, size: 36),
                ),
                const SizedBox(height: 14),
                const Text(
                  'No Sparks Remaining',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 6),
                Text(
                  'You get 1 free Spark every week. Your next free Spark is in ${me.sparkDaysLeft} day(s).',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 13, color: kMuted),
                ),
                const SizedBox(height: 24),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: kBrand,
                    minimumSize: const Size.fromHeight(50),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  ),
                  icon: const Icon(Icons.refresh_rounded, size: 20),
                  label: const Text('Free Spark Refill (Test Refill)',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                  onPressed: () => Navigator.pop(ctx, true),
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('Close', style: TextStyle(color: kMuted)),
                ),
              ],
            ),
          ),
        ),
      );

      if (refill == true) {
        await _refillSpark(u);
      }
      return;
    }

    final send = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 20),
                decoration: BoxDecoration(
                  color: kLine,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Stack(
                alignment: Alignment.bottomRight,
                children: [
                  Container(
                    padding: const EdgeInsets.all(2),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: kLine, width: 1.5),
                    ),
                    child: Avatar(url: u.mainPhoto, radius: 40),
                  ),
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: const BoxDecoration(
                      color: kBrand,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.auto_awesome, color: Colors.white, size: 14),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                'Send a Spark to ${u.name}?',
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.4,
                ),
              ),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Text(
                  'Your profile is pinned to the top of ${u.name}\'s Likes.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 13.5, color: kMuted, height: 1.4),
                ),
              ),
              const SizedBox(height: 24),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: kBrand,
                  minimumSize: const Size.fromHeight(50),
                  shape: const StadiumBorder(),
                ),
                icon: const Icon(Icons.auto_awesome, size: 18),
                label: const Text('Send Spark',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                onPressed: () => Navigator.pop(ctx, true),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel', style: TextStyle(color: kMuted)),
              ),
            ],
          ),
        ),
      ),
    );

    if (send != true) return;

    setState(() => busy = true);
    try {
      final matchId = await Backend.like(me, u, spark: true);
      widget.pool.removeUser(u.uid);
      setState(() {
        me = me.copyWith(lastSparkAt: DateTime.now());
      });
      if (mounted) toast(context, 'Spark sent to ${u.name}');
      if (matchId != null && mounted) {
        await showMatchDialog(context, me: me, other: u, matchId: matchId);
      }
    } catch (e) {
      if (mounted) toast(context, Backend.friendlyError(e));
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> _pass(AppUser u) async {
    try {
      await Backend.pass(u.uid);
      widget.pool.passed(u);
    } catch (e) {
      if (mounted) toast(context, Backend.friendlyError(e));
    }
  }

  void _open(AppUser u) {
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => ProfileDetailScreen(
          user: u,
          likeLabel: me.canSpark ? 'Send Spark' : 'Like',
          onLike: () async {
            if (me.canSpark) {
              await _confirmSpark(u);
            } else {
              try {
                final matchId = await Backend.like(me, u);
                widget.pool.removeUser(u.uid);
                if (matchId != null && mounted) {
                  await showMatchDialog(context, me: me, other: u, matchId: matchId);
                }
              } catch (e) {
                if (mounted) toast(context, Backend.friendlyError(e));
              }
            }
          },
          onPass: () => _pass(u),
          onRemoved: () => widget.pool.removeUser(u.uid),
        ),
      ),
    );
  }

  Widget _sparkCard(AppUser u) {
    return GestureDetector(
      onTap: () => _open(u),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: kLine),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(17),
          child: Stack(
            fit: StackFit.expand,
            children: [
              NetImage(url: u.mainPhoto),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.transparent,
                      Color(0x28000000),
                      Color(0xC8000000),
                    ],
                    stops: [0.45, 0.72, 1.0],
                  ),
                ),
              ),
              Positioned(
                top: 10,
                right: 10,
                child: GestureDetector(
                  onTap: () => _confirmSpark(u),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: kBrand,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.auto_awesome, size: 13, color: Colors.white),
                        SizedBox(width: 4),
                        Text('Spark',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                              fontSize: 11.5,
                            )),
                      ],
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 12,
                right: 12,
                bottom: 12,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            '${u.name}, ${u.age}',
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                              fontSize: 15.5,
                            ),
                          ),
                        ),
                        if (u.verified) ...[
                          const SizedBox(width: 4),
                          const Icon(Icons.verified, size: 15, color: kBrand),
                        ],
                      ],
                    ),
                    if (u.city.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        u.city,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white.withOpacity(0.82),
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      screenTitle(
        'Sparks',
        trailing: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: me.canSpark ? kBrandSoft : kSoft,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.auto_awesome,
                  size: 14, color: me.canSpark ? kBrand : kMuted),
              const SizedBox(width: 4),
              Text(
                me.canSpark ? '1 left' : '0 left',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: me.canSpark ? kBrand : kMuted,
                ),
              ),
            ],
          ),
        ),
      ),
      Container(
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: kSoft,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: kLine),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: me.canSpark ? kBrandSoft : Colors.white,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(Icons.auto_awesome,
                  color: me.canSpark ? kBrand : kMuted, size: 18),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    me.canSpark ? 'Weekly Spark ready' : 'Weekly Spark used',
                    style: const TextStyle(
                      color: kInk,
                      fontWeight: FontWeight.w700,
                      fontSize: 13.5,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    me.canSpark
                        ? 'Stand out at the top of their Likes.'
                        : 'Next free spark in ${me.sparkDaysLeft} day(s).',
                    style: const TextStyle(color: kMuted, fontSize: 12),
                  ),
                ],
              ),
            ),
            if (!me.canSpark) ...[
              const SizedBox(width: 8),
              TextButton(
                style: TextButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: kInk,
                  side: const BorderSide(color: kLine),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  shape: const StadiumBorder(),
                ),
                onPressed: () => _refillSpark(),
                child: const Text('Refill',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
              ),
            ],
          ],
        ),
      ),
      Expanded(
        child: AnimatedBuilder(
          animation: widget.pool,
          builder: (context, _) {
            final pool = widget.pool;
            if (pool.loading && pool.pool.isEmpty) {
              return const Center(child: CircularProgressIndicator());
            }
            final picks = pool.pool.take(12).toList();
            if (picks.isEmpty) {
              return const EmptyState(
                icon: Icons.auto_awesome,
                title: 'No top picks right now',
                body: 'Check back soon. New people join every day.',
              );
            }
            return GridView.builder(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                childAspectRatio: 0.72,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
              ),
              itemCount: picks.length,
              itemBuilder: (context, index) => _sparkCard(picks[index]),
            );
          },
        ),
      ),
    ]);
  }
}
