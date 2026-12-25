import 'features/portrait_editor/shape_warp.dart';
import 'features/zoom_preview.dart';
import 'features/tool_art.dart';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:async';
import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:flutter/material.dart';
import 'package:file_saver/file_saver.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:colorfilter_generator/presets.dart' as presets;
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:mediapipe_vision/mediapipe_vision.dart';
import 'features/adjustments/adjustment_engine.dart';
import 'features/adjustments/adjustment_panel.dart';
import 'features/adjustments/adjustment_settings.dart';
import 'features/background_editor/background_panel.dart';
import 'features/background_editor/background_settings.dart';
import 'features/background_editor/id_photo.dart';
import 'features/editor_history/edit_history.dart';
import 'features/editor_history/preview_actions.dart';
import 'features/face_editor/engines/face_detection.dart';
import 'features/filter_editor/filter_previews.dart';
import 'features/geometry_editor/geometry_edit.dart';
import 'features/geometry_editor/geometry_page.dart';
import 'features/geometry_editor/geometry_preview.dart';
import 'features/portrait_editor/portrait_panel.dart';
import 'features/portrait_editor/portrait_render.dart';
import 'features/portrait_editor/portrait_settings.dart';
import 'features/removal_editor/inpainting.dart';
import 'features/removal_editor/inpainting_runner.dart';
import 'features/removal_editor/removal_selection.dart';

void main() => runApp(const LumiApp());
const bg = Color(0xFF17141B),
    panel = Color(0xFF211D25),
    pink = Color(0xFFFF9AAE);

final _filterNames = [
  'Gốc',
  'Amaro',
  'Addictive Blue',
  'Addictive Red',
  'Aden',
  'Ashby',
  'Brannan',
  'Brooklyn',
  'Charmes',
  'Clarendon',
  'Crema',
  'Dogpatch',
  'Earlybird',
  'F1977',
  'Gingham',
  'Ginza',
  'Hefe',
  'Helena',
  'Hudson',
  'Inkwell',
  'Juno',
  'Kelvin',
  'Lark',
  'LoFi',
  'Ludwig',
  'Maven',
  'Mayfair',
  'Moon',
  'Nashville',
  'Perpetua',
  'Reyes',
  'Rise',
  'Sierra',
  'Skyline',
  'Slumber',
  'Stinson',
  'Sutro',
  'Toaster',
  'Valencia',
  'Vesper',
  'Walden',
  'Willow',
  'XProII',
];

final _filterPresets = [
  presets.PresetFilters.amaro,
  presets.PresetFilters.addictiveBlue,
  presets.PresetFilters.addictiveRed,
  presets.PresetFilters.aden,
  presets.PresetFilters.ashby,
  presets.PresetFilters.brannan,
  presets.PresetFilters.brooklyn,
  presets.PresetFilters.charmes,
  presets.PresetFilters.clarendon,
  presets.PresetFilters.crema,
  presets.PresetFilters.dogpatch,
  presets.PresetFilters.earlybird,
  presets.PresetFilters.f1977,
  presets.PresetFilters.gingham,
  presets.PresetFilters.ginza,
  presets.PresetFilters.hefe,
  presets.PresetFilters.helena,
  presets.PresetFilters.hudson,
  presets.PresetFilters.inkwell,
  presets.PresetFilters.juno,
  presets.PresetFilters.kelvin,
  presets.PresetFilters.lark,
  presets.PresetFilters.loFi,
  presets.PresetFilters.ludwig,
  presets.PresetFilters.maven,
  presets.PresetFilters.mayfair,
  presets.PresetFilters.moon,
  presets.PresetFilters.nashville,
  presets.PresetFilters.perpetua,
  presets.PresetFilters.reyes,
  presets.PresetFilters.rise,
  presets.PresetFilters.sierra,
  presets.PresetFilters.skyline,
  presets.PresetFilters.slumber,
  presets.PresetFilters.stinson,
  presets.PresetFilters.sutro,
  presets.PresetFilters.toaster,
  presets.PresetFilters.valencia,
  presets.PresetFilters.vesper,
  presets.PresetFilters.walden,
  presets.PresetFilters.willow,
  presets.PresetFilters.xProII,
];

final _filterMatrices = <List<double>?>[
  null,
  for (final preset in _filterPresets) preset.matrix,
];

class LumiApp extends StatelessWidget {
  const LumiApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'Lumié Photo Studio',
        theme: ThemeData(
            brightness: Brightness.dark,
            scaffoldBackgroundColor: bg,
            sliderTheme: const SliderThemeData(
              activeTrackColor: Colors.white,
              inactiveTrackColor: Colors.white54,
              thumbColor: Colors.white,
              overlayColor: Colors.white24,
              activeTickMarkColor: Colors.white,
              inactiveTickMarkColor: Colors.transparent,
            ),
            colorScheme: const ColorScheme.dark(primary: pink, surface: panel),
            textTheme: GoogleFonts.dmSansTextTheme(ThemeData.dark().textTheme),
            useMaterial3: true),
        home: const Studio(),
      );
}

class Studio extends StatefulWidget {
  const Studio({super.key});
  @override
  State<Studio> createState() => _StudioState();
}

Uint8List _encodeExport(({img.Image image, bool usePng}) request) =>
    request.usePng
        ? img.encodePng(request.image, level: 3)
        : img.encodeJpg(request.image, quality: 94);

// Keep history's type stable when snapshot fields change during hot reload.
class _EditSnapshot {
  const _EditSnapshot({
    required this.geometry,
    required this.filter,
    required this.adjustments,
    required this.softness,
    this.portrait,
    required this.personMask,
    required this.background,
    required this.brushColor,
    required this.brushSize,
    required this.brushStrokes,
    required this.sticker,
    this.removals,
  });

  final List<GeometryEdit> geometry;
  final int filter;
  final AdjustmentSettings adjustments;
  final double softness;
  final PortraitEdits? portrait;
  final PersonMask? personMask;
  final BackgroundSettings background;
  final Color brushColor;
  final double brushSize;
  final List<List<Offset>> brushStrokes;
  final String? sticker;
  final List<RemovalSelection>? removals;
}

class _StudioState extends State<Studio> {
  XFile? photo;
  Uint8List? photoBytes;
  PhotoSize? sourceSize;
  final geometryEdits = <GeometryEdit>[];
  EditHistory<_EditSnapshot>? _sessionHistory;
  EditHistory<_EditSnapshot> get _editHistory =>
      _sessionHistory ??= EditHistory<_EditSnapshot>();
  bool _showingOriginal = false;
  int _editRevision = 0;
  int _previewRestoreRevision = 0;
  PhotoSize get editedSize =>
      geometryEdits.isEmpty ? sourceSize! : geometryEdits.last.output;
  Uint8List? result;
  Uint8List? sourcePreviewBytes;
  Uint8List? adjustmentPreviewBytes;
  Timer? adjustmentPreviewTimer;
  bool renderingAdjustmentPreview = false;
  int adjustmentPreviewRevision = 0;
  AdjustmentSettings adjustments = const AdjustmentSettings();
  int filter = 0;
  int homeTab = 0;
  bool _pinching = false;
  int editTool = 0;
  double softness = 0, brushSize = .012;
  PortraitEdits? _portraitEdits;
  PortraitEdits get _portrait => _portraitEdits ?? const PortraitEdits();
  int? _selectedPortraitFace;
  int get _selectedFace => _selectedPortraitFace ?? 0;
  bool? _hairBrushAdds;
  bool _spotBrush = false;
  bool get _shaping => editTool == 14;
  double _shapeRadius = .13;
  bool _shrink = false;
  bool get _hasShapeDraft => _shaping && currentStroke.length >= 2;
  PortraitEdits get _previewPortrait {
    if (!_hasShapeDraft) return _portrait;
    final size = sourceSize!;
    return _portrait.copyWith(
        shapes: List.unmodifiable([
      ..._portrait.shapes,
      ShapeStroke(
          currentStroke, _shapeRadius, _shrink, size.width / size.height)
    ]));
  }

  void _cancelStroke() {
    final draft = _hasShapeDraft;
    setState(() => currentStroke = []);
    if (draft) _scheduleAdjustmentPreview();
  }

  bool get _markingSpots => editTool == 0 && _spotBrush;
  bool get _markingHair => editTool == 12 && _hairBrushAdds != null;
  bool get _choosingFace => const {0, 9, 10, 12}.contains(editTool);
  bool analyzingFace = false;
  bool removingBackground = false;
  bool autoAdjusting = false;
  FaceLandmarker? faceLandmarker;
  ImageSegmenter? imageSegmenter;
  List<List<Offset>> faceLandmarks = [];
  PersonMask? personMask;
  BackgroundSettings background = const BackgroundSettings();
  Color brushColor = Colors.white;
  final List<List<Offset>> brushStrokes = [];
  List<Offset> currentStroke = [];
  String? sticker;
  List<RemovalSelection>? _committedRemovals;
  List<RemovalSelection> get _removals => _committedRemovals ?? const [];
  RemovalTool? _removalTool;
  List<RemovalMark>? _removalMarks;
  List<Offset>? _removalStroke;
  double? _removalBrushDiameter;
  double get _removalDiameter => _removalBrushDiameter ?? .065;
  RemovalOverlay? _removalOverlay;
  int? _removalRevision;
  bool? _removalBusy;
  bool? _removalGenerating;
  bool get _markingRemoval => editTool == 3 && _removalTool != null;
  bool saving = false;
  bool editing = false;
  String? savedPath;
  final names = _filterNames;

