import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../models/class_session.dart';
import '../models/student_type.dart';
import '../services/local_schedule_service.dart';
import '../services/study_load_ai_service.dart';
import '../services/study_load_import_service.dart';
import '../theme/subject_colors.dart';
import 'class_session_editor_sheet.dart';

class StudyLoadImportSheet extends StatefulWidget {
  final LocalScheduleService storageService;
  final StudyLoadImportService importService;
  final bool hasPersonalSchedule;
  final Future<void> Function(List<ClassSession> classes) onScheduleImported;
  final Future<void> Function()? onResetToDefault;

  /// When true the sheet is rendered inside another screen (first-run setup)
  /// and does not pop itself after saving.
  final bool embedded;

  /// Label for the confirm button. Defaults to "Save to My Schedule".
  final String? saveLabel;

  /// Classes to show in the preview when the sheet opens (used when editing an
  /// existing timetable).
  final List<ClassSession>? initialSessions;

  /// Current student type, when the caller wants the selector to appear.
  final StudentType? studentType;
  final ValueChanged<StudentType>? onStudentTypeChanged;

  const StudyLoadImportSheet({
    super.key,
    required this.storageService,
    required this.importService,
    required this.hasPersonalSchedule,
    required this.onScheduleImported,
    this.onResetToDefault,
    this.embedded = false,
    this.saveLabel,
    this.initialSessions,
    this.studentType,
    this.onStudentTypeChanged,
  });

  static Future<void> show(
    BuildContext context, {
    required LocalScheduleService storageService,
    required StudyLoadImportService importService,
    required bool hasPersonalSchedule,
    required Future<void> Function(List<ClassSession> classes)
    onScheduleImported,
    Future<void> Function()? onResetToDefault,
    StudentType? studentType,
    ValueChanged<StudentType>? onStudentTypeChanged,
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
        importService: importService,
        hasPersonalSchedule: hasPersonalSchedule,
        onScheduleImported: onScheduleImported,
        onResetToDefault: onResetToDefault,
        studentType: studentType,
        onStudentTypeChanged: onStudentTypeChanged,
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
  bool _busy = false;
  bool _busyUsesAi = false;
  bool _showKeyInput = false;
  bool _useAi = false;
  String _busyLabel = 'Reading study load...';
  String? _error;
  String? _warning;
  String? _engine;
  List<ClassSession>? _previewSessions;
  int _manualCounter = 0;
  late StudentType? _studentType;

  bool get _hasKey => _apiKeyController.text.trim().isNotEmpty;

  bool get _cameraSupported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  @override
  void initState() {
    super.initState();
    _studentType = widget.studentType;
    final initial = widget.initialSessions;
    if (initial != null && initial.isNotEmpty) {
      _previewSessions = List<ClassSession>.from(initial);
    }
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
      _useAi = key.isNotEmpty;
    });
  }

  Future<void> _pickAndScan(ImageSource source) async {
    if (_busy) return;
    final key = _apiKeyController.text.trim();
    if (key.isNotEmpty) {
      await widget.storageService.saveApiKey(key);
    }

    try {
      final XFile? file = await _picker.pickImage(
        source: source,
        imageQuality: 90,
        maxWidth: 2048,
      );
      if (file == null) return;

      final bytes = await file.readAsBytes();
      if (!mounted) return;

      setState(() {
        _busy = true;
        _busyUsesAi = _useAi && key.isNotEmpty;
        _error = null;
        _warning = null;
        _engine = null;
        _busyLabel = _useAi && key.isNotEmpty
            ? 'Reading with Gemini AI...'
            : 'Reading on this device...';
      });

      final result = await widget.importService.importImage(
        bytes: bytes,
        mimeType: StudyLoadAiService.inferMimeType(file.name),
        apiKey: key,
        preferAi: _useAi && key.isNotEmpty,
      );
      _applyResult(result);
    } on StudyLoadImportException catch (error) {
      _showError(error.message);
    } catch (error) {
      _showError('Could not read that image: $error');
    }
  }

