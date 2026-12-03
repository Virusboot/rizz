import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'backend.dart';
import 'discover.dart';
import 'likes_matches.dart';
import 'models.dart';
import 'notifications.dart';
import 'profile.dart';
import 'theme.dart';

class Shell extends StatefulWidget {
  final AppUser me;
  const Shell({super.key, required this.me});

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  final PoolController pool = PoolController();
  int tab = 0;
  late AppUser currentMe = widget.me;
  StreamSubscription<DocumentSnapshot<Json>>? _userSub;

  @override
  void initState() {
    super.initState();
    currentMe = widget.me;
    pool.load(widget.me);
    Backend.onAppOpen(widget.me);
    Notifications.requestedTab.addListener(_onTabRequest);
    Notifications.start();

    _userSub = Backend.userRef(widget.me.uid).snapshots().listen((snap) {
      if (snap.exists && mounted) {
        setState(() {
          currentMe = AppUser.fromDoc(snap);
        });
      }
    });
  }

  void _onTabRequest() {
    final t = Notifications.requestedTab.value;
    if (t == null) return;
    Notifications.requestedTab.value = null;
    if (mounted) setState(() => tab = t);
  }

  @override
  void dispose() {
    _userSub?.cancel();
    Notifications.requestedTab.removeListener(_onTabRequest);
    pool.dispose();
    super.dispose();
  }

  Widget _page() {
    switch (tab) {
      case 0:
        return DiscoverScreen(me: currentMe, pool: pool);
      case 1:
        return SparksScreen(me: currentMe, pool: pool);
      case 2:
        return LikesScreen(me: currentMe, pool: pool);
      case 3:
        return MatchesScreen(me: currentMe);
      default:
        return ProfileScreen(me: currentMe, pool: pool);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 220),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          transitionBuilder: (child, animation) {
            return FadeTransition(opacity: animation, child: child);
          },
          child: KeyedSubtree(
            key: ValueKey<int>(tab),
            child: _page(),
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Container(
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(32),
            border: Border.all(color: kLine),
            boxShadow: const [
              BoxShadow(
                color: Color(0x0D000000),
                blurRadius: 16,
                offset: Offset(0, 4),
              ),
            ],
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final itemWidth = constraints.maxWidth / 5;
              return Stack(
                alignment: Alignment.centerLeft,
                children: [
                  AnimatedPositioned(
                    duration: const Duration(milliseconds: 240),
                    curve: Curves.easeOutCubic,
                    left: tab * itemWidth,
                    top: 0,
                    bottom: 0,
                    width: itemWidth,
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
                      decoration: BoxDecoration(
                        color: kBrandSoft,
                        borderRadius: BorderRadius.circular(26),
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      _item(0, Icons.explore_outlined, Icons.explore_rounded, 'Discover'),
                      _item(1, Icons.auto_awesome_outlined, Icons.auto_awesome_rounded, 'Sparks'),
                      _item(2, Icons.favorite_border_rounded, Icons.favorite_rounded, 'Likes'),
                      _item(3, Icons.chat_bubble_outline_rounded, Icons.chat_bubble_rounded, 'Matches'),
                      _item(4, Icons.person_outline_rounded, Icons.person_rounded, 'Profile'),
                    ],
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _item(int i, IconData inactiveIcon, IconData activeIcon, String label) {
    final sel = tab == i;
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          if (tab != i) {
            HapticFeedback.lightImpact();
            setState(() => tab = i);
          }
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedScale(
                scale: sel ? 1.06 : 1.0,
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOutCubic,
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 160),
                  child: Icon(
                    sel ? activeIcon : inactiveIcon,
                    key: ValueKey<bool>(sel),
                    size: 21,
                    color: sel ? kBrand : kInk.withOpacity(0.60),
                  ),
                ),
              ),
              const SizedBox(height: 3),
              // Label with animated font weight and color
              AnimatedDefaultTextStyle(
                duration: const Duration(milliseconds: 200),
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: sel ? FontWeight.w700 : FontWeight.w500,
                  color: sel ? kBrand : kMuted,
                  letterSpacing: sel ? 0.1 : 0,
                ),
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