  @override
  void initState() {
    super.initState();
    MediaPipeWebRuntime.baseUrl = 'mediapipe/';
  }

  @override
  void reassemble() {
    super.reassemble();
    if (sourcePreviewBytes == null || !_needsAdjustmentPreview) return;
    _previewRestoreRevision++;
    _scheduleAdjustmentPreview();
  }

  _EditSnapshot _snapshot() => _EditSnapshot(
        geometry: List.of(geometryEdits),
        filter: filter,
        adjustments: adjustments,
        softness: softness,
        portrait: _portrait,
        personMask: personMask,
        background: background,
        brushColor: brushColor,
        brushSize: brushSize,
        brushStrokes: List.of(brushStrokes),
        sticker: sticker,
        removals: _removals,
      );

  void _invalidateResult() {
    _editRevision++;
    _showingOriginal = false;
    result = null;
    savedPath = null;
  }

  void _applyEdit(VoidCallback change, {bool continuous = false}) {
    setState(() {
      _editHistory.record(_snapshot, continuous: continuous);
      change();
      _invalidateResult();
    });
  }

  void _undoEdit() => _restoreEdit(_editHistory.undo(_snapshot));

  void _redoEdit() => _restoreEdit(_editHistory.redo(_snapshot));

  void _restoreEdit(_EditSnapshot? snapshot) {
    if (snapshot == null) return;
    final previewChanged = snapshot.softness != softness ||
        (snapshot.portrait ?? const PortraitEdits()) != _portrait ||
        snapshot.filter != filter ||
        snapshot.adjustments != adjustments ||
        snapshot.personMask != personMask ||
        snapshot.background != background ||
        (snapshot.removals ?? const <RemovalSelection>[]) != _removals;
    setState(() {
      geometryEdits
        ..clear()
        ..addAll(snapshot.geometry);
      filter = snapshot.filter;
      adjustments = snapshot.adjustments;
      softness = snapshot.softness;
      _portraitEdits = snapshot.portrait;
      personMask = snapshot.personMask;
      background = snapshot.background;
      brushColor = snapshot.brushColor;
      brushSize = snapshot.brushSize;
      brushStrokes
        ..clear()
        ..addAll(snapshot.brushStrokes);
      currentStroke = [];
      sticker = snapshot.sticker;
      _committedRemovals = snapshot.removals;
      _clearRemovalDraft();
      if (previewChanged) {
        _previewRestoreRevision++;
        adjustmentPreviewBytes = null;
      }
      _invalidateResult();
    });
    if (previewChanged) _scheduleAdjustmentPreview();
  }

