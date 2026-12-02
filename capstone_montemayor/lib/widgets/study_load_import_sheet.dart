import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../models/class_session.dart';
import '../services/local_schedule_service.dart';
import '../services/study_load_ai_service.dart';
import '../theme/subject_colors.dart';

class StudyLoadImportSheet extends StatefulWidget {
  final LocalScheduleService storageService;
  final StudyLoadAiService aiService;
  final bool hasPersonalSchedule;
  final Future<void> Function(List<ClassSession> classes) onScheduleImported;
  final Future<void> Function()? onResetToDefault;

  const StudyLoadImportSheet({
    super.key,
    required this.storageService,
    required this.aiService,
    required this.hasPersonalSchedule,
    required this.onScheduleImported,
    this.onResetToDefault,
  });

  static Future<void> show(
    BuildContext context, {
    required LocalScheduleService storageService,
    required StudyLoadAiService aiService,
    required bool hasPersonalSchedule,
    required Future<void> Function(List<ClassSession> classes) onScheduleImported,
    Future<void> Function()? onResetToDefault,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: AppPalette.bgDark,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (_) => StudyLoadImportSheet(
        storageService: storageService,
        aiService: aiService,
        hasPersonalSchedule: hasPersonalSchedule,
        onScheduleImported: onScheduleImported,
        onResetToDefault: onResetToDefault,
      ),
    );
  }

  @override
  State<StudyLoadImportSheet> createState() => _StudyLoadImportSheetState();
}

class _StudyLoadImportSheetState extends State<StudyLoadImportSheet> {
  final TextEditingController _apiKeyController = TextEditingController();
  final ImagePicker _picker = ImagePicker();

  bool _loadingKey = true;
  bool _scanning = false;
  bool _showKeyInput = false;
  String? _error;
  List<ClassSession>? _previewSessions;

  @override
  void initState() {
    super.initState();
    _loadApiKey();
  }

  @override
  void dispose() {
    _apiKeyController.dispose();
    super.dispose();
  }

  Future<void> _loadApiKey() async {
    final key = await widget.storageService.loadApiKey();
    if (!mounted) return;
    _apiKeyController.text = key;
    setState(() {
      _loadingKey = false;
      _showKeyInput = key.isEmpty;
    });
  }