  Future<void> _pickPdf() async {
    if (_busy) return;

    try {
      final picked = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: const ['pdf'],
      );
      if (picked == null) return;

      final bytes = await picked.readAsBytes();
      if (bytes.isEmpty) {
        _showError('Could not read that PDF file.');
        return;
      }

      if (!mounted) return;
      setState(() {
        _busy = true;
        _busyUsesAi = false;
        _error = null;
        _warning = null;
        _engine = null;
        _busyLabel = 'Reading PDF on this device...';
      });

      final result = await widget.importService.importPdf(bytes);
      _applyResult(result);
    } on StudyLoadImportException catch (error) {
      _showError(error.message);
    } catch (error) {
      _showError('Could not open that PDF: $error');
    }
  }

  void _applyResult(StudyLoadImportResult result) {
    if (!mounted) return;
    setState(() {
      _busy = false;
      _previewSessions = List<ClassSession>.from(result.sessions);
      _engine = result.engine;
      _warning = result.warning;
      _error = null;
    });
  }

  void _showError(String message) {
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = message;
    });
  }

  Future<void> _editSession(int index) async {
    final sessions = _previewSessions;
    if (sessions == null || index < 0 || index >= sessions.length) return;
    final updated = await ClassSessionEditorSheet.show(
      context,
      id: sessions[index].id,
      initial: sessions[index],
    );
    if (updated == null || !mounted) return;
    setState(() => _previewSessions![index] = updated);
  }

  Future<void> _addClassManually() async {
    final id =
        'manual_${DateTime.now().millisecondsSinceEpoch}_${_manualCounter++}';
    final created = await ClassSessionEditorSheet.show(context, id: id);
    if (created == null || !mounted) return;
    setState(() {
      _previewSessions = <ClassSession>[...?_previewSessions, created];
      _error = null;
    });
  }

  Future<void> _confirmSave() async {
    final sessions = _previewSessions;
    if (sessions == null || sessions.isEmpty) return;
    await widget.onScheduleImported(sessions);
    if (!mounted || widget.embedded) return;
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
              _buildHeader(),
              const SizedBox(height: 14),
              if (widget.onStudentTypeChanged != null) ...[
                _buildStudentTypeRow(),
                const SizedBox(height: 12),
              ],
              if (_showKeyInput) ...[
                _buildApiKeyCard(),
                const SizedBox(height: 12),
              ],
              _buildModeRow(),
              const SizedBox(height: 12),
              if (_error != null) ...[
                _buildBanner(
                  _error!,
                  AppPalette.flameOrange,
                  Icons.error_outline_rounded,
                ),
                const SizedBox(height: 12),
              ],
              if (_warning != null) ...[
                _buildBanner(
                  _warning!,
                  AppPalette.vibrantYellow,
                  Icons.info_outline_rounded,
                ),
                const SizedBox(height: 12),
              ],
              if (_busy)
                _buildBusy()
              else if (_previewSessions != null)
                ..._buildPreview()
              else
                ..._buildSources(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Row(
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
                'Import a PDF, photo or screenshot — works offline',
                style: TextStyle(fontSize: 12.5, color: AppPalette.inkMuted),
              ),
            ],
          ),
        ),
        if (!_loadingKey)
          IconButton(
            tooltip: 'API Key Settings',
            onPressed: () => setState(() => _showKeyInput = !_showKeyInput),
            icon: const Icon(
              Icons.key_rounded,
              size: 20,
              color: AppPalette.inkMuted,
            ),
          ),
      ],
    );
  }

  Widget _buildStudentTypeRow() {
    final current = _studentType;

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      decoration: BoxDecoration(
        color: AppPalette.cardDark,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppPalette.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.badge_outlined,
                size: 16,
                color: AppPalette.inkMuted,
              ),
              const SizedBox(width: 6),
              const Text(
                'Student type',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppPalette.inkMuted,
                ),
              ),
              const Spacer(),
              if (current != null)
                Flexible(
                  child: Text(
                    current.tagline,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: current.color,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              for (final type in StudentType.values) ...[
                Expanded(
                  child: GestureDetector(
                    onTap: () {
                      setState(() => _studentType = type);
                      widget.onStudentTypeChanged?.call(type);
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      alignment: Alignment.center,
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      decoration: BoxDecoration(
                        color: current == type
                            ? type.color.withValues(alpha: 0.16)
                            : AppPalette.cardElevated,
                        borderRadius: BorderRadius.circular(11),
                        border: Border.all(
                          color: current == type
                              ? type.color
                              : AppPalette.borderSubtle,
                        ),
                      ),
                      child: Text(
                        type.label,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: current == type
                              ? type.color
                              : AppPalette.inkWhite,
                        ),
                      ),
                    ),
                  ),
                ),
                if (type != StudentType.values.last) const SizedBox(width: 8),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildApiKeyCard() {
    return Container(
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
            'Gemini API Key (optional)',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: AppPalette.inkWhite,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Not required. PDFs and photos are read on this device. '
            'Add a key from aistudio.google.com only if you want Gemini AI. '
            'Stored only on this device.',
            style: TextStyle(fontSize: 11.5, color: AppPalette.inkMuted),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _apiKeyController,
            obscureText: true,
            style: const TextStyle(color: AppPalette.inkWhite, fontSize: 13.5),
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: 'AIza...',
              hintStyle: const TextStyle(color: AppPalette.inkMuted),
              filled: true,
              fillColor: AppPalette.bgDark,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: AppPalette.borderSubtle),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: AppPalette.borderSubtle),
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 10,
              ),
            ),
            onSubmitted: (value) async {
              await widget.storageService.saveApiKey(value);
              if (!mounted) return;
              setState(() => _useAi = value.trim().isNotEmpty);
            },
          ),
        ],
      ),
    );
  }

  Widget _buildModeRow() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppPalette.cardDark,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppPalette.borderSubtle),
      ),
      child: Row(
        children: [
          Icon(
            _useAi && _hasKey
                ? Icons.cloud_done_rounded
                : Icons.offline_bolt_rounded,
            size: 18,
            color: _useAi && _hasKey
                ? AppPalette.electricBlue
                : AppPalette.emeraldGreen,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _useAi && _hasKey
                      ? 'Gemini AI (online)'
                      : 'On-device (offline)',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: AppPalette.inkWhite,
                  ),
                ),
                Text(
                  _hasKey ? 'Turn off to read photos without internet.' : 'Add a Gemini key to enable AI. Everything else works offline.',
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppPalette.inkMuted,
                  ),
                ),
              ],
            ),
          ),
          Switch(
            value: _useAi && _hasKey,
            onChanged: _hasKey
                ? (value) => setState(() => _useAi = value)
                : null,
            activeThumbColor: AppPalette.electricBlue,
          ),
        ],
      ),
    );
  }

  Widget _buildBanner(String message, Color color, IconData icon) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 17, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: AppPalette.inkWhite,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBusy() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 28),
      decoration: BoxDecoration(
        color: AppPalette.cardDark,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppPalette.borderSubtle),
      ),
      child: Column(
        children: [
          const CircularProgressIndicator(color: AppPalette.electricBlue),
          const SizedBox(height: 14),
          Text(
            _busyLabel,
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: AppPalette.inkWhite,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            _busyUsesAi
                ? 'Sending this image to Gemini AI.'
                : 'No data leaves your device in offline mode.',
            style: const TextStyle(fontSize: 11.5, color: AppPalette.inkMuted),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildSources() {
    return [
      Row(
        children: [
          Expanded(
            child: FilledButton.icon(
              onPressed: _loadingKey || _busy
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
              onPressed: _loadingKey || _busy || !_cameraSupported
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
      const SizedBox(height: 10),
      SizedBox(
        width: double.infinity,
        child: OutlinedButton.icon(
          onPressed: _loadingKey || _busy ? null : _pickPdf,
          icon: const Icon(Icons.picture_as_pdf_rounded, size: 18),
          label: const Text('Import a PDF'),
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
      const SizedBox(height: 6),
      SizedBox(
        width: double.infinity,
        child: TextButton.icon(
          onPressed: _loadingKey || _busy ? null : _addClassManually,
          icon: const Icon(Icons.add_rounded, size: 17),
          label: const Text('Add a class manually'),
          style: TextButton.styleFrom(foregroundColor: AppPalette.inkMuted),
        ),
      ),
      if (widget.hasPersonalSchedule && widget.onResetToDefault != null) ...[
        const SizedBox(height: 2),
        SizedBox(
          width: double.infinity,
          child: TextButton.icon(
            onPressed: () async {
              await widget.onResetToDefault!();
              if (!mounted) return;
              Navigator.of(context).pop();
            },
            icon: const Icon(Icons.restore_rounded, size: 17),
            label: const Text('Clear my study load'),
            style: TextButton.styleFrom(foregroundColor: AppPalette.inkMuted),
          ),
        ),
      ],
    ];
  }

  List<Widget> _buildPreview() {
    final sessions = _previewSessions!;
    return [
      Row(
        children: [
          Expanded(
            child: Text(
              'Detected ${sessions.length} class session${sessions.length == 1 ? '' : 's'}',
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: AppPalette.emeraldGreen,
              ),
            ),
          ),
          if (_engine != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: AppPalette.cardElevated,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppPalette.borderSubtle),
              ),
              child: Text(
                _engine!,
                style: const TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: AppPalette.inkMuted,
                ),
              ),
            ),
        ],
      ),
      const SizedBox(height: 4),
      const Text(
        'Tap a row to fix it before saving.',
        style: TextStyle(fontSize: 11.5, color: AppPalette.inkMuted),
      ),
      const SizedBox(height: 8),
      ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 280),
        child: ListView.separated(
          shrinkWrap: true,
          itemCount: sessions.length,
          separatorBuilder: (_, _) => const SizedBox(height: 8),
          itemBuilder: (_, index) {
            final session = sessions[index];
            return InkWell(
              onTap: () => _editSession(index),
              borderRadius: BorderRadius.circular(14),
              child: Container(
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
                            '${session.courseCode} · ${session.courseTitle}',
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
                            '${session.dayOfWeek} · ${session.formattedTime} · ${session.room}',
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
                      tooltip: 'Remove',
                      icon: const Icon(
                        Icons.delete_outline_rounded,
                        size: 18,
                        color: AppPalette.inkMuted,
                      ),
                      onPressed: () {
                        setState(() {
                          sessions.removeAt(index);
                          if (sessions.isEmpty) {
                            _previewSessions = null;
                          }
                        });
                      },
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
      const SizedBox(height: 8),
      SizedBox(
        width: double.infinity,
        child: TextButton.icon(
          onPressed: _addClassManually,
          icon: const Icon(Icons.add_rounded, size: 17),
          label: const Text('Add another class'),
          style: TextButton.styleFrom(foregroundColor: AppPalette.inkMuted),
        ),
      ),
      const SizedBox(height: 6),
      Row(
        children: [
          Expanded(
            child: OutlinedButton(
              onPressed: () => setState(() {
                _previewSessions = null;
                _engine = null;
                _warning = null;
              }),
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
              label: Text(widget.saveLabel ?? 'Save to My Schedule'),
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
    ];
  }
}