  Future<void> choose(ImageSource source) async {
    final x = await ImagePicker().pickImage(source: source, imageQuality: 96);
    if (x == null || !mounted) return;
    final bytes = await x.readAsBytes();
    if (!mounted) return;
    final EditingPhoto prepared;
    try {
      prepared = await compute(prepareEditingPhoto, bytes);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Không thể mở ảnh này.')),
        );
      }
      return;
    }
    if (!mounted) return;
    setState(() {
      sourceSize = prepared.size;
      _editHistory.clear();
      _invalidateResult();
      geometryEdits.clear();
      photo = x;
      photoBytes = bytes;
      sourcePreviewBytes = prepared.preview;
      adjustmentPreviewBytes = null;
      adjustmentPreviewTimer?.cancel();
      adjustmentPreviewTimer = null;
      adjustmentPreviewRevision++;
      filter = 0;
      adjustments = const AdjustmentSettings();
      softness = 0;
      _portraitEdits = null;
      _selectedPortraitFace = null;
      _hairBrushAdds = null;
      _spotBrush = false;
      faceLandmarks = [];
      personMask = null;
      background = const BackgroundSettings();
      brushStrokes.clear();
      currentStroke.clear();
      sticker = null;
      _committedRemovals = null;
      _removalTool = null;
      _clearRemovalDraft();
      editTool = 1;
      editing = true;
    });
  }

  Future<void> analyzeFace({bool showNoFaceMessage = true}) async {
    final bytes = photoBytes;
    if (bytes == null || analyzingFace || faceLandmarks.isNotEmpty) return;
    setState(() => analyzingFace = true);
    try {
      final landmarker = faceLandmarker ??
          await FaceLandmarker.create(
            FaceLandmarkerOptions(
              model: VisionModels.faceLandmarker,
              numFaces: 5,
              minFaceDetectionConfidence: .45,
            ),
          );
      if (!mounted) {
        await landmarker.dispose();
        return;
      }
      faceLandmarker = landmarker;
      if (photoBytes != bytes) return;
      final source = await compute(decodeFaceSource, bytes);
      final detected = await findFaceMeshes(
        imageSize: Size(source.width.toDouble(), source.height.toDouble()),
        isCurrent: () => mounted && photoBytes == bytes,
        detect: (frame) async {
          final pixels =
              await compute(prepareFaceScan, (source: source, frame: frame));
          if (!mounted || photoBytes != bytes) return const [];
          final result = await landmarker.detect(VisionImage.fromPixels(
            pixels: pixels.bytes,
            width: pixels.width,
            height: pixels.height,
            format: VisionPixelFormat.rgba,
          ));
          return [
            for (final mesh in result.faceLandmarks)
              [for (final point in mesh) Offset(point.x, point.y)],
          ];
        },
      );
      if (!mounted || photoBytes != bytes) return;
      setState(() {
        faceLandmarks = detected;
        if (_selectedFace >= faceLandmarks.length) _selectedPortraitFace = null;
      });
      _scheduleAdjustmentPreview();
      if (showNoFaceMessage && faceLandmarks.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Không tìm thấy khuôn mặt rõ trong ảnh.')),
        );
      }
    } catch (error) {
      if (mounted && photoBytes == bytes) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Không thể phân tích khuôn mặt: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => analyzingFace = false);
    }
  }

  Future<void> removeBackground() => _detectSubject(cutout: true);

  Future<void> _detectSubject({bool cutout = false}) async {
    if (personMask != null) {
      if (cutout) {
        _setBackground(background.copyWith(mode: BackgroundMode.transparent));
      }
      return;
    }
    final bytes = photoBytes;
    if (bytes == null || removingBackground) return;
    setState(() => removingBackground = true);
    try {
      imageSegmenter ??= await ImageSegmenter.create(
        ImageSegmenterOptions(
          model: VisionModels.imageSegmenter,
          outputConfidenceMasks: true,
        ),
      );
      final decoded = img.decodeImage(bytes);
      if (decoded == null) throw const FormatException('Unsupported image');
      final input = _resizeToMax(img.bakeOrientation(decoded), 512);
      final segmented = await imageSegmenter!.segment(
        VisionImage.fromPixels(
          pixels: input.getBytes(order: img.ChannelOrder.rgba),
          width: input.width,
          height: input.height,
          format: VisionPixelFormat.rgba,
        ),
      );
      final personClass = segmented.labels.indexWhere(
        (label) => label.toLowerCase() == 'person',
      );
      final masks = segmented.confidenceMasks;
      if (personClass < 0 || masks == null || personClass >= masks.length) {
        throw StateError('Model did not return a person mask');
      }
      final mask = masks[personClass];
      final subject = PersonMask(mask.confidence, mask.width, mask.height);
      if (!mounted || photoBytes != bytes) return;
      if (!subject.hasSubject) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Không tìm thấy người rõ trong ảnh.')),
        );
        return;
      }
      if (cutout) {
        _applyEdit(() {
          personMask = subject;
          background = background.copyWith(mode: BackgroundMode.transparent);
        });
      } else {
        setState(() => personMask = subject);
      }
      _scheduleAdjustmentPreview();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Không thể tách nền: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => removingBackground = false);
    }
  }

  Future<void> _chooseBackgroundPhoto() async {
    final source = photoBytes;
    try {
      final chosen = await ImagePicker().pickImage(source: ImageSource.gallery);
      if (!mounted || source != photoBytes || chosen == null) return;
      final bytes = await chosen.readAsBytes();
      final prepared = await compute(prepareEditingPhoto, bytes);
      if (!mounted || source != photoBytes || personMask == null) return;
      _setBackground(background.copyWith(
        mode: BackgroundMode.photo,
        photo: (original: bytes, preview: prepared.preview),
      ));
    } catch (_) {
      if (mounted && source == photoBytes) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Không thể mở ảnh nền này.')),
        );
      }
    }
  }

  void _setBackground(BackgroundSettings value) {
    if (identical(background, value)) return;
    _applyEdit(() => background = value, continuous: true);
    _scheduleAdjustmentPreview();
  }

  void _applyIdPhoto(IdPhotoSize format, int color) {
    final mask = personMask;
    if (mask == null) return;
    final framed = frameIdPhoto(
      source: sourceSize!,
      edited: editedSize,
      edits: geometryEdits,
      mask: mask,
      format: format,
      face: faceLandmarks.firstOrNull,
    );
    if (framed == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Không còn đủ vùng chủ thể trong khung ảnh.')),
      );
      return;
    }
    _applyEdit(() {
      background = BackgroundSettings(
        mode: BackgroundMode.solid,
        color: color,
        subject: background.subject,
      );
      geometryEdits.addAll(framed);
    });
    _scheduleAdjustmentPreview();
  }

  Future<void> autoAdjust() async {
    final bytes = photoBytes;
    if (bytes == null || autoAdjusting) return;
    setState(() => autoAdjusting = true);
    try {
      // Face landmarks make the automatic beauty pass subject-aware.
      await analyzeFace(showNoFaceMessage: false);
      final decoded = img.decodeImage(bytes);
      if (decoded == null) throw const FormatException('Unsupported image');
      final sample = img.copyResize(
        decoded,
        width: math.min(decoded.width, 160),
        height: math.min(decoded.height, 160),
      );
      var luminance = 0.0;
      var luminanceSquared = 0.0;
      var colorfulness = 0.0;
      var warmthBalance = 0.0;
      var count = 0;
      for (final pixel in sample) {
        final r = pixel.r / 255;
        final g = pixel.g / 255;
        final b = pixel.b / 255;
        final luma = .2126 * r + .7152 * g + .0722 * b;
        luminance += luma;
        luminanceSquared += luma * luma;
        colorfulness +=
            (math.max(r, math.max(g, b)) - math.min(r, math.min(g, b)));
        warmthBalance += r - b;
        count++;
      }
      final average = luminance / count;
      final deviation =
          math.sqrt(math.max(0, luminanceSquared / count - average * average));
      final avgColor = colorfulness / count;
      final avgWarmth = warmthBalance / count;
      if (!mounted || photoBytes != bytes) return;
      _applyEdit(() {
        adjustments = adjustments
            .withBasic(
                Adjustment.brightness, ((.52 - average) * 1.25).clamp(-.3, .3))
            .withBasic(
                Adjustment.contrast, ((.22 - deviation) * .7).clamp(-.16, .2))
            .withBasic(Adjustment.saturation,
                ((.24 - avgColor) * .45).clamp(-.12, .16))
            .withBasic(
                Adjustment.temperature, (-avgWarmth * .2).clamp(-.12, .12));
        softness = faceLandmarks.isEmpty ? 0 : .18;
        filter = 0;
        editTool = 2;
      });
      _scheduleAdjustmentPreview();
      final message = faceLandmarks.isEmpty
          ? 'Đã tự cân bằng ánh sáng và màu sắc.'
          : 'Đã tối ưu ánh sáng, màu và làm mềm vùng da.';
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Không thể tự chỉnh ảnh: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => autoAdjusting = false);
    }
  }

  @override
  void dispose() {
    adjustmentPreviewTimer?.cancel();
    unawaited(faceLandmarker?.dispose() ?? Future<void>.value());
    unawaited(imageSegmenter?.dispose() ?? Future<void>.value());
    super.dispose();
  }

  List<double>? get _presetMatrix => _filterMatrices[filter];

  bool get _needsAdjustmentPreview =>
      filter != 0 ||
      !adjustments.isNeutral ||
      (personMask != null && !background.isNeutral) ||
      (faceLandmarks.isNotEmpty && softness > 0) ||
      _hasShapeDraft ||
      _portrait.renders ||
      _removals.isNotEmpty;

  void _scheduleAdjustmentPreview() {
    adjustmentPreviewRevision++;
    if (!_needsAdjustmentPreview) {
      adjustmentPreviewTimer?.cancel();
      adjustmentPreviewTimer = null;
      if (adjustmentPreviewBytes != null) {
        setState(() => adjustmentPreviewBytes = null);
      }
      return;
    }
    _queueAdjustmentPreview();
  }

  void _queueAdjustmentPreview() {
    if (adjustmentPreviewTimer != null || renderingAdjustmentPreview) return;
    adjustmentPreviewTimer = Timer(const Duration(milliseconds: 45), () {
      adjustmentPreviewTimer = null;
      unawaited(_renderAdjustmentPreview());
    });
  }

  Future<void> _renderAdjustmentPreview() async {
    final source = photoBytes;
    final base = sourcePreviewBytes;
    if (base == null || !_needsAdjustmentPreview) return;
    final revision = adjustmentPreviewRevision;
    final restoreRevision = _previewRestoreRevision;
    renderingAdjustmentPreview = true;
    try {
      final rendered = await compute(
        renderEditorPreview,
        (
          removals: _removals,
          photo: (
            bytes: base,
            adjustments: adjustments,
            preset: _presetMatrix,
            mask: personMask,
            background: background,
          ),
          portrait: (
            landmarks: faceLandmarks,
            edits: _previewPortrait,
            smoothing: softness
          ),
        ),
      );
      if (!mounted ||
          source != photoBytes ||
          !_needsAdjustmentPreview ||
          restoreRevision != _previewRestoreRevision) {
        return;
      }
      setState(() => adjustmentPreviewBytes = rendered);
    } catch (error) {
      debugPrint('Không thể cập nhật bản xem trước: $error');
    } finally {
      renderingAdjustmentPreview = false;
      if (mounted &&
          revision != adjustmentPreviewRevision &&
          _needsAdjustmentPreview) {
        _queueAdjustmentPreview();
      }
    }
  }

  void _setAdjustments(AdjustmentSettings value) {
    if (identical(adjustments, value)) return;
    _applyEdit(() => adjustments = value, continuous: true);
    _scheduleAdjustmentPreview();
  }

  void _selectPreset(int value, {double? smoothing, double? brightness}) {
    if (filter == value &&
        (smoothing == null || smoothing == softness) &&
        (brightness == null ||
            brightness == adjustments[Adjustment.brightness])) {
      return;
    }
    _applyEdit(() {
      filter = value;
      softness = smoothing ?? softness;
      if (brightness != null) {
        adjustments = adjustments.withBasic(Adjustment.brightness, brightness);
      }
    });
    _scheduleAdjustmentPreview();
  }

  img.Image _resizeToMax(img.Image image, int maxDimension) {
    if (math.max(image.width, image.height) <= maxDimension) return image;
    return image.width >= image.height
        ? img.copyResize(image, width: maxDimension)
        : img.copyResize(image, height: maxDimension);
  }

  void picker() => showModalBottomSheet<void>(
      context: context,
      backgroundColor: panel,
      builder: (c) => SafeArea(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Padding(
                padding: EdgeInsets.all(18),
                child: Text('Thêm ảnh',
                    style:
                        TextStyle(fontSize: 19, fontWeight: FontWeight.bold))),
            ListTile(
                leading: const Icon(Icons.photo_library_outlined, color: pink),
                title: const Text('Chọn từ thư viện'),
                onTap: () {
                  Navigator.pop(c);
                  choose(ImageSource.gallery);
                }),
            ListTile(
                leading: const Icon(Icons.camera_alt_outlined, color: pink),
                title: const Text('Chụp ảnh mới'),
                onTap: () {
                  Navigator.pop(c);
                  choose(ImageSource.camera);
                }),
          ])));

  img.Image _workingImage(img.Image image) {
    final channels = image.hasAlpha ? 4 : 3;
    if (!image.hasPalette &&
        image.numChannels == channels &&
        image.format == img.Format.uint8) {
      return image;
    }
    return image.convert(format: img.Format.uint8, numChannels: channels);
  }

  Future<void> export() async {
    if (photo == null || saving || _removalGenerating == true) return;
    setState(() => saving = true);
    try {
      final revision = _editRevision;
      final snapshot = _snapshot();
      final edits = snapshot.geometry;
      final settings = snapshot.adjustments;
      final preset = _presetMatrix;
      final sourceBytes = photoBytes!;
      final source = decodePhoto(sourceBytes);
      final removals = snapshot.removals ?? const <RemovalSelection>[];
      final hasInpainting =
          removals.any((selection) => selection.patch != null);
      var image = _workingImage(
        edits.isEmpty && !hasInpainting ? _resizeToMax(source, 2400) : source,
      );
      final portrait = snapshot.portrait ?? const PortraitEdits();
      if (!settings.isNeutral ||
          preset != null ||
          portrait.renders ||
          removals.isNotEmpty ||
          (faceLandmarks.isNotEmpty && snapshot.softness > 0) ||
          (snapshot.personMask != null && !snapshot.background.isNeutral)) {
        image = await compute(
          renderEditorColors,
          (
            removals: removals,
            photo: (
              image: image,
              adjustments: settings,
              preset: preset,
              mask: snapshot.personMask,
              background: snapshot.background,
            ),
            portrait: (
              landmarks: faceLandmarks,
              edits: portrait,
              smoothing: snapshot.softness
            ),
          ),
        );
      }
      for (final stroke in snapshot.brushStrokes) {
        for (var i = 1; i < stroke.length; i++) {
          img.drawLine(
            image,
            x1: (stroke[i - 1].dx * image.width).round(),
            y1: (stroke[i - 1].dy * image.height).round(),
            x2: (stroke[i].dx * image.width).round(),
            y2: (stroke[i].dy * image.height).round(),
            color: img.ColorRgb8(snapshot.brushColor.red,
                snapshot.brushColor.green, snapshot.brushColor.blue),
            thickness: math.max(2, image.width * snapshot.brushSize),
            antialias: true,
          );
        }
      }
      final stickerText = snapshot.sticker;
      if (stickerText != null) {
        img.drawString(
          image,
          stickerText.toUpperCase(),
          font: img.arial24,
          x: (image.width * .5 - stickerText.length * 8).round(),
          y: (image.height * .78).round(),
          color: img.ColorRgb8(255, 255, 255),
        );
      }
      final rendered = edits.isEmpty
          ? image
          : await compute(renderGeometry, (image: image, edits: edits));
      final usePng = rendered.hasAlpha || hasInpainting;
      final bytes =
          await compute(_encodeExport, (image: rendered, usePng: usePng));
      final name = 'lumie_${DateTime.now().millisecondsSinceEpoch}';
      final path = await FileSaver.instance.saveFile(
        name: name,
        bytes: bytes,
        fileExtension: usePng ? 'png' : 'jpg',
        mimeType: usePng ? MimeType.png : MimeType.jpeg,
      );
      if (mounted && revision == _editRevision) {
        setState(() {
          result = bytes;
          savedPath = path;
        });
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Không thể lưu ảnh này.')),
        );
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: bg,
        body: SafeArea(
          child: editing
              ? AbsorbPointer(absorbing: saving, child: editorPage())
              : homePage(),
        ),
        bottomNavigationBar: editing
            ? null
            : NavigationBar(
                height: 68,
                backgroundColor: const Color(0xFF1D1921),
                indicatorColor: pink.withValues(alpha: .16),
                selectedIndex: homeTab,
                onDestinationSelected: (i) => setState(() => homeTab = i),
                destinations: const [
                  NavigationDestination(
                      icon: Icon(Icons.auto_awesome_outlined),
                      selectedIcon: Icon(Icons.auto_awesome),
                      label: 'Studio'),
                  NavigationDestination(
                      icon: Icon(Icons.palette_outlined),
                      selectedIcon: Icon(Icons.palette),
                      label: 'Cảm hứng'),
                ],
              ),
      );

  Widget homePage() => homeTab == 0
      ? ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
          children: [
            header(),
            const SizedBox(height: 27),
            Text('Ảnh đẹp,\ntheo cách của bạn.',
                style: GoogleFonts.playfairDisplay(
                    fontSize: 34, height: 1.12, fontWeight: FontWeight.w600)),
            const SizedBox(height: 9),
            const Text('Chạm nhẹ để tạo nên mood riêng.',
                style: TextStyle(color: Colors.white60, fontSize: 14)),
            const SizedBox(height: 22),
            importCard(),
            const SizedBox(height: 25),
            Row(children: [
              const Text('Bắt đầu sáng tạo',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
              const Spacer(),
              const Text('8 công cụ',
                  style: TextStyle(fontSize: 11, color: Colors.white38)),
            ]),
            const SizedBox(height: 13),
            Row(children: [
              feature(Icons.palette_outlined, 'Màu phim', '5 sắc thái'),
              const SizedBox(width: 10),
              feature(Icons.wb_sunny_outlined, 'Ánh sáng', 'Sáng & ấm'),
            ]),
            const SizedBox(height: 10),
            Row(children: [
              feature(Icons.blur_on, 'Làm mềm', 'Chân dung'),
              const SizedBox(width: 10),
              feature(Icons.auto_awesome, 'Lưu ảnh', 'Chất lượng cao'),
            ]),
            const SizedBox(height: 19),
            Container(
              padding: const EdgeInsets.all(15),
              decoration: BoxDecoration(
                  color: panel, borderRadius: BorderRadius.circular(17)),
              child: const Row(children: [
                Icon(Icons.lock_outline, color: pink, size: 18),
                SizedBox(width: 10),
                Expanded(
                    child: Text('Ảnh được xử lý ngay trên thiết bị của bạn.',
                        style: TextStyle(color: Colors.white70, fontSize: 12))),
              ]),
            ),
          ],
        )
      : inspirationPage();

  Widget inspirationPage() => ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        children: [
          header(),
          const SizedBox(height: 30),
          Text('Chọn một\ntông cảm xúc.',
              style: GoogleFonts.playfairDisplay(
                  fontSize: 34, height: 1.12, fontWeight: FontWeight.w600)),
          const SizedBox(height: 9),
          const Text('Mở ảnh để thử các bảng màu trong studio.',
              style: TextStyle(color: Colors.white60, fontSize: 14)),
          const SizedBox(height: 24),
          for (var i = 1; i < names.length; i++) ...[
            GestureDetector(
              onTap: picker,
              child: Container(
                height: 91,
                margin: const EdgeInsets.only(bottom: 11),
                padding: const EdgeInsets.symmetric(horizontal: 17),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      [
                        const Color(0xFF784F60),
                        const Color(0xFF78634F),
                        const Color(0xFF544255),
                        const Color(0xFF716C58)
                      ][i - 1]
                          .withValues(alpha: .75),
                      panel,
                    ],
                  ),
                  borderRadius: BorderRadius.circular(20),
                  border:
                      Border.all(color: Colors.white.withValues(alpha: .07)),
                ),
                child: Row(children: [
                  Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: .12),
                          borderRadius: BorderRadius.circular(15)),
                      child:
                          const Icon(Icons.auto_awesome, color: Colors.white)),
                  const SizedBox(width: 14),
                  Expanded(
                      child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                        Text(names[i],
                            style: const TextStyle(
                                fontWeight: FontWeight.w700, fontSize: 15)),
                        const SizedBox(height: 4),
                        const Text('Chạm để thử trên ảnh của bạn',
                            style:
                                TextStyle(color: Colors.white60, fontSize: 11)),
                      ])),
                  const Icon(Icons.arrow_forward_ios,
                      size: 14, color: Colors.white70),
                ]),
              ),
            ),
          ],
          const SizedBox(height: 4),
          FilledButton.icon(
              onPressed: picker,
              icon: const Icon(Icons.add_photo_alternate_outlined),
              label: const Text('Chọn ảnh để bắt đầu')),
        ],
      );

  Widget header() => Row(children: [
        Container(
            width: 39,
            height: 39,
            decoration: BoxDecoration(
                gradient: const LinearGradient(
                    colors: [Color(0xFFFFC0C9), Color(0xFFDE8FC4)]),
                borderRadius: BorderRadius.circular(14)),
            child: const Icon(Icons.auto_awesome, color: bg)),
        const SizedBox(width: 11),
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('LUMIÉ',
              style: GoogleFonts.playfairDisplay(
                  fontSize: 19,
                  letterSpacing: 2.5,
                  fontWeight: FontWeight.w700)),
          const Text('PHOTO STUDIO',
              style: TextStyle(
                  fontSize: 9, letterSpacing: 2.3, color: Colors.white54)),
        ]),
        const Spacer(),
        Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
            decoration: BoxDecoration(
                color: panel, borderRadius: BorderRadius.circular(22)),
            child: const Row(children: [
              Icon(Icons.auto_awesome, color: pink, size: 14),
              SizedBox(width: 5),
              Text('FREE', style: TextStyle(fontSize: 10, letterSpacing: 1.2))
            ])),
      ]);
  Widget importCard() => GestureDetector(
      onTap: picker,
      child: Container(
          height: 232,
          decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(27),
              gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color(0xFF513341),
                    Color(0xFF30242E),
                    Color(0xFF38242E)
                  ]),
              border: Border.all(color: pink.withValues(alpha: .25))),
          child: Stack(children: [
            Positioned(
                right: -15,
                top: -23,
                child: Icon(Icons.auto_awesome,
                    size: 150, color: Colors.white.withValues(alpha: .045))),
            Padding(
                padding: const EdgeInsets.all(22),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                              color: pink.withValues(alpha: .16),
                              borderRadius: BorderRadius.circular(15)),
                          child: const Icon(Icons.add_photo_alternate_outlined,
                              color: pink, size: 22)),
                      const Spacer(),
                      const Text('Bắt đầu từ một\ntấm ảnh của bạn',
                          style: TextStyle(
                              fontSize: 21,
                              height: 1.15,
                              fontWeight: FontWeight.w700)),
                      const SizedBox(height: 7),
                      const Text('Tạo màu sắc và ánh sáng thật riêng.',
                          style:
                              TextStyle(color: Colors.white60, fontSize: 12)),
                      const SizedBox(height: 14),
                      Row(children: [
                        FilledButton.icon(
                            onPressed: picker,
                            icon: const Icon(Icons.arrow_upward_rounded,
                                size: 17),
                            label: const Text('Chọn ảnh'),
                            style: FilledButton.styleFrom(
                                backgroundColor: pink, foregroundColor: bg)),
                        const SizedBox(width: 10),
                        IconButton.filledTonal(
                            onPressed: () => choose(ImageSource.camera),
                            icon: const Icon(Icons.camera_alt_outlined),
                            tooltip: 'Chụp ảnh'),
                      ]),
                    ])),
          ])));
  Widget editorPage() => Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 2, 12, 8),
          child: Row(children: [
            IconButton(
              onPressed: () => setState(() {
                editing = false;
                _removalTool = null;
                _clearRemovalDraft();
              }),
              icon: const Icon(Icons.arrow_back_rounded),
              tooltip: 'Quay lại',
            ),
            const SizedBox(width: 4),
            const Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Text('Chỉnh ảnh',
                      style:
                          TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                  Text('Lumié Studio',
                      style: TextStyle(fontSize: 11, color: Colors.white54)),
                ])),
            IconButton(
              onPressed: resetEdits,
              icon: const Icon(Icons.restart_alt_rounded),
              tooltip: 'Đặt lại chỉnh sửa',
            ),
            SizedBox(
              height: 40,
              child: FilledButton.icon(
                onPressed: saving || _removalGenerating == true ? null : export,
                icon: saving
                    ? const SizedBox(
                        width: 17,
                        height: 17,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.download_rounded, size: 19),
                label: Text(saving ? 'Đang lưu…' : 'Lưu ảnh'),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  backgroundColor: pink,
                  foregroundColor: bg,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(15)),
                  textStyle: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ]),
        ),
        Expanded(
          child: Container(
            width: double.infinity,
            color: const Color(0xFF100E12),
            child: LayoutBuilder(
                builder: (context, bounds) => Stack(
                      fit: StackFit.expand,
                      children: [
                        ZoomPreview(
                            key: ObjectKey(photoBytes),
                            drawing: _shaping ||
                                _markingRemoval ||
                                _markingHair ||
                                _markingSpots ||
                                editTool == 5,
                            onGestureMode: (pinching) {
                              _pinching = pinching;
                              if (pinching &&
                                  (currentStroke.isNotEmpty ||
                                      _removalStroke != null)) {
                                setState(() {
                                  _removalStroke = null;
                                });
                                _cancelStroke();
                              }
                            },
                            child: Stack(fit: StackFit.expand, children: [
                              if (_showingOriginal)
                                Image.memory(photoBytes!, fit: BoxFit.contain)
                              else
                                _editorPreview(),
                              if (_markingRemoval &&
                                  !saving &&
                                  !_showingOriginal &&
                                  _removalBusy != true)
                                Positioned.fill(
                                    child: _removalGestures(bounds.biggest)),
                              if ((_shaping || editTool == 5 || _markingHair) &&
                                  !saving &&
                                  !_showingOriginal)
                                Positioned.fill(
                                  child: GestureDetector(
                                    behavior: HitTestBehavior.translucent,
                                    dragStartBehavior: _shaping
                                        ? DragStartBehavior.down
                                        : DragStartBehavior.start,
                                    onPanStart: (d) {
                                      final point = _brushPoint(
                                          d.localPosition, bounds.biggest);
                                      if (point == null) return;
                                      setState(() => currentStroke = [point]);
                                    },
                                    onPanUpdate: (d) {
                                      if (currentStroke.isEmpty) return;
                                      final point = _brushPoint(
                                          d.localPosition, bounds.biggest);
                                      if (point != null) {
                                        setState(
                                            () => currentStroke.add(point));
                                        if (_shaping) {
                                          _scheduleAdjustmentPreview();
                                        }
                                      }
                                    },
                                    onPanEnd: (_) => _finishEditorStroke(),
                                    onPanCancel: _cancelStroke,
                                  ),
                                ),
                              if (_markingSpots && !saving && !_showingOriginal)
                                Positioned.fill(
                                  child: GestureDetector(
                                    behavior: HitTestBehavior.translucent,
                                    onTapUp: (event) {
                                      final point = _brushPoint(
                                          event.localPosition, bounds.biggest);
                                      if (point == null ||
                                          _selectedFace >=
                                              faceLandmarks.length) {
                                        return;
                                      }
                                      final face =
                                          _portrait.face(_selectedFace);
                                      _setPortrait(_portrait.withFace(
                                          _selectedFace,
                                          face.copyWith(
                                              spots: List.unmodifiable(
                                                  [...face.spots, point]))));
                                    },
                                  ),
                                ),
                              if (_choosingFace &&
                                  !_markingHair &&
                                  !_markingSpots &&
                                  !_showingOriginal &&
                                  faceLandmarks.length > 1)
                                for (final (index, face)
                                    in faceLandmarks.indexed)
                                  if (_faceBadgePosition(face, bounds.biggest)
                                      case final Offset point)
                                    Positioned(
                                      left: point.dx - 16,
                                      top: point.dy - 16,
                                      child: SizedBox.square(
                                        dimension: 32,
                                        child: IconButton.filledTonal(
                                          tooltip: 'Chọn người ${index + 1}',
                                          onPressed: () =>
                                              _selectPortraitFace(index),
                                          isSelected: index == _selectedFace,
                                          padding: EdgeInsets.zero,
                                          icon: Text('${index + 1}',
                                              style: const TextStyle(
                                                  fontWeight: FontWeight.w700)),
                                        ),
                                      ),
                                    ),
                            ])),
                        Positioned(
                            left: 14,
                            top: 14,
                            child: _showingOriginal
                                ? badge('ẢNH GỐC', Icons.photo_outlined)
                                : badge('BẢN XEM TRƯỚC', Icons.auto_awesome)),
                        if (savedPath != null &&
                            !_showingOriginal &&
                            currentStroke.isEmpty)
                          Positioned(
                              right: 14,
                              top: 14,
                              child:
                                  badge('ĐÃ LƯU', Icons.check_circle_outline)),
                        Positioned.fill(
                          child: PreviewActions(
                            imageBounds: _photoBounds(bounds.biggest),
                            showingOriginal: _showingOriginal,
                            onCompare: () => setState(
                                () => _showingOriginal = !_showingOriginal),
                            onUndo: _editHistory.canUndo ? _undoEdit : null,
                            onRedo: _editHistory.canRedo ? _redoEdit : null,
                          ),
                        ),
                      ],
                    )),
          ),
        ),
        editorPanel(),
      ]);

  Widget editorPanel() => Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(16, 5, 16, 5),
        decoration: const BoxDecoration(
          color: Color(0xFF211D25),
          borderRadius: BorderRadius.vertical(top: Radius.circular(25)),
        ),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          SizedBox(
            height: switch (editTool) {
              14 => 148,
              0 ||
              9 ||
              10 ||
              11 ||
              12 =>
                (editTool == 11 ? personMask == null : faceLandmarks.isEmpty)
                    ? (editTool == 0 || editTool == 10 ? 100 : 60)
                    : editTool == 9 && faceLandmarks.length == 1
                        ? 108
                        : 148,
              3 => _markingRemoval ? 176 : 56,
              2 || 7 => 166,
              8 => null,
              1 => 98,
              4 || 6 => 56,
              13 => 58,
              _ => 128,
            },
            child: switch (editTool) {
              14 => _portraitPanel(PortraitSection.shape),
              0 => _portraitPanel(PortraitSection.skin),
              1 => filterPanel(),
              2 || 7 => AdjustmentPanel(
                  geometry: geometryPanel(),
                  settings: adjustments,
                  onChanged: _setAdjustments,
                  onGestureStart: _editHistory.beginGesture,
                  onGestureEnd: _editHistory.endGesture,
                ),
              3 => erasePanel(),
              4 => effectsPanel(),
              5 => brushPanel(),
              6 => stickerPanel(),
              9 => _portraitPanel(PortraitSection.face),
              10 => _portraitPanel(PortraitSection.makeup),
              11 => _portraitPanel(PortraitSection.body),
              12 => _portraitPanel(PortraitSection.hair),
              13 => _sharpnessPanel(),
              _ => BackgroundPanel(
                  settings: background,
                  hasSubject: personMask != null,
                  detecting: removingBackground,
                  onSeparate: removeBackground,
                  onChange: _setBackground,
                  onChoosePhoto: _chooseBackgroundPhoto,
                  onIdPhoto: _applyIdPhoto,
                  onGestureStart: _editHistory.beginGesture,
                  onGestureEnd: _editHistory.endGesture,
                ),
            },
          ),
          categoryNav(),
        ]),
      );

  Widget categoryNav() {
    const categories = [
      (-1, Icons.auto_awesome_rounded, 'Tự chỉnh AI'),
      (2, Icons.tune_rounded, 'Điều chỉnh'),
      (1, Icons.filter_vintage_outlined, 'Bộ lọc'),
      (0, Icons.face_retouching_natural, 'Làm đẹp'),
      (8, Icons.wallpaper_outlined, 'Chỉnh nền'),
      (13, Icons.details_outlined, 'Làm nét'),
      (9, Icons.face_outlined, 'Khuôn mặt'),
      (11, Icons.accessibility_new, 'Cơ thể'),
      (12, Icons.face_3_outlined, 'Tóc'),
      (3, Icons.auto_fix_off_outlined, 'Xóa'),
      (4, Icons.auto_awesome_outlined, 'Hiệu ứng'),
      (5, Icons.gesture_rounded, 'Cọ'),
      (6, Icons.emoji_emotions_outlined, 'Nhãn dán'),
    ];
    return SizedBox(
      height: 68,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: categories.length,
        separatorBuilder: (_, __) => const SizedBox(width: 3),
        itemBuilder: (context, i) {
          final (index, icon, title) = categories[i];
          if (index == -1) return autoButton();
          return toolButton(index, icon, title);
        },
      ),
    );
  }

  Widget _sharpnessPanel() {
    final strength = adjustments[Adjustment.sharpness];
    void setStrength(double value) {
      if (adjustments[Adjustment.sharpness] == value) return;
      _setAdjustments(adjustments.withBasic(Adjustment.sharpness, value));
    }

    final percent = '${(strength * 100).round()}%';
    return Row(
      children: [
        Expanded(
          child: Semantics(
            label: 'Độ sắc nét',
            child: Slider(
              value: strength,
              divisions: 100,
              label: percent,
              semanticFormatterCallback: (value) => '${(value * 100).round()}%',
              onChanged: setStrength,
              onChangeStart: (_) => _editHistory.beginGesture(),
              onChangeEnd: (_) => _editHistory.endGesture(),
            ),
          ),
        ),
        Text(percent),
        IconButton(
          tooltip: 'Đặt lại độ sắc nét',
          onPressed: strength == 0 ? null : () => setStrength(0),
          icon: const Icon(Icons.restart_alt_rounded),
        ),
      ],
    );
  }

  Widget autoButton() => GestureDetector(
        onTap: autoAdjusting ? null : autoAdjust,
        child: Container(
          width: 78,
          margin: const EdgeInsets.symmetric(horizontal: 2, vertical: 3),
          padding: const EdgeInsets.symmetric(vertical: 3),
          decoration: BoxDecoration(
            color: const Color(0xFF392C43),
            borderRadius: BorderRadius.circular(13),
            border: Border.all(color: pink.withValues(alpha: .65)),
          ),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            autoAdjusting
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child:
                        CircularProgressIndicator(strokeWidth: 2, color: pink),
                  )
                : const ToolArt('AI',
                    icon: Icons.auto_awesome_rounded, size: 34),
            const SizedBox(height: 3),
            const Text(
              'Tự chỉnh AI',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontSize: 9, color: pink, fontWeight: FontWeight.w700),
            ),
          ]),
        ),
      );

  Widget geometryPanel() => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          spacing: 8,
          children: [
            for (final tool in GeometryTool.values)
              ActionChip(
                avatar: Icon(tool.icon, size: 17),
                label: Text(tool.label),
                onPressed: saving ? null : () => _openGeometryTool(tool),
              ),
            if (geometryEdits.isNotEmpty)
              ActionChip(
                avatar: const Icon(Icons.undo, size: 17),
                label: const Text('Hoàn tác điều chỉnh'),
                onPressed: saving
                    ? null
                    : () => _applyEdit(() => geometryEdits.removeLast()),
              ),
          ],
        ),
      );

  Future<void> _openGeometryTool(GeometryTool tool) async {
    final source = photoBytes;
    final size = editedSize;
    final preview = _editorPreview();
    final edit = await Navigator.of(context).push<GeometryEdit>(
      MaterialPageRoute(
        builder: (_) => GeometryPage(
          tool: tool,
          size: size,
          preview: preview,
        ),
      ),
    );
    if (!mounted || edit == null || source != photoBytes) return;
    _applyEdit(() => geometryEdits.add(edit));
  }

  void _selectPortraitFace(int index) {
    if (index == _selectedFace) return;
    setState(() {
      _selectedPortraitFace = index;
      currentStroke = [];
    });
  }

  void _setPortrait(PortraitEdits settings) {
    _applyEdit(() => _portraitEdits = settings, continuous: true);
    _scheduleAdjustmentPreview();
  }

  Widget _shapeControls() => Column(children: [
        Row(children: [
          const Text('Cỡ vùng', style: TextStyle(fontSize: 12)),
          Expanded(
              child: Slider(
                  value: _shapeRadius,
                  min: .035,
                  max: .32,
                  onChanged: (value) => setState(() => _shapeRadius = value))),
          Text('${(_shapeRadius * 100).round()}%'),
        ]),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          for (final shrink in [false, true])
            Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: ChoiceChip(
                    visualDensity: VisualDensity.compact,
                    label: Text(shrink ? 'Co' : 'Kéo'),
                    selected: shrink == _shrink,
                    onSelected: (_) => setState(() => _shrink = shrink))),
          IconButton(
              tooltip: 'Đặt lại hình dáng',
              icon: const Icon(Icons.restart_alt),
              onPressed: _portrait.shapes.isEmpty
                  ? null
                  : () => _setPortrait(_portrait.copyWith(shapes: const []))),
        ]),
        Flexible(
            child: FittedBox(
                child: Text(
                    _shrink
                        ? 'Vuốt ra xa điểm chạm để co vùng ảnh về tâm'
                        : 'Chạm và kéo vùng ảnh theo hướng ngón tay',
                    style:
                        const TextStyle(fontSize: 11, color: Colors.white70)))),
      ]);

  Widget _portraitPanel(PortraitSection section) => PortraitPanel(
        key: ValueKey(section),
        section: section,
        shapeControls: _shaping ? _shapeControls() : null,
        onShape: () => setState(() {
          _spotBrush = false;
          _showingOriginal = false;
          editTool = 14;
        }),
        onBeautyChanged: (makeup) => setState(() {
          _spotBrush = false;
          editTool = makeup ? 10 : 0;
        }),
        edits: _portrait,
        faceCount: faceLandmarks.length,
        selectedFace: _selectedFace,
        detecting: section == PortraitSection.body
            ? removingBackground
            : analyzingFace,
        hasSubject: personMask != null,
        onDetect:
            section == PortraitSection.body ? _detectSubject : analyzeFace,
        onFaceSelected: _selectPortraitFace,
        onChanged: _setPortrait,
        onGestureStart: _editHistory.beginGesture,
        onGestureEnd: _editHistory.endGesture,
        hairBrushAdds: _hairBrushAdds,
        markingSpots: _markingSpots,
        defaultSmoothing: softness,
        onToggleSpots: () => setState(() {
          _spotBrush = !_spotBrush;
          _showingOriginal = false;
        }),
        onHairBrush: (adds) => setState(() {
          _hairBrushAdds = adds;
          _showingOriginal = false;
          currentStroke = [];
        }),
      );

  Widget erasePanel() => SingleChildScrollView(
        scrollDirection: _markingRemoval ? Axis.vertical : Axis.horizontal,
        child: _markingRemoval
            ? _removalControls()
            : Center(
                child: Row(
                  spacing: 8,
                  children: [
                    actionChip('Xóa đối tượng', Icons.auto_fix_high_rounded,
                        () => setState(() => _removalTool = RemovalTool.brush)),
                    actionChip(
                        'Xóa người',
                        Icons.person_remove_alt_1_rounded,
                        () =>
                            setState(() => _removalTool = RemovalTool.person)),
                    actionChip('Chỉnh nền', Icons.wallpaper_rounded,
                        () => setState(() => editTool = 8)),
                    actionChip(
                        'Xóa nét cọ', Icons.gesture_rounded, _clearBrush),
                    actionChip('Xóa nhãn dán', Icons.emoji_emotions_outlined,
                        () => _setSticker(null)),
                    actionChip('Xóa toàn bộ chỉnh sửa',
                        Icons.delete_outline_rounded, resetEdits),
                  ],
                ),
              ),
      );

  Widget _removalControls() {
    final busy = _removalBusy == true;
    final generating = _removalGenerating == true;
    final canApply = !saving &&
        !busy &&
        !generating &&
        _removalStroke == null &&
        _removalOverlay?.bytes != null &&
        _removalOverlay?.coversImage != true;
    final instruction = switch (_removalTool) {
      _ when generating =>
        'AI đang tái tạo nền. Lần đầu cần tải mô hình (~62 MB).',
      _ when busy => 'Đang chuẩn bị vùng chọn…',
      _ when _removalOverlay?.coversImage == true =>
        'Hãy chừa lại vùng nền để lấp chỗ trống.',
      RemovalTool.person => 'Chạm vào người cần xóa.',
      RemovalTool.subtract => 'Tô lên phần muốn giữ lại.',
      _ => 'Tô kín đối tượng cần xóa.',
    };

    return Column(
      children: [
        if (_removalTool != RemovalTool.person)
          Row(
            children: [
              const Text('Cỡ cọ', style: TextStyle(fontSize: 12)),
              Expanded(
                child: Slider(
                  value: _removalDiameter,
                  min: .015,
                  max: .24,
                  onChanged: busy || saving || _removalStroke != null
                      ? null
                      : (value) =>
                          setState(() => _removalBrushDiameter = value),
                ),
              ),
            ],
          ),
        SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              spacing: 6,
              children: [
                for (final (tool, label) in [
                  (RemovalTool.brush, 'Tô vùng'),
                  (RemovalTool.person, 'Chọn người'),
                  (RemovalTool.subtract, 'Bớt vùng'),
                ])
                  ChoiceChip(
                    label: Text(label, style: const TextStyle(fontSize: 11)),
                    selected: _removalTool == tool,
                    onSelected: busy || saving
                        ? null
                        : (_) => setState(() {
                              _removalTool = tool;
                              _removalStroke = null;
                            }),
                  ),
              ],
            )),
        Text(instruction,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white70, fontSize: 12)),
        Wrap(
          spacing: 4,
          alignment: WrapAlignment.center,
          children: [
            TextButton(
              onPressed: () => setState(() {
                _removalTool = null;
                _clearRemovalDraft();
              }),
              child: const Text('Đóng'),
            ),
            TextButton(
              onPressed: _removalMarks?.isNotEmpty == true
                  ? () => setState(_clearRemovalDraft)
                  : null,
              child: const Text('Bỏ chọn'),
            ),
            FilledButton(
              onPressed: canApply ? _applyRemoval : null,
              child: const Text('Xóa bằng AI'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _removalGestures(Size viewport) {
    final choosingPerson = _removalTool == RemovalTool.person;
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      // Selection needs the actual pointer location in the image.
      excludeFromSemantics: true,
      dragStartBehavior: DragStartBehavior.down,
      onTapUp: (event) {
        final point = _brushPoint(event.localPosition, viewport);
        if (point == null) return;
        if (choosingPerson) {
          unawaited(_choosePersonForRemoval(point));
        } else {
          _addRemovalStroke([point]);
        }
      },
      onPanStart: choosingPerson
          ? null
          : (event) {
              final point = _brushPoint(event.localPosition, viewport);
              if (point != null) setState(() => _removalStroke = [point]);
            },
      onPanUpdate: choosingPerson
          ? null
          : (event) {
              final point = _brushPoint(event.localPosition, viewport);
              if (point != null && _removalStroke != null) {
                setState(() => _removalStroke!.add(point));
              }
            },
      onPanEnd: choosingPerson
          ? null
          : (_) {
              final stroke = _removalStroke;
              if (stroke != null) _addRemovalStroke(stroke);
            },
      onPanCancel:
          choosingPerson ? null : () => setState(() => _removalStroke = null),
    );
  }

  int _advanceRemovalRevision() =>
      _removalRevision = (_removalRevision ?? 0) + 1;

  void _clearRemovalDraft() {
    _advanceRemovalRevision();
    _removalMarks = null;
    _removalStroke = null;
    _removalOverlay = null;
    _removalBusy = false;
  }

  void _addRemovalStroke(List<Offset> stroke) {
    unawaited(_addRemovalMark(RemovalStroke(
      List.unmodifiable(stroke),
      _removalDiameter,
      add: _removalTool != RemovalTool.subtract,
    )));
  }

  Future<void> _addRemovalMark(RemovalMark mark) async {
    final size = sourceSize!;
    final marks = [...?_removalMarks, mark];
    final revision = _advanceRemovalRevision();
    setState(() {
      _removalStroke = null;
      _removalBusy = true;
    });
    try {
      final overlay = await compute(
          previewRemoval, (size: size, selection: RemovalSelection(marks)));
      if (!mounted || _removalRevision != revision) return;
      setState(() {
        _removalMarks = marks;
        _removalOverlay = overlay;
      });
    } catch (_) {
      if (mounted && _removalRevision == revision) {
        _removalMessage('Không thể hiển thị vùng chọn.');
      }
    } finally {
      if (mounted && _removalRevision == revision) {
        setState(() => _removalBusy = false);
      }
    }
  }

  Future<void> _choosePersonForRemoval(Offset point) async {
    if (_removalBusy == true || removingBackground) return;
    final revision = _advanceRemovalRevision();
    final portrait = _portrait;
    setState(() => _removalBusy = true);
    try {
      await Future.wait([
        _detectSubject(),
        if (faceLandmarks.isEmpty) analyzeFace(showNoFaceMessage: false),
      ]);
      final mask = personMask;
      if (!mounted || revision != _removalRevision || mask == null) return;
      final picked = await compute(selectVisiblePersonForRemoval, (
        mask: mask,
        point: point,
        faces: faceLandmarks,
        edits: portrait,
      ));
      if (!mounted || revision != _removalRevision) return;
      if (picked.selection case final RemovalPerson person) {
        await _addRemovalMark(person);
      } else {
        _removalMessage(picked.overlapping
            ? 'Hai người nằm sát nhau. Hãy dùng cọ để chọn riêng người cần xóa.'
            : 'Chưa chọn được người. Hãy chạm vào thân người hoặc dùng cọ.');
      }
    } catch (_) {
      if (mounted && revision == _removalRevision) {
        _removalMessage('Không thể chọn người. Bạn có thể dùng cọ để tô vùng.');
      }
    } finally {
      if (mounted && revision == _removalRevision) {
        setState(() => _removalBusy = false);
      }
    }
  }

  void _removalMessage(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _applyRemoval() async {
    final marks = _removalMarks;
    final source = photoBytes;
    if (marks == null ||
        source == null ||
        _removalBusy == true ||
        _removalGenerating == true ||
        saving) {
      return;
    }
    final revision = _advanceRemovalRevision();
    final editRevision = _editRevision;
    final selection = RemovalSelection(List.unmodifiable(marks));
    setState(() {
      _removalGenerating = true;
      _removalBusy = true;
    });

    bool isCurrent() =>
        mounted &&
        _removalRevision == revision &&
        _editRevision == editRevision;
    try {
      final prepared = await compute(prepareEditorInpainting, (
        bytes: source,
        portrait: (
          landmarks: faceLandmarks,
          edits: _portrait,
          smoothing: softness
        ),
        mask: personMask,
        removals: _removals,
        selection: selection,
      ));
      if (!isCurrent()) return;
      final output = await runInpainting(prepared.tensor);
      if (!isCurrent()) return;
      final patch = await compute(
          encodeInpainting, (bounds: prepared.bounds, rgb: output));
      if (!isCurrent()) return;

      _applyEdit(() {
        _committedRemovals = List.unmodifiable([
          ..._removals,
          RemovalSelection(selection.marks, patch: patch),
        ]);
        _clearRemovalDraft();
      });
      _scheduleAdjustmentPreview();
    } catch (error) {
      if (isCurrent()) {
        debugPrint('AI inpainting failed: $error');
        _removalMessage(
            'AI chưa thể tái tạo nền. Hãy kiểm tra kết nối rồi thử lại.');
      }
    } finally {
      if (mounted) {
        setState(() {
          _removalGenerating = false;
          if (_removalRevision == revision) _removalBusy = false;
        });
      }
    }
  }

  Widget effectsPanel() => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          spacing: 8,
          children: [
            actionChip('Glow', Icons.flare_rounded,
                () => _selectPreset(4, smoothing: .15)),
            actionChip('Mơ màng', Icons.cloud_outlined,
                () => _selectPreset(3, smoothing: .55)),
            actionChip('Tươi sáng', Icons.wb_sunny_outlined,
                () => _selectPreset(2, brightness: .15)),
            actionChip('Nguyên bản', Icons.filter_none_rounded,
                () => _selectPreset(0, smoothing: 0)),
          ],
        ),
      );

  void _clearBrush() {
    if (brushStrokes.isEmpty) return;
    _applyEdit(() {
      brushStrokes.clear();
      currentStroke = [];
    });
  }

  void _setSticker(String? value) {
    if (sticker == value) return;
    _applyEdit(() => sticker = value);
  }

  Widget brushPanel() => Column(children: [
        const SizedBox(height: 3),
        Slider(
          value: brushSize,
          min: .004,
          max: .03,
          onChangeStart: (_) => _editHistory.beginGesture(),
          onChangeEnd: (_) => _editHistory.endGesture(),
          onChanged: (v) {
            if (brushSize == v) return;
            if (brushStrokes.isEmpty) {
              setState(() => brushSize = v);
            } else {
              _applyEdit(() => brushSize = v, continuous: true);
            }
          },
        ),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          for (final color in [
            Colors.white,
            pink,
            const Color(0xFFFFD166),
            const Color(0xFF91D7C1),
            const Color(0xFFB9A1FF)
          ])
            GestureDetector(
              onTap: () {
                if (brushColor == color) return;
                if (brushStrokes.isEmpty) {
                  setState(() => brushColor = color);
                } else {
                  _applyEdit(() => brushColor = color);
                }
              },
              child: Container(
                width: 27,
                height: 27,
                margin: const EdgeInsets.symmetric(horizontal: 6),
                decoration: BoxDecoration(
                  color: color,
                  shape: BoxShape.circle,
                  border: Border.all(
                      color:
                          brushColor == color ? Colors.white : Colors.white24,
                      width: brushColor == color ? 3 : 1),
                ),
              ),
            ),
          IconButton(
            onPressed: brushStrokes.isEmpty ? null : _clearBrush,
            icon: const Icon(Icons.delete_outline, size: 19),
            tooltip: 'Xóa nét vẽ',
          ),
        ]),
        const Text('Chạm và kéo trên ảnh để vẽ',
            style: TextStyle(color: Colors.white38, fontSize: 10)),
      ]);

  Widget stickerPanel() => SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        spacing: 8,
        children: [
          for (final word in ['LOVE', 'XOXO', 'WOW', 'SMILE'])
            ChoiceChip(
              label: Text(word),
              selected: sticker == word,
              onSelected: (_) => _setSticker(word),
              selectedColor: pink.withValues(alpha: .24),
            ),
          if (sticker != null)
            IconButton(
                onPressed: () => _setSticker(null),
                icon: const Icon(Icons.close_rounded),
                tooltip: 'Xóa nhãn dán'),
        ],
      ));

  Widget actionChip(String label, IconData icon, VoidCallback onTap) =>
      ActionChip(
        avatar: Icon(icon, size: 17, color: pink),
        label: Text(label, style: const TextStyle(fontSize: 11)),
        onPressed: onTap,
        backgroundColor: const Color(0xFF302A34),
        side: BorderSide(color: Colors.white.withValues(alpha: .08)),
      );

  Widget toolButton(int index, IconData icon, String title) {
    final selected = editTool == index ||
        (index == 0 && (editTool == 10 || _shaping)) ||
        (index == 2 && editTool == 7);
    return GestureDetector(
      onTap: () {
        setState(() {
          if (index != editTool) {
            currentStroke = [];
            _spotBrush = false;
            _hairBrushAdds = null;
            _removalTool = null;
            _clearRemovalDraft();
          }
          editTool = index;
        });
        if (_choosingFace && faceLandmarks.isEmpty && !analyzingFace) {
          unawaited(analyzeFace(showNoFaceMessage: false));
        }
      },
      child: Container(
        width: title.length > 6 ? 78 : 65,
        margin: const EdgeInsets.symmetric(horizontal: 2, vertical: 3),
        padding: const EdgeInsets.symmetric(vertical: 3),
        decoration: BoxDecoration(
          color: selected ? pink.withValues(alpha: .13) : Colors.transparent,
          borderRadius: BorderRadius.circular(13),
          border: Border.all(
              color: selected ? pink.withValues(alpha: .45) : Colors.white10),
        ),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          ToolArt(
              const {
                    0: 'skin.smooth',
                    9: 'Khuôn mặt|Thon thả',
                    11: 'body.waist',
                    12: 'hair.shine'
                  }[index] ??
                  title,
              icon: const {0, 9, 11, 12}.contains(index) ? null : icon,
              size: 34),
          const SizedBox(height: 3),
          Text(title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontSize: 9,
                  color: selected ? pink : Colors.white70,
                  fontWeight: FontWeight.w600)),
        ]),
      ),
    );
  }

  Widget filterPanel() => FilterPreviews(
        photo: sourcePreviewBytes ?? photoBytes!,
        names: names,
        matrices: _filterMatrices,
        selected: filter,
        onSelected: _selectPreset,
      );

  void resetEdits() {
    if (saving) return;
    if (geometryEdits.isEmpty &&
        filter == 0 &&
        identical(adjustments, const AdjustmentSettings()) &&
        softness == 0 &&
        identical(_portrait, const PortraitEdits()) &&
        brushStrokes.isEmpty &&
        sticker == null &&
        personMask == null &&
        _removals.isEmpty) {
      setState(_clearRemovalDraft);
      return;
    }
    _applyEdit(() {
      geometryEdits.clear();
      filter = 0;
      adjustments = const AdjustmentSettings();
      _previewRestoreRevision++;
      adjustmentPreviewBytes = null;
      softness = 0;
      _portraitEdits = null;
      _selectedPortraitFace = null;
      _hairBrushAdds = null;
      _spotBrush = false;
      brushStrokes.clear();
      currentStroke = [];
      sticker = null;
      personMask = null;
      background = const BackgroundSettings();
      _committedRemovals = null;
      _clearRemovalDraft();
    });
    _scheduleAdjustmentPreview();
  }

  Rect _photoBounds(Size viewport) {
    final fitted =
        applyBoxFit(BoxFit.contain, editedSize.logicalSize, viewport);
    return Alignment.center
        .inscribe(fitted.destination, Offset.zero & viewport);
  }

  Offset? _brushPoint(Offset position, Size viewport) {
    if (_pinching) return null;
    final size = editedSize;
    final area = _photoBounds(viewport);
    if (!area.contains(position)) return null;
    var point = size.point(Offset(
      (position.dx - area.left) / area.width,
      (position.dy - area.top) / area.height,
    ));
    for (final edit in geometryEdits.reversed) {
      point = edit.sourcePoint(point);
      if (!(Offset.zero & edit.input.logicalSize).contains(point)) return null;
    }
    return sourceSize!.normalize(point);
  }

  Offset? _faceBadgePosition(List<Offset> face, Size viewport) {
    final area = _photoBounds(viewport);
    var point = sourceSize!.point(Offset(face[10].dx, face[10].dy - .018));
    for (final edit in geometryEdits) {
      point = MatrixUtils.transformPoint(edit.forward, point);
      if (!(Offset.zero & edit.output.logicalSize).contains(point)) return null;
    }
    final normalized = editedSize.normalize(point);
    return Offset(area.left + normalized.dx * area.width,
        area.top + normalized.dy * area.height);
  }

  void _finishEditorStroke() {
    if (currentStroke.length < 2) {
      setState(() => currentStroke = []);
      return;
    }
    if (_shaping) {
      final next = _previewPortrait;
      _applyEdit(() {
        _portraitEdits = next;
        currentStroke = [];
      });
      _scheduleAdjustmentPreview();
      return;
    }
    final adds = _hairBrushAdds;
    if (_markingHair && adds != null) {
      final face = _portrait.face(_selectedFace);
      _applyEdit(() {
        _portraitEdits = _portrait.withFace(
            _selectedFace,
            face.copyWith(hairStrokes: [
              ...face.hairStrokes,
              HairStroke(List.unmodifiable(currentStroke), add: adds),
            ]));
        currentStroke = [];
      });
      _scheduleAdjustmentPreview();
    } else {
      _applyEdit(() {
        brushStrokes.add(currentStroke);
        currentStroke = [];
      });
    }
  }

  double get _hairGuideWidth {
    if (_selectedFace >= faceLandmarks.length) return sourceSize!.width * .03;
    final face = faceLandmarks[_selectedFace];
    final width = (face[234].dx - face[454].dx).abs() * sourceSize!.width;
    return math.max(4, width * .17);
  }

  Widget _editorPreview() {
    final saved = result;
    if (saved != null &&
        currentStroke.isEmpty &&
        !_markingHair &&
        !_markingRemoval) {
      return Image.memory(saved, fit: BoxFit.contain, gaplessPlayback: true);
    }
    return GeometryPreview(
      sourceSize: sourceSize!,
      edits: List.of(geometryEdits),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image.memory(
            adjustmentPreviewBytes ?? photoBytes!,
            fit: BoxFit.fill,
            gaplessPlayback: true,
            filterQuality: FilterQuality.medium,
          ),
          if (_shaping && currentStroke.isNotEmpty)
            CustomPaint(
                painter: ShapeGuide(
                    _shrink ? currentStroke.first : currentStroke.last,
                    _shapeRadius)),
          if (brushStrokes.isNotEmpty ||
              (currentStroke.isNotEmpty && !_markingHair && !_shaping))
            CustomPaint(
              painter: BrushPainter(
                strokes: [
                  ...brushStrokes,
                  if (currentStroke.isNotEmpty && !_markingHair && !_shaping)
                    currentStroke,
                ],
                color: brushColor,
                strokeWidth: math.max(2, sourceSize!.width * brushSize),
              ),
            ),
          if (_markingHair)
            for (final adds in [true, false])
              CustomPaint(
                painter: BrushPainter(
                  strokes: [
                    for (final stroke
                        in _portrait.face(_selectedFace).hairStrokes)
                      if (stroke.add == adds) stroke.points,
                    if (_hairBrushAdds == adds && currentStroke.isNotEmpty)
                      currentStroke,
                  ],
                  color: (adds ? pink : Colors.lightBlueAccent)
                      .withValues(alpha: .58),
                  strokeWidth: _hairGuideWidth,
                ),
              ),
          if (_markingRemoval && _removalOverlay?.bytes != null)
            Image.memory(
              _removalOverlay!.bytes!,
              fit: BoxFit.fill,
              gaplessPlayback: true,
            ),
          if (_markingRemoval)
            if (_removalStroke case final List<Offset> stroke)
              CustomPaint(
                painter: BrushPainter(
                  strokes: [stroke],
                  color: (_removalTool == RemovalTool.subtract
                          ? Colors.lightBlueAccent
                          : pink)
                      .withValues(alpha: .58),
                  strokeWidth: math.min(sourceSize!.width, sourceSize!.height) *
                      _removalDiameter,
                ),
              ),
          if (sticker != null)
            Positioned(
              left: 0,
              right: 0,
              bottom: sourceSize!.height * .16,
              child: Text(
                sticker!,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: sourceSize!.width * .048,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 2,
                  color: Colors.white,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget badge(String text, IconData icon) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
          color: bg.withValues(alpha: .75),
          borderRadius: BorderRadius.circular(20)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 13, color: pink),
        const SizedBox(width: 5),
        Text(text, style: const TextStyle(fontSize: 9, letterSpacing: 1.1))
      ]));
  Widget slider(String label, double value, ValueChanged<double> changed,
          IconData icon,
          {double minValue = -1}) =>
      Row(children: [
        Icon(icon, size: 15, color: Colors.white60),
        const SizedBox(width: 8),
        SizedBox(
            width: 70,
            child: Text(label,
                style: const TextStyle(fontSize: 11, color: Colors.white70))),
        Expanded(
            child: Slider(
                value: value,
                min: minValue,
                max: 1,
                onChangeStart: (_) => _editHistory.beginGesture(),
                onChangeEnd: (_) => _editHistory.endGesture(),
                onChanged: changed)),
        SizedBox(
            width: 28,
            child: Text((value * 100).round().toString(),
                style: const TextStyle(color: Colors.white38, fontSize: 10)))
      ]);
  Widget feature(IconData icon, String title, String subtitle) => Expanded(
        child: Container(
          height: 76,
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
              color: panel, borderRadius: BorderRadius.circular(16)),
          child: Row(children: [
            Icon(icon, size: 19, color: pink),
            const SizedBox(width: 8),
            Expanded(
                child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: const TextStyle(
                        fontSize: 11, fontWeight: FontWeight.w700)),
                Text(subtitle,
                    style:
                        const TextStyle(fontSize: 9, color: Color(0x73FFFFFF))),
              ],
            )),
          ]),
        ),
      );
}

