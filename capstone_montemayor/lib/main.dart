import 'dart:async';
import 'dart:convert';
import 'package:device_frame/device_frame.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'data/dummy_data.dart';
import 'models/class_session.dart';
import 'screens/today_screen.dart';
import 'screens/weekly_screen.dart';
import 'services/local_schedule_service.dart';
import 'services/notification_service.dart';
import 'services/study_load_ai_service.dart';
import 'services/study_load_import_service.dart';
import 'theme/subject_colors.dart';
import 'widgets/study_load_import_sheet.dart';

const String kFirebaseDbHost =
    'capstone-montemayor-default-rtdb.asia-southeast1.firebasedatabase.app';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await NotificationService.instance.init();
  unawaited(
    NotificationService.instance.scheduleWeeklyClassReminders(kDummySchedule),
  );

  // Show the iPhone 15 Pro frame on Web/Desktop, or launch full-screen on mobile
  final bool usePhoneFrame = kIsWeb ||
      defaultTargetPlatform == TargetPlatform.windows ||
      defaultTargetPlatform == TargetPlatform.macOS ||
      defaultTargetPlatform == TargetPlatform.linux;

  runApp(usePhoneFrame ? const PhonePreview() : const TimetableApp());
}

class PhonePreview extends StatelessWidget {
  const PhonePreview({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '$kSectionName Timetable Preview',
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        backgroundColor: const Color.fromARGB(255, 29, 30, 31),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: DeviceFrame(
              device: Devices.ios.iPhone15Pro,
              isFrameVisible: true,
              orientation: Orientation.portrait,
              screen: const TimetableApp(),
            ),
          ),
        ),
      ),
    );
  }
}

class TimetableApp extends StatelessWidget {
  final List<ClassSession>? initialClasses;
  final http.Client? httpClient;
  final bool enableNotifications;

  const TimetableApp({
    super.key,
    this.initialClasses,
    this.httpClient,
    this.enableNotifications = true,
  });

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '$kSectionName Timetable',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorSchemeSeed: AppPalette.electricBlue,
        scaffoldBackgroundColor: AppPalette.bgDark,
      ),
      home: HomeShell(
        initialClasses: initialClasses,
        httpClient: httpClient,
        enableNotifications: enableNotifications,
      ),
    );
  }
}

class HomeShell extends StatefulWidget {
  final List<ClassSession>? initialClasses;
  final http.Client? httpClient;
  final bool enableNotifications;

  const HomeShell({
    super.key,
    this.initialClasses,
    this.httpClient,
    this.enableNotifications = true,
  });

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  static const Duration _requestTimeout = Duration(seconds: 8);

  late final http.Client _client;
  late final bool _ownsClient;
  final LocalScheduleService _storageService = LocalScheduleService();

  int _selectedIndex = 0;
  List<ClassSession> _classes = [];
  bool _isLoading = true;
  bool _isOffline = false;
  bool _isPersonalSchedule = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _ownsClient = widget.httpClient == null;
    _client = widget.httpClient ?? http.Client();

