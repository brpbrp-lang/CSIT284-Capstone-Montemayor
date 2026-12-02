import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../data/dummy_data.dart';
import '../models/class_session.dart';
import '../models/student_type.dart';
import '../services/notification_service.dart';
import '../theme/subject_colors.dart';
import '../widgets/class_card.dart';
import '../widgets/class_details_sheet.dart';
import '../widgets/student_type_strip.dart';

enum _TodayFilter { all, ongoing, upcoming, done }

class TodayScreen extends StatefulWidget {
  final List<ClassSession> allClasses;
  final DateTime Function()? nowProvider;
  final Future<void> Function()? onRefresh;
  final VoidCallback? onOpenScanner;
  final VoidCallback? onOpenSetup;
  final VoidCallback? onAddClass;
  final StudentType? studentType;
  final bool isOffline;
  final bool isPersonalSchedule;
  final bool enableNotifications;

  const TodayScreen({
    super.key,
    required this.allClasses,
    this.nowProvider,
    this.onRefresh,
    this.onOpenScanner,
    this.onOpenSetup,
    this.onAddClass,
    this.studentType,
    this.isOffline = false,
    this.isPersonalSchedule = false,
    this.enableNotifications = true,
  });

  @override
  State<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends State<TodayScreen> with WidgetsBindingObserver {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';
  _TodayFilter _filter = _TodayFilter.all;
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refreshTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _showRemindersSheet(DateTime now) async {
    final nextReminder = NotificationService.getNextUpcomingReminder(
      widget.allClasses,
      now: now,
    );
    final permStatus = widget.enableNotifications
        ? await NotificationService.instance.getPermissionStatus()
        : const NotificationPermissionStatus(
            supported: false,
            notificationsEnabled: false,
            exactAlarmsEnabled: false,
          );

    if (!mounted) return;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: AppPalette.bgDark,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetContext) {
        final nextText = nextReminder == null
            ? 'No upcoming classes found in schedule.'
            : '${nextReminder.session.courseCode} · ${DateFormat('EEE, h:mm a').format(nextReminder.reminderTime)} (10 min before)';

        final String notifStatusText;
        if (!widget.enableNotifications || !permStatus.supported) {
          notifStatusText = 'Local push reminders run on Android & iOS builds (10 min before class).';
        } else if (!permStatus.notificationsEnabled) {
          notifStatusText =
              'Notification permission is disabled in device settings.';
        } else if (permStatus.exactAlarmsEnabled) {
          notifStatusText =
              'Active with exact alarm timing (10 min before each class).';
        } else {
          notifStatusText = 'Active (standard battery-optimized timing). Enable exact alarms for precise alerts.';
        }

        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Reminders & Sync',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: AppPalette.inkWhite,
                  ),
                ),
                const SizedBox(height: 14),
                _SheetInfoCard(
                  icon: Icons.notifications_active_outlined,
                  iconColor: AppPalette.electricBlue,
                  title: 'Next 10-Minute Alert',
                  subtitle: nextText,
                ),
                const SizedBox(height: 10),
                _SheetInfoCard(
                  icon: permStatus.notificationsEnabled
                      ? Icons.verified_outlined
                      : Icons.info_outline_rounded,
                  iconColor: permStatus.notificationsEnabled
                      ? AppPalette.emeraldGreen
                      : AppPalette.vibrantYellow,
                  title: 'Notification Status',
                  subtitle: notifStatusText,
                ),
                const SizedBox(height: 10),
                _SheetInfoCard(
                  icon: widget.isOffline
                      ? Icons.cloud_off_rounded
                      : Icons.cloud_done_rounded,
                  iconColor: widget.isOffline
                      ? AppPalette.flameOrange
                      : AppPalette.emeraldGreen,
                  title: 'Schedule Source',
                  subtitle: widget.isOffline
                      ? 'Showing built-in offline schedule for $kSectionName.'
                      : 'Synced with Firebase Realtime Database ($kSectionName).',
                ),
                if (widget.enableNotifications &&
                    permStatus.supported &&
                    !permStatus.exactAlarmsEnabled) ...[
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        await NotificationService.instance
                            .requestExactAlarmsPermission();
                        if (sheetContext.mounted) {
                          Navigator.of(sheetContext).pop();
                        }
                      },
                      icon: const Icon(Icons.alarm_add_rounded, size: 18),
                      label: const Text('Allow Exact Class Alarms'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppPalette.inkWhite,
                        side: const BorderSide(color: AppPalette.borderSubtle),
                        backgroundColor: AppPalette.cardDark,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                    ),
                  ),
                ],
                if (widget.onRefresh != null) ...[
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: () async {
                        Navigator.of(sheetContext).pop();
                        await widget.onRefresh!();
                      },
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      label: const Text('Refresh Schedule from Cloud'),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppPalette.electricBlue,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final now = (widget.nowProvider ?? DateTime.now)();
    final todayName = DateFormat('EEEE').format(now);
    final dateSubtitle = DateFormat('MMM d, y').format(now);
    final currentMinutes = now.hour * 60 + now.minute;

    final todaysClasses =
        widget.allClasses
            .where(
              (c) =>
                  c.dayOfWeek.trim().toLowerCase() == todayName.toLowerCase(),
            )
            .toList()
          ..sort((a, b) => a.startTotalMinutes.compareTo(b.startTotalMinutes));

    int doneCount = 0;
    int totalMins = 0;
    int doneMins = 0;
    ClassSession? focusSession;
    bool focusIsOngoing = false;

    for (final c in todaysClasses) {
      final dur = c.durationMinutes;
      totalMins += dur;

      if (currentMinutes >= c.endTotalMinutes) {
        doneCount++;
        doneMins += dur;
      } else if (currentMinutes >= c.startTotalMinutes) {
        focusSession ??= c;
        focusIsOngoing = true;
        doneMins += (currentMinutes - c.startTotalMinutes).clamp(0, dur);
      } else {
        focusSession ??= c;
      }
    }

    final advisoryClasses = todaysClasses
        .where((c) => c.hasStatusNote)
        .toList();

    final filteredClasses = todaysClasses.where((session) {
      final isOngoing =
          currentMinutes >= session.startTotalMinutes &&
          currentMinutes < session.endTotalMinutes;
      final isDone = currentMinutes >= session.endTotalMinutes;
      final isUpcoming = !isOngoing && !isDone;

      final matchesFilter = switch (_filter) {
        _TodayFilter.all => true,
        _TodayFilter.ongoing => isOngoing,
        _TodayFilter.upcoming => isUpcoming,
        _TodayFilter.done => isDone,
      };

      if (!matchesFilter) return false;
      if (_query.isEmpty) return true;

      final q = _query.toLowerCase();
      return session.courseCode.toLowerCase().contains(q) ||
          session.courseTitle.toLowerCase().contains(q) ||
          session.room.toLowerCase().contains(q);
    }).toList();

    final listView = ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 110),
      children: [
        // Header: Section badge + Today date + AI Scan + Reminder bell
        Row(
          children: [
            Flexible(
              flex: 0,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: AppPalette.cardDark,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppPalette.borderSubtle),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.school_rounded,
                      size: 15,
                      color: AppPalette.electricBlue,
                    ),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        widget.isPersonalSchedule
                            ? 'My Schedule'
                            : kSectionName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: AppPalette.inkWhite,
                        ),
                      ),
                    ),
                    if (widget.isOffline) ...[
                      const SizedBox(width: 5),
                      const Icon(
                        Icons.cloud_off_rounded,
                        size: 13,
                        color: AppPalette.flameOrange,
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                '$todayName · $dateSubtitle',
                textAlign: TextAlign.right,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppPalette.inkMuted,
                ),
              ),
            ),
            const SizedBox(width: 8),
            if (widget.onOpenScanner != null) ...[
              InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: widget.onOpenScanner,
                child: Tooltip(
                  message: 'Scan Study Load with AI',
                  child: Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: AppPalette.cardDark,
                      shape: BoxShape.circle,
                      border: Border.all(color: AppPalette.borderSubtle),
                    ),
                    child: const Icon(
                      Icons.auto_awesome_rounded,
                      size: 18,
                      color: AppPalette.electricBlue,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
            ],
            InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: () => _showRemindersSheet(now),
              child: Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: AppPalette.cardDark,
                  shape: BoxShape.circle,
                  border: Border.all(color: AppPalette.borderSubtle),
                ),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    const Icon(
                      Icons.notifications_none_rounded,
                      size: 20,
                      color: AppPalette.inkWhite,
                    ),
                    Positioned(
                      top: 8,
                      right: 9,
                      child: Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: widget.isOffline
                              ? AppPalette.vibrantYellow
                              : AppPalette.flameOrange,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        if (widget.studentType != null) ...[
          const SizedBox(height: 10),
          StudentTypeStrip(
            type: widget.studentType!,
            onEditSetup: widget.onOpenSetup,
            onAddClass: widget.onAddClass,
          ),
        ],
        const SizedBox(height: 16),

        // 2-Column Bento Widget Row (Yellow Focus Widget + Dark Concentric Goal Widget)
        LayoutBuilder(
          builder: (context, rowConstraints) {
            final cardWidth = (rowConstraints.maxWidth - 12) / 2;
            final isCompactCard = cardWidth < 146;

            return IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: _FocusBentoCard(
                      session: focusSession,
                      isOngoing: focusIsOngoing,
                      hasAnyClassToday: todaysClasses.isNotEmpty,
                      currentMinutes: currentMinutes,
                      nowProvider: widget.nowProvider,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _DailyProgressBentoCard(
                      doneCount: doneCount,
                      totalCount: todaysClasses.length,
                      doneMinutes: doneMins,
                      totalMinutes: totalMins,
                      isCompact: isCompactCard,
                    ),
                  ),
                ],
              ),
            );
          },
        ),
        const SizedBox(height: 16),

        if (advisoryClasses.isNotEmpty) ...[
          for (final adv in advisoryClasses) ...[
            Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: () => ClassDetailsSheet.show(
                  context,
                  adv,
                  nowProvider: widget.nowProvider,
                ),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 11,
                  ),
                  decoration: BoxDecoration(
                    color: AppPalette.flameOrange.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: AppPalette.flameOrange.withValues(alpha: 0.45),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.campaign_rounded,
                        size: 18,
                        color: AppPalette.flameOrange,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          '${adv.courseCode}: ${adv.statusNote!.trim()}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: AppPalette.inkWhite,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      const Icon(
                        Icons.chevron_right_rounded,
                        size: 18,
                        color: AppPalette.inkMuted,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],
        ],

        // Dark Search Bar
        Container(
          decoration: BoxDecoration(
            color: AppPalette.cardDark,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppPalette.borderSubtle),
          ),
          child: TextField(
            controller: _searchController,
            style: const TextStyle(color: AppPalette.inkWhite, fontSize: 14),
            onChanged: (value) => setState(() => _query = value.trim()),
            decoration: InputDecoration(
              hintText: 'Search courses or rooms...',
              hintStyle: const TextStyle(
                fontSize: 13.5,
                color: AppPalette.inkMuted,
              ),
              prefixIcon: const Icon(
                Icons.search_rounded,
                color: AppPalette.inkMuted,
              ),
              suffixIcon: _query.isNotEmpty
                  ? IconButton(
                      icon: const Icon(
                        Icons.close_rounded,
                        size: 18,
                        color: AppPalette.inkMuted,
                      ),
                      onPressed: () {
                        _searchController.clear();
                        setState(() => _query = '');
                      },
                    )
                  : null,
              border: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 13,
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),

        // Filter Chips
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _FilterPill(
                label: 'All',
                selected: _filter == _TodayFilter.all,
                onTap: () => setState(() => _filter = _TodayFilter.all),
              ),
              const SizedBox(width: 8),
              _FilterPill(
                label: 'Ongoing',
                selected: _filter == _TodayFilter.ongoing,
                onTap: () => setState(() => _filter = _TodayFilter.ongoing),
              ),
              const SizedBox(width: 8),
              _FilterPill(
                label: 'Upcoming',
                selected: _filter == _TodayFilter.upcoming,
                onTap: () => setState(() => _filter = _TodayFilter.upcoming),
              ),
              const SizedBox(width: 8),
              _FilterPill(
                label: 'Done',
                selected: _filter == _TodayFilter.done,
                onTap: () => setState(() => _filter = _TodayFilter.done),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Class Cards
        if (todaysClasses.isEmpty)
          const _EmptyBentoCard(
            icon: Icons.bedtime_rounded,
            title: 'No classes today',
            subtitle: 'Check the Schedule tab for the rest of the week.',
          )
        else if (filteredClasses.isEmpty)
          const _EmptyBentoCard(
            icon: Icons.search_off_rounded,
            title: 'No matching classes',
            subtitle: 'Try clearing your search or switching filters.',
          )
        else
          ...filteredClasses.map((session) {
            final isOngoing =
                currentMinutes >= session.startTotalMinutes &&
                currentMinutes < session.endTotalMinutes;
            final isDone = currentMinutes >= session.endTotalMinutes;

            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: ClassCard(
                session: session,
                isOngoing: isOngoing,
                isDone: isDone,
                nowProvider: widget.nowProvider,
              ),
            );
          }),
      ],
    );

    return Container(
      color: AppPalette.bgDark,
      child: SafeArea(
        bottom: false,
        child: widget.onRefresh != null
            ? RefreshIndicator(
                onRefresh: widget.onRefresh!,
                color: AppPalette.electricBlue,
                backgroundColor: AppPalette.cardDark,
                child: listView,
              )
            : listView,
      ),
    );
  }
}