class BrushPainter extends CustomPainter {
  const BrushPainter({
    required this.strokes,
    required this.color,
    required this.strokeWidth,
  });

  final List<List<Offset>> strokes;
  final Color color;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    for (final stroke in strokes) {
      if (stroke.isEmpty) continue;
      final path = Path()
        ..moveTo(stroke.first.dx * size.width, stroke.first.dy * size.height);
      for (final point in stroke.skip(1)) {
        path.lineTo(point.dx * size.width, point.dy * size.height);
      }
      if (stroke.length == 1) {
        canvas.drawCircle(
          Offset(stroke.first.dx * size.width, stroke.first.dy * size.height),
          strokeWidth / 2,
          paint..style = PaintingStyle.fill,
        );
        paint.style = PaintingStyle.stroke;
      } else {
        canvas.drawPath(path, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant BrushPainter oldDelegate) => true;
}

class ShapeGuide extends CustomPainter {
  const ShapeGuide(this.center, this.radius);
  final Offset center;
  final double radius;
  @override
  void paint(Canvas canvas, Size size) {
    final point = Offset(center.dx * size.width, center.dy * size.height);
    final width = size.shortestSide * .004;
    final pen = Paint()..style = PaintingStyle.stroke;
    canvas.drawCircle(
        point,
        radius * size.shortestSide,
        pen
          ..color = Colors.black38
          ..strokeWidth = width * 2);
    canvas.drawCircle(
        point,
        radius * size.shortestSide,
        pen
          ..color = Colors.white
          ..strokeWidth = width);
  }

  @override
  bool shouldRepaint(ShapeGuide oldDelegate) =>
      oldDelegate.center != center || oldDelegate.radius != radius;
}