    if (widget.initialClasses != null) {
      _classes = List<ClassSession>.from(widget.initialClasses!);
      _isLoading = false;
      _isOffline = false;
    } else if (widget.httpClient != null) {
      _loadClasses();
    } else {
      _loadInitialSchedule();
    }
  }

  Future<void> _loadInitialSchedule() async {
    final saved = await _storageService.loadSchedule();
    if (!mounted) return;
    if (saved != null && saved.isNotEmpty) {
      setState(() {
        _classes = saved;
        _isLoading = false;
        _isOffline = false;
        _isPersonalSchedule = true;
        _error = null;
      });
      if (widget.enableNotifications) {
        await NotificationService.instance.scheduleWeeklyClassReminders(saved);
      }
      return;
    }
    await _loadClasses();
  }

  Future<void> _openStudyLoadScanner() async {
    await StudyLoadImportSheet.show(
      context,
      storageService: _storageService,
      importService: StudyLoadImportService(
        aiService: StudyLoadAiService(httpClient: widget.httpClient),
      ),
      hasPersonalSchedule: _isPersonalSchedule,
      onScheduleImported: (imported) async {
        await _storageService.saveSchedule(imported);
        if (!mounted) return;
        setState(() {
          _classes = imported;
          _isPersonalSchedule = true;
          _isOffline = false;
          _error = null;
        });
        if (widget.enableNotifications) {
          await NotificationService.instance
              .scheduleWeeklyClassReminders(imported);
        }
        _showSyncSnackBar(
          'Saved ${imported.length} classes & updated 10-min reminders.',
        );
      },
      onResetToDefault: () async {
        await _storageService.clearSchedule();
        if (!mounted) return;
        setState(() => _isPersonalSchedule = false);
        await _loadClasses();
      },
    );
  }

  @override
  void dispose() {
    if (_ownsClient) {
      _client.close();
    }
    super.dispose();
  }

  Future<void> _loadClasses({bool isRefresh = false}) async {
    if (!isRefresh && mounted) {
      setState(() {
        _isLoading = true;
        _error = null;
      });
    }

    final url = Uri.https(kFirebaseDbHost, 'schedule.json');

    try {
      final response = await _client.get(url).timeout(_requestTimeout);

      if (!mounted) return;

      if (response.statusCode >= 400) {
        if (isRefresh && _classes.isNotEmpty) {
          _showSyncSnackBar(
            'Unable to reach server (HTTP ${response.statusCode}).',
          );
          return;
        }
        setState(() {
          _error = 'Failed to fetch schedule. Please try again later.';
          _isLoading = false;
        });
        return;
      }

      final trimmedBody = response.body.trim();
      // Firebase returns 'null' when the node is empty
      if (trimmedBody.isEmpty || trimmedBody == 'null') {
        await _seedScheduleToFirebase();
        return;
      }

      final dynamic decoded = json.decode(trimmedBody);
      final List<ClassSession> loadedClasses = _parseSchedulePayload(decoded);

      if (!mounted) return;

      setState(() {
        _classes = loadedClasses;
        _isLoading = false;
        _isOffline = false;
        _error = null;
      });

      if (widget.enableNotifications) {
        await NotificationService.instance
            .scheduleWeeklyClassReminders(loadedClasses);
      }

      if (isRefresh && mounted) {
        _showSyncSnackBar('Schedule synced with cloud.');
      }
    } catch (_) {
      if (!mounted) return;

      if (isRefresh && _classes.isNotEmpty) {
        setState(() => _isOffline = true);
        _showSyncSnackBar('Offline — showing current schedule.');
        return;
      }

      // Fallback to local dummy data when network/timeout fails
      setState(() {
        _classes = List<ClassSession>.from(kDummySchedule);
        _isLoading = false;
        _isOffline = true;
        _error = null;
      });

      if (widget.enableNotifications) {
        await NotificationService.instance
            .scheduleWeeklyClassReminders(kDummySchedule);
      }
    }
  }

  List<ClassSession> _parseSchedulePayload(dynamic decoded) {
    final List<ClassSession> loadedClasses = [];

    if (decoded is Map<String, dynamic>) {
      for (final entry in decoded.entries) {
        final value = entry.value;
        if (value is Map<String, dynamic>) {
          loadedClasses.add(ClassSession.fromMap(entry.key, value));
        } else if (value is Map) {
          loadedClasses.add(
            ClassSession.fromMap(
              entry.key,
              Map<String, dynamic>.from(value),
            ),
          );
        }
      }
      return loadedClasses;
    }

    if (decoded is List) {
      for (var i = 0; i < decoded.length; i++) {
        final value = decoded[i];
        if (value is Map<String, dynamic>) {
          loadedClasses.add(ClassSession.fromMap('$i', value));
        } else if (value is Map) {
          loadedClasses.add(
            ClassSession.fromMap('$i', Map<String, dynamic>.from(value)),
          );
        }
      }
      return loadedClasses;
    }

    throw const FormatException('Unexpected schedule JSON structure.');
  }

  Future<void> _seedScheduleToFirebase() async {
    final url = Uri.https(kFirebaseDbHost, 'schedule.json');
    final Map<String, dynamic> seedMap = {
      for (final session in kDummySchedule) session.id: session.toMap(),
    };

    final putResponse = await _client
        .put(
          url,
          headers: {'Content-Type': 'application/json'},
          body: json.encode(seedMap),
        )
        .timeout(_requestTimeout);

    if (!mounted) return;

    final seedFailed = putResponse.statusCode >= 400;
    setState(() {
      _classes = List<ClassSession>.from(kDummySchedule);
      _isLoading = false;
      _isOffline = seedFailed;
      _error = null;
    });

    if (widget.enableNotifications) {
      await NotificationService.instance
          .scheduleWeeklyClassReminders(kDummySchedule);
    }
  }

  void _useOfflineSchedule() {
    setState(() {
      _classes = List<ClassSession>.from(kDummySchedule);
      _isLoading = false;
      _isOffline = true;
      _error = null;
    });
    if (widget.enableNotifications) {
      unawaited(
        NotificationService.instance
            .scheduleWeeklyClassReminders(kDummySchedule),
      );
    }
  }

  void _showSyncSnackBar(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    Widget bodyContent;

    if (_isLoading) {
      bodyContent = const Center(
        child: CircularProgressIndicator(color: AppPalette.electricBlue),
      );
    } else if (_error != null) {
      bodyContent = Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 110),
          child: Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: AppPalette.cardDark,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: AppPalette.borderSubtle),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.cloud_off_rounded,
                  size: 44,
                  color: AppPalette.flameOrange,
                ),
                const SizedBox(height: 12),
                const Text(
                  'Unable to Load Schedule',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: AppPalette.inkWhite,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  _error!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppPalette.inkMuted,
                  ),
                ),
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () => _loadClasses(),
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: const Text('Retry'),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppPalette.electricBlue,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: _useOfflineSchedule,
                    icon: const Icon(Icons.offline_pin_outlined, size: 18),
                    label: const Text('Use Offline Schedule'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppPalette.inkWhite,
                      side: const BorderSide(color: AppPalette.borderSubtle),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    } else {
      final refreshCallback =
          !_isPersonalSchedule &&
                  (widget.initialClasses == null || widget.httpClient != null)
              ? () => _loadClasses(isRefresh: true)
              : null;

      final screens = [
        TodayScreen(
          allClasses: _classes,
          onRefresh: refreshCallback,
          onOpenScanner: _openStudyLoadScanner,
          isOffline: _isOffline,
          isPersonalSchedule: _isPersonalSchedule,
          enableNotifications: widget.enableNotifications,
        ),
        WeeklyScreen(
          allClasses: _classes,
          onRefresh: refreshCallback,
          onOpenScanner: _openStudyLoadScanner,
          isOffline: _isOffline,
          isPersonalSchedule: _isPersonalSchedule,
        ),
      ];
      bodyContent = IndexedStack(
        index: _selectedIndex,
        children: screens,
      );
    }

    return Scaffold(
      extendBody: true,
      body: bodyContent,
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(36, 0, 36, 16),
        child: Container(
          height: 66,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: AppPalette.cardDark,
            borderRadius: BorderRadius.circular(36),
            border: Border.all(color: AppPalette.borderSubtle),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.4),
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Row(
            children: [
              Expanded(
                child: _FloatingNavItem(
                  icon: Icons.home_rounded,
                  label: 'Today',
                  selected: _selectedIndex == 0,
                  onTap: () => setState(() => _selectedIndex = 0),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _FloatingNavItem(
                  icon: Icons.calendar_month_rounded,
                  label: 'Schedule',
                  selected: _selectedIndex == 1,
                  onTap: () => setState(() => _selectedIndex = 1),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FloatingNavItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _FloatingNavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        height: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color: selected ? AppPalette.electricBlue : Colors.transparent,
          borderRadius: BorderRadius.circular(28),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 21,
              color: selected
                  ? Colors.white
                  : Colors.white.withValues(alpha: 0.65),
            ),
            const SizedBox(width: 6),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: selected
                        ? Colors.white
                        : Colors.white.withValues(alpha: 0.65),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