  Future<void> _pickAndScan(ImageSource source) async {
    final key = _apiKeyController.text.trim();
    if (key.isEmpty) {
      setState(() {
        _showKeyInput = true;
        _error = 'Enter your Gemini API key from Google AI Studio first.';
      });
      return;
    }

    await widget.storageService.saveApiKey(key);

    try {
      final XFile? file = await _picker.pickImage(
        source: source,
        imageQuality: 90,
        maxWidth: 2048,
      );
      if (file == null) return;

      if (!mounted) return;
      setState(() {
        _scanning = true;
        _error = null;
      });

      final bytes = await file.readAsBytes();
      final mimeType = StudyLoadAiService.inferMimeType(file.name);
      final sessions = await widget.aiService.extractScheduleFromImage(
        imageBytes: bytes,
        mimeType: mimeType,
        apiKey: key,
      );

      if (!mounted) return;
      setState(() {
        _previewSessions = sessions;
        _scanning = false;
      });
    } on StudyLoadAiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _scanning = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not read image: $e';
        _scanning = false;
      });
    }
  }

  Future<void> _confirmSave() async {
    final sessions = _previewSessions;
    if (sessions == null || sessions.isEmpty) return;
    await widget.onScheduleImported(sessions);
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: bottomInset),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: AppPalette.electricBlue.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.auto_awesome_rounded,
                      size: 20,
                      color: AppPalette.electricBlue,
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'AI Study Load Scanner',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: AppPalette.inkWhite,
                          ),
                        ),
                        Text(
                          'Scan any study load photo or screenshot',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: AppPalette.inkMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (!_loadingKey)
                    IconButton(
                      tooltip: 'API Key Settings',
                      onPressed: () =>
                          setState(() => _showKeyInput = !_showKeyInput),
                      icon: const Icon(
                        Icons.key_rounded,
                        size: 20,
                        color: AppPalette.inkMuted,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              if (_showKeyInput) ...[
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppPalette.cardDark,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: AppPalette.borderSubtle),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Gemini API Key',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: AppPalette.inkWhite,
                        ),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Get a free key at aistudio.google.com and paste it below. Stored only on this device.',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: AppPalette.inkMuted,
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _apiKeyController,
                        obscureText: true,
                        style: const TextStyle(
                          color: AppPalette.inkWhite,
                          fontSize: 13.5,
                        ),
                        decoration: InputDecoration(
                          hintText: 'AIza...',
                          hintStyle: const TextStyle(color: AppPalette.inkMuted),
                          filled: true,
                          fillColor: AppPalette.bgDark,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide:
                                const BorderSide(color: AppPalette.borderSubtle),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide:
                                const BorderSide(color: AppPalette.borderSubtle),
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                        ),
                        onSubmitted: (v) =>
                            widget.storageService.saveApiKey(v),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],
              if (_error != null) ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppPalette.flameOrange.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: AppPalette.flameOrange.withValues(alpha: 0.5),
                    ),
                  ),
                  child: Text(
                    _error!,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: AppPalette.inkWhite,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              if (_scanning)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 28),
                  decoration: BoxDecoration(
                    color: AppPalette.cardDark,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: AppPalette.borderSubtle),
                  ),
                  child: const Column(
                    children: [
                      CircularProgressIndicator(color: AppPalette.electricBlue),
                      SizedBox(height: 14),
                      Text(
                        'Reading study load with Gemini AI...',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: AppPalette.inkWhite,
                        ),
                      ),
                    ],
                  ),
                )
              else if (_previewSessions != null) ...[
                Text(
                  'Detected ${_previewSessions!.length} class sessions',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: AppPalette.emeraldGreen,
                  ),
                ),
                const SizedBox(height: 8),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 260),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: _previewSessions!.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (_, index) {
                      final s = _previewSessions![index];
                      return Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: AppPalette.cardDark,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: AppPalette.borderSubtle),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${s.courseCode} · ${s.courseTitle}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w700,
                                      color: AppPalette.inkWhite,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${s.dayOfWeek} · ${s.formattedTime} · ${s.room}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: AppPalette.inkMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              icon: const Icon(
                                Icons.delete_outline_rounded,
                                size: 18,
                                color: AppPalette.inkMuted,
                              ),
                              onPressed: () {
                                setState(() {
                                  _previewSessions!.removeAt(index);
                                  if (_previewSessions!.isEmpty) {
                                    _previewSessions = null;
                                  }
                                });
                              },
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () =>
                            setState(() => _previewSessions = null),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppPalette.inkWhite,
                          side: const BorderSide(color: AppPalette.borderSubtle),
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        child: const Text('Rescan'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: FilledButton.icon(
                        onPressed: _confirmSave,
                        icon: const Icon(Icons.check_rounded, size: 18),
                        label: const Text('Save to My Schedule'),
                        style: FilledButton.styleFrom(
                          backgroundColor: AppPalette.electricBlue,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ] else ...[
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: _loadingKey
                            ? null
                            : () => _pickAndScan(ImageSource.gallery),
                        icon: const Icon(Icons.photo_library_rounded, size: 18),
                        label: const Text('Gallery'),
                        style: FilledButton.styleFrom(
                          backgroundColor: AppPalette.electricBlue,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _loadingKey
                            ? null
                            : () => _pickAndScan(ImageSource.camera),
                        icon: const Icon(Icons.camera_alt_rounded, size: 18),
                        label: const Text('Camera'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppPalette.inkWhite,
                          side: const BorderSide(color: AppPalette.borderSubtle),
                          backgroundColor: AppPalette.cardDark,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                if (widget.hasPersonalSchedule &&
                    widget.onResetToDefault != null) ...[
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: TextButton.icon(
                      onPressed: () async {
                        await widget.onResetToDefault!();
                        if (!context.mounted) return;
                        Navigator.of(context).pop();
                      },
                      icon: const Icon(Icons.restore_rounded, size: 17),
                      label: const Text('Reset to Default Section Schedule'),
                      style: TextButton.styleFrom(
                        foregroundColor: AppPalette.inkMuted,
                      ),
                    ),
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}
