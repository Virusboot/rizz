import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'backend.dart';
import 'models.dart';
import 'theme.dart';
import 'widgets.dart';

class EventsScreen extends StatefulWidget {
  final AppUser me;
  const EventsScreen({super.key, required this.me});

  @override
  State<EventsScreen> createState() => _EventsScreenState();
}

class _EventsScreenState extends State<EventsScreen> {
  static const _categories = <String>[
    'All',
    'Coffee & Food',
    'Arts & Culture',
    'Outdoors',
    'Games & Social',
  ];

  List<HookinEvent>? items;
  String? error;
  String selectedCat = 'All';
  bool myEventsOnly = false;
  final Set<String> _busy = <String>{};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final list = await Backend.events();
      if (!mounted) return;
      setState(() {
        items = list;
        error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => error = Backend.friendlyError(e));
    }
  }

  Future<void> _toggleRsvp(HookinEvent e) async {
    if (_busy.contains(e.id)) return;
    HapticFeedback.selectionClick();
    final myId = Backend.uid;
    final joining = !e.attendees.contains(myId);
    setState(() => _busy.add(e.id));
    try {
      await Backend.toggleEventRsvp(e, joining);
      await _load();
      if (mounted) {
        toast(context, joining ? 'RSVP confirmed' : 'RSVP cancelled');
      }
    } catch (err) {
      if (mounted) toast(context, Backend.friendlyError(err));
    } finally {
      if (mounted) setState(() => _busy.remove(e.id));
    }
  }

  Future<void> _openCreateEvent([HookinEvent? existing]) async {
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final cityCtrl =
        TextEditingController(text: existing?.city ?? widget.me.city);
    final descCtrl = TextEditingController(text: existing?.description ?? '');
    var category = existing?.category ?? 'Coffee & Food';
    if (!_categories.contains(category)) category = 'Coffee & Food';
    var date = existing?.dateTime ??
        DateTime.now().add(const Duration(days: 3, hours: 5));

    final created = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: Colors.white,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
                20, 16, 20, MediaQuery.of(ctx).viewInsets.bottom + 20),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: 16),
                      decoration: BoxDecoration(
                        color: kLine,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  Text(existing == null ? 'Host a meetup' : 'Edit meetup',
                      style: displayStyle(size: 24)),
                  const SizedBox(height: 4),
                  const Text(
                    'Create a public social event for adults in your city',
                    style: TextStyle(color: kMuted, fontSize: 13),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: titleCtrl,
                    maxLength: 60,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: inputDeco('Event title',
                        hint: 'e.g. Sunday Coffee & Book Swap'),
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    value: category,
                    decoration: inputDeco('Category'),
                    items: _categories
                        .where((c) => c != 'All')
                        .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setModalState(() => category = v);
                    },
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: cityCtrl,
                    maxLength: 40,
                    textCapitalization: TextCapitalization.words,
                    decoration: inputDeco('City'),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: descCtrl,
                    maxLength: 160,
                    maxLines: 2,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: inputDeco('Description',
                        hint: 'What will people do together?'),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.calendar_today, size: 18),
                    label: Text(
                      '${date.day}/${date.month}/${date.year} at '
                      '${date.hour.toString().padLeft(2, '0')}:'
                      '${date.minute.toString().padLeft(2, '0')}',
                    ),
                    onPressed: () async {
                      final pickedDate = await showDatePicker(
                        context: ctx,
                        initialDate: date,
                        firstDate: DateTime.now(),
                        lastDate: DateTime.now().add(const Duration(days: 180)),
                      );
                      if (pickedDate == null || !ctx.mounted) return;
                      final pickedTime = await showTimePicker(
                        context: ctx,
                        initialTime: TimeOfDay.fromDateTime(date),
                      );
                      if (pickedTime == null || !ctx.mounted) return;
                      setModalState(() {
                        date = DateTime(
                          pickedDate.year,
                          pickedDate.month,
                          pickedDate.day,
                          pickedTime.hour,
                          pickedTime.minute,
                        );
                      });
                    },
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: kBrand,
                      minimumSize: const Size.fromHeight(48),
                      shape: const StadiumBorder(),
                    ),
                    onPressed: () {
                      if (titleCtrl.text.trim().length < 4) {
                        toast(context, 'Enter a short event title');
                        return;
                      }
                      if (cityCtrl.text.trim().length < 2) {
                        toast(context, 'Enter a city');
                        return;
                      }
                      Navigator.pop(ctx, true);
                    },
                    child: Text(existing == null ? 'Publish Event' : 'Save Changes'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    try {
      if (created == true) {
        final desc = descCtrl.text.trim().isEmpty
            ? 'Open meetup for adults in ${cityCtrl.text.trim()}'
            : descCtrl.text;
        if (existing == null) {
          await Backend.createEvent(
            host: widget.me,
            title: titleCtrl.text,
            category: category,
            city: cityCtrl.text,
            description: desc,
            dateTime: date,
          );
        } else {
          await Backend.updateEvent(
            eventId: existing.id,
            title: titleCtrl.text,
            category: category,
            city: cityCtrl.text,
            description: desc,
            dateTime: date,
          );
        }
        await _load();
        if (mounted) {
          toast(context, existing == null ? 'Event published' : 'Event updated');
        }
      }
    } catch (err) {
      if (mounted) toast(context, Backend.friendlyError(err));
    } finally {
      titleCtrl.dispose();
      cityCtrl.dispose();
      descCtrl.dispose();
    }
  }

  Future<void> _deleteEvent(HookinEvent e) async {
    final ok = await confirmDialog(
      context,
      title: 'Delete event?',
      body: 'This permanently removes the event for everyone.',
      confirmText: 'Delete event',
      danger: true,
    );
    if (!ok) return;
    try {
      await Backend.deleteEvent(e.id);
      await _load();
      if (mounted) toast(context, 'Event deleted');
    } catch (err) {
      if (mounted) toast(context, Backend.friendlyError(err));
    }
  }

  Future<void> _cancelEvent(HookinEvent e) async {
    final ok = await confirmDialog(
      context,
      title: 'Cancel event?',
      body: 'Attendees will no longer be able to RSVP.',
      confirmText: 'Cancel event',
      danger: true,
    );
    if (!ok) return;
    try {
      await Backend.cancelEvent(e.id);
      await _load();
      if (mounted) toast(context, 'Event cancelled');
    } catch (err) {
      if (mounted) toast(context, Backend.friendlyError(err));
    }
  }

  Future<void> _reportEvent(HookinEvent e) async {
    final reason = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.white,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Report event',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            ),
            for (final r in reportReasons)
              ListTile(title: Text(r), onTap: () => Navigator.pop(ctx, r)),
          ],
        ),
      ),
    );
    if (reason == null) return;
    try {
      await Backend.reportEvent(e.id, reason);
      if (mounted) toast(context, 'Event reported');
    } catch (err) {
      if (mounted) toast(context, Backend.friendlyError(err));
    }
  }

  String _formatDate(DateTime d) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec'
    ];
    final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
    final m = d.minute.toString().padLeft(2, '0');
    final ampm = d.hour >= 12 ? 'PM' : 'AM';
    return '${d.day} ${months[d.month - 1]} · $h:$m $ampm';
  }

  Widget _eventCard(HookinEvent e) {
    final myId = Backend.uid;
    final going = e.attendees.contains(myId);
    final working = _busy.contains(e.id);

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: kLine),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (e.imageUrl != null)
            ClipRRect(
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(17)),
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: NetImage(url: e.imageUrl),
              ),
            ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: kBrandSoft,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        e.category,
                        style: const TextStyle(
                          color: kBrand,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const Spacer(),
                    Text(
                      e.cancelled ? 'Cancelled' : _formatDate(e.dateTime),
                      style: TextStyle(
                        color: e.cancelled ? Colors.red : kMuted,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    PopupMenuButton<String>(
                      icon: const Icon(Icons.more_horiz,
                          size: 18, color: kMuted),
                      onSelected: (v) {
                        if (v == 'edit') _openCreateEvent(e);
                        if (v == 'delete') _deleteEvent(e);
                        if (v == 'cancel') _cancelEvent(e);
                        if (v == 'report') _reportEvent(e);
                      },
                      itemBuilder: (_) => [
                        if (e.hostId == myId && !e.cancelled)
                          const PopupMenuItem(
                              value: 'edit', child: Text('Edit event')),
                        if (e.hostId == myId && !e.cancelled)
                          const PopupMenuItem(
                              value: 'cancel', child: Text('Cancel event')),
                        if (e.hostId == myId)
                          const PopupMenuItem(
                              value: 'delete', child: Text('Delete event')),
                        const PopupMenuItem(
                            value: 'report', child: Text('Report event')),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  e.title,
                  style: displayStyle(size: 20, height: 1.2),
                ),
                const SizedBox(height: 6),
                Text(
                  e.description,
                  style: const TextStyle(
                      color: kMuted, fontSize: 13.5, height: 1.35),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    const Icon(Icons.location_on_outlined,
                        size: 15, color: kMuted),
                    const SizedBox(width: 4),
                    Text(
                      '${e.city} · Hosted by ${e.hostName}',
                      style: const TextStyle(
                          color: kMuted,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Text(
                      '${e.attendees.length}/${e.maxAttendees} going',
                      style: const TextStyle(
                        color: kInk,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const Spacer(),
                    if (e.cancelled)
                      const Text(
                        'Cancelled',
                        style: TextStyle(
                            color: Colors.red,
                            fontSize: 13,
                            fontWeight: FontWeight.w600),
                      )
                    else
                      going
                          ? OutlinedButton(
                              onPressed:
                                  working ? null : () => _toggleRsvp(e),
                              child: const Text('Going'),
                            )
                          : FilledButton(
                              onPressed:
                                  working ? null : () => _toggleRsvp(e),
                              child: const Text('RSVP'),
                            ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final myId = Backend.uid;
    final filtered = (items ?? []).where((e) {
      if (myEventsOnly && !e.attendees.contains(myId) && e.hostId != myId) {
        return false;
      }
      if (selectedCat != 'All' && e.category != selectedCat) return false;
      return true;
    }).toList();

    return Column(
      children: [
        screenTitle(
          'Events',
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ChoiceChip(
                label: const Text('My Events'),
                selected: myEventsOnly,
                showCheckmark: false,
                visualDensity: VisualDensity.compact,
                selectedColor: kInk,
                backgroundColor: Colors.white,
                side: BorderSide(color: myEventsOnly ? kInk : kLine),
                shape: const StadiumBorder(),
                labelStyle: TextStyle(
                  color: myEventsOnly ? Colors.white : kInk,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
                onSelected: (v) => setState(() => myEventsOnly = v),
              ),
              const SizedBox(width: 4),
              IconButton(
                icon: const Icon(Icons.add_circle_outline_rounded),
                tooltip: 'Host event',
                onPressed: _openCreateEvent,
              ),
            ],
          ),
        ),
        SizedBox(
          height: 38,
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            scrollDirection: Axis.horizontal,
            itemCount: _categories.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (_, i) {
              final c = _categories[i];
              final sel = selectedCat == c;
              return ChoiceChip(
                label: Text(c),
                selected: sel,
                showCheckmark: false,
                visualDensity: VisualDensity.compact,
                selectedColor: kBrand,
                backgroundColor: Colors.white,
                side: BorderSide(color: sel ? kBrand : kLine),
                shape: const StadiumBorder(),
                labelStyle: TextStyle(
                  color: sel ? Colors.white : kInk,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
                onSelected: (_) => setState(() => selectedCat = c),
              );
            },
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: error != null && items == null
              ? EmptyState(
                  icon: Icons.wifi_off,
                  title: 'Could not load events',
                  body: error!,
                  cta: 'Try again',
                  onCta: _load,
                )
              : items == null
                  ? const Center(child: CircularProgressIndicator())
                  : filtered.isEmpty
                  ? EmptyState(
                      icon: Icons.event_outlined,
                      title: myEventsOnly
                          ? 'No RSVPs yet'
                          : 'No events in this category',
                      body: myEventsOnly
                          ? 'RSVP to a meetup in Explore to see it here.'
                          : 'Try another category or host your own meetup.',
                      cta: myEventsOnly ? 'Explore events' : 'Host a meetup',
                      onCta: myEventsOnly
                          ? () => setState(() => myEventsOnly = false)
                          : _openCreateEvent,
                    )
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                        itemCount: filtered.length,
                        itemBuilder: (_, i) => _eventCard(filtered[i]),
                      ),
                    ),
        ),
      ],
    );
  }
}