class _SheetInfoCard extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;

  const _SheetInfoCard({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppPalette.cardDark,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppPalette.borderSubtle),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 18, color: iconColor),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppPalette.inkMuted,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: AppPalette.inkWhite,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FocusBentoCard extends StatelessWidget {
  final ClassSession? session;
  final bool isOngoing;
  final bool hasAnyClassToday;
  final int currentMinutes;
  final DateTime Function()? nowProvider;

  const _FocusBentoCard({
    required this.session,
    required this.isOngoing,
    required this.hasAnyClassToday,
    required this.currentMinutes,
    this.nowProvider,
  });

  @override
  Widget build(BuildContext context) {
    if (session == null) {
      return Container(
        constraints: const BoxConstraints(minHeight: 164),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppPalette.cardDark,
          borderRadius: BorderRadius.circular(26),
          border: Border.all(color: AppPalette.borderSubtle),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                hasAnyClassToday ? 'Done' : 'Free',
                style: TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.w900,
                  color: hasAnyClassToday
                      ? AppPalette.emeraldGreen
                      : AppPalette.electricBlue,
                  height: 1.0,
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              hasAnyClassToday ? 'All classes clear' : 'No classes today',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppPalette.inkMuted,
              ),
            ),
            const Spacer(),
            Align(
              alignment: Alignment.bottomRight,
              child: Icon(
                hasAnyClassToday
                    ? Icons.check_circle_rounded
                    : Icons.weekend_rounded,
                size: 40,
                color: hasAnyClassToday
                    ? AppPalette.emeraldGreen
                    : AppPalette.electricBlue,
              ),
            ),
          ],
        ),
      );
    }

    final s = session!;
    final diffMinutes =
        (isOngoing
                ? s.endTotalMinutes - currentMinutes
                : s.startTotalMinutes - currentMinutes)
            .clamp(0, 1440);

    final String bigMetric;
    if (diffMinutes >= 60) {
      final h = diffMinutes ~/ 60;
      final m = diffMinutes % 60;
      bigMetric = m == 0 ? '${h}h' : '${h}h ${m}m';
    } else {
      bigMetric = '$diffMinutes min';
    }

    final statusLabel = isOngoing
        ? 'Remaining · ${s.courseCode}'
        : 'Starts in · ${s.courseCode}';
    final roomLabel = isOngoing ? 'Live now · ${s.room}' : 'Room ${s.room}';

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(26),
        onTap: () =>
            ClassDetailsSheet.show(context, s, nowProvider: nowProvider),
        child: Container(
          constraints: const BoxConstraints(minHeight: 164),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppPalette.vibrantYellow,
            borderRadius: BorderRadius.circular(26),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  bigMetric,
                  style: const TextStyle(
                    fontSize: 32,
                    fontWeight: FontWeight.w900,
                    color: AppPalette.inkDark,
                    height: 1.05,
                    letterSpacing: -0.8,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                statusLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: AppPalette.inkDark,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                roomLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: AppPalette.inkDark.withValues(alpha: 0.78),
                ),
              ),
              const Spacer(),
              Align(
                alignment: Alignment.bottomRight,
                child: Icon(
                  isOngoing
                      ? Icons.local_fire_department_rounded
                      : Icons.alarm_on_rounded,
                  size: 40,
                  color: AppPalette.flameOrange,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DailyProgressBentoCard extends StatelessWidget {
  final int doneCount;
  final int totalCount;
  final int doneMinutes;
  final int totalMinutes;
  final bool isCompact;

  const _DailyProgressBentoCard({
    required this.doneCount,
    required this.totalCount,
    required this.doneMinutes,
    required this.totalMinutes,
    this.isCompact = false,
  });

  @override
  Widget build(BuildContext context) {
    final classProgress = totalCount > 0
        ? (doneCount / totalCount).clamp(0.0, 1.0)
        : 0.0;
    final timeProgress = totalMinutes > 0
        ? (doneMinutes / totalMinutes).clamp(0.0, 1.0)
        : 0.0;

    final hoursText = totalMinutes > 0
        ? '${(doneMinutes / 60).toStringAsFixed(1)}/${(totalMinutes / 60).toStringAsFixed(1)}h'
        : '0.0h';
    final ringSize = isCompact ? 48.0 : 64.0;

    return Container(
      constraints: const BoxConstraints(minHeight: 164),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppPalette.cardDark,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: AppPalette.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Expanded(
                child: Text(
                  'Daily Goal',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: AppPalette.inkWhite,
                  ),
                ),
              ),
              SizedBox(width: 6),
              Icon(
                Icons.bolt_rounded,
                size: 18,
                color: AppPalette.electricBlue,
              ),
            ],
          ),
          const Spacer(),
          Row(
            children: [
              SizedBox(
                width: ringSize,
                height: ringSize,
                child: CustomPaint(
                  painter: _ConcentricRingPainter(
                    outerProgress: classProgress,
                    innerProgress: timeProgress,
                  ),
                ),
              ),
              SizedBox(width: isCompact ? 8 : 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.menu_book_rounded,
                          size: 13,
                          color: AppPalette.electricBlue,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              '$doneCount/$totalCount',
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: AppPalette.inkWhite,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        const Icon(
                          Icons.schedule_rounded,
                          size: 13,
                          color: AppPalette.inkWhite,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              hoursText,
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: AppPalette.inkMuted,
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
        ],
      ),
    );
  }
}

class _ConcentricRingPainter extends CustomPainter {
  final double outerProgress;
  final double innerProgress;

  const _ConcentricRingPainter({
    required this.outerProgress,
    required this.innerProgress,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final stroke = (size.width * 0.1).clamp(4.5, 7.0);
    final outerRadius = (size.width / 2) - stroke * 0.7;
    final innerRadius = outerRadius - stroke * 1.55;

    final trackPaint = Paint()
      ..color = AppPalette.cardElevated
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;

    canvas.drawCircle(center, outerRadius, trackPaint);
    canvas.drawCircle(center, innerRadius, trackPaint);

    if (outerProgress > 0) {
      final outerPaint = Paint()
        ..color = AppPalette.electricBlue
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: outerRadius),
        -math.pi / 2,
        2 * math.pi * outerProgress,
        false,
        outerPaint,
      );
    }

    if (innerProgress > 0) {
      final innerPaint = Paint()
        ..color = AppPalette.inkWhite
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: innerRadius),
        -math.pi / 2,
        2 * math.pi * innerProgress,
        false,
        innerPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _ConcentricRingPainter oldDelegate) {
    return oldDelegate.outerProgress != outerProgress ||
        oldDelegate.innerProgress != innerProgress;
  }
}

class _FilterPill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _FilterPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? AppPalette.electricBlue : AppPalette.cardDark,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? AppPalette.electricBlue : AppPalette.borderSubtle,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: selected ? Colors.white : AppPalette.inkMuted,
          ),
        ),
      ),
    );
  }
}

class _EmptyBentoCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;

  const _EmptyBentoCard({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: AppPalette.cardDark,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppPalette.borderSubtle),
      ),
      child: Column(
        children: [
          Icon(icon, size: 42, color: AppPalette.electricBlue),
          const SizedBox(height: 12),
          Text(
            title,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: AppPalette.inkWhite,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 13, color: AppPalette.inkMuted),
          ),
        ],
      ),
    );
  }
}
