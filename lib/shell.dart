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
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          color: kInk,
          border: Border(top: BorderSide(color: Color(0xFF2B2023), width: 0.8)),
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 58,
            child: Row(
              children: [
                _item(0, Icons.explore_outlined, Icons.explore_rounded, 'Discover'),
                _item(1, Icons.auto_awesome_outlined, Icons.auto_awesome_rounded, 'Sparks'),
                _item(2, Icons.favorite_border_rounded, Icons.favorite_rounded, 'Likes'),
                _item(3, Icons.chat_bubble_outline_rounded, Icons.chat_bubble_rounded, 'Matches'),
                _item(4, Icons.person_outline_rounded, Icons.person_rounded, 'Profile'),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _item(int i, IconData inactiveIcon, IconData activeIcon, String label) {
    final sel = tab == i;
    return Expanded(
      child: Tooltip(
        message: label,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            if (tab != i) {
              HapticFeedback.selectionClick();
              setState(() => tab = i);
            }
          },
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AnimatedScale(
                scale: sel ? 1.08 : 1.0,
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                child: Icon(
                  sel ? activeIcon : inactiveIcon,
                  size: 24,
                  color: sel ? Colors.white : const Color(0xFF8C8184),
                ),
              ),
              const SizedBox(height: 5),
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                width: sel ? 4 : 0,
                height: 4,
                decoration: const BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
