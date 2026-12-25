import 'shape_warp.dart';
import 'dart:typed_data';
import 'dart:ui';

import 'package:image/image.dart' as img;

import '../background_editor/background_engine.dart';
import '../background_editor/background_settings.dart';
import '../face_editor/engines/face_reshape_engine.dart';
import '../geometry_editor/geometry_edit.dart';
import '../removal_editor/inpainting.dart';
import '../removal_editor/object_removal.dart';
import '../removal_editor/removal_selection.dart';
import 'body_reshape.dart';
import 'face_finish.dart';
import 'hair_finish.dart';
import 'portrait_regions.dart';
import 'portrait_settings.dart';

typedef PortraitInput = ({
  List<List<Offset>> landmarks,
  PortraitEdits edits,
  double smoothing,
});

typedef EditorRender<T> = ({
  T photo,
  PortraitInput portrait,
  List<RemovalSelection> removals,
});

Uint8List renderEditorPreview(EditorRender<PhotoPreviewRequest> request) =>
    renderPortraitPreview((photo: request.photo, portrait: request.portrait),
        removals: request.removals);

img.Image renderEditorColors(EditorRender<PhotoColorRequest> request) =>
    renderPortraitColors((photo: request.photo, portrait: request.portrait),
        removals: request.removals);

Uint8List renderPortraitPreview(
    ({PhotoPreviewRequest photo, PortraitInput portrait}) request,
    {List<RemovalSelection> removals = const []}) {
  final photo = request.photo;
  final image = renderPortraitColors((
    photo: (
      image: decodePhoto(photo.bytes),
      adjustments: photo.adjustments,
      preset: photo.preset,
      mask: photo.mask,
      background: photo.background,
    ),
    portrait: request.portrait,
  ), preview: true, removals: removals);
  return (image.hasAlpha ||
          removals.any((selection) => selection.patch != null))
      ? img.encodePng(image, level: 1)
      : img.encodeJpg(image, quality: 93);
}

img.Image renderPortraitColors(
    ({PhotoColorRequest photo, PortraitInput portrait}) request,
    {bool preview = false,
    List<RemovalSelection> removals = const []}) {
  final photo = request.photo;
  final rendered = applyPortrait(photo.image, photo.mask, request.portrait);
  final filled = removeObjects(rendered.image, rendered.mask, removals);
  return renderPhotoColors((
    image: filled.image,
    adjustments: photo.adjustments,
    preset: photo.preset,
    mask: filled.mask,
    background: photo.background,
  ), preview: preview);
}

InpaintingInput prepareEditorInpainting(
    ({
      Uint8List bytes,
      PortraitInput portrait,
      PersonMask? mask,
      List<RemovalSelection> removals,
      RemovalSelection selection,
    }) request) {
  var image = decodePhoto(request.bytes);
  if (image.width > 1600 || image.height > 1600) {
    image = img.copyResize(image,
        width: image.width >= image.height ? 1600 : null,
        height: image.height > image.width ? 1600 : null,
        interpolation: img.Interpolation.average);
  }
  final portrait = applyPortrait(image, request.mask, request.portrait);
  final current =
      removeObjects(portrait.image, portrait.mask, request.removals);
  return prepareInpainting(current.image, request.selection);
}

({img.Image image, PersonMask? mask}) applyPortrait(
    img.Image source, PersonMask? mask, PortraitInput input) {
  if (!input.edits.renders && input.smoothing == 0) {
    return (image: source, mask: mask);
  }
  final channels = source.hasAlpha ? 4 : 3;
  final image = !source.hasPalette &&
          source.numChannels == channels &&
          source.format == img.Format.uint8
      ? source
      : source.convert(format: img.Format.uint8, numChannels: channels);
  for (final (index, landmarks) in input.landmarks.indexed) {
    if (landmarks.length <= 454) continue;
    final face = PortraitFace(landmarks, image);
    final bounds = face.bounds;
    if (bounds.isEmpty) continue;
    final edits = input.edits.face(index);
    if (!edits.renders && input.smoothing == 0) continue;
    if (edits.spots.isNotEmpty) healFaceSpots(image, face, edits.spots);
    finishFace(image, face, edits, input.smoothing, subject: mask);
    finishHair(image, face, edits, mask);
    final warp = Map<String, double>.of(edits.values);
    final bags = edits['skin.bags'];
    if (bags != 0) warp['face.eyeBags'] = bags;
    FaceReshapeEngine.apply(source: image, faces: [landmarks], values: warp);
  }
  final body = mask != null && input.edits.body.isNotEmpty
      ? BodyReshape.render(image, mask, input.edits,
          head: _portraitHeadBounds(input.landmarks))
      : (image: image, mask: mask);
  final shapes = input.edits.shapes;
  return (
    image: warpPhoto(body.image, shapes),
    mask: body.mask == null ? null : warpMask(body.mask!, shapes)
  );
}

// Use the same outline for visual body edits and hit-testing the person mask.
Rect? _portraitHeadBounds(List<List<Offset>> faces) {
  for (final landmarks in faces) {
    if (landmarks.length <= 454) continue;
    final bounds = Region([
      for (final index in FaceReshapeEngine.faceOutline) landmarks[index],
    ]).bounds;
    if (!bounds.isEmpty) return bounds;
  }
  return null;
}

({RemovalPerson? selection, bool overlapping}) selectVisiblePersonForRemoval(
    ({
      PersonMask mask,
      Offset point,
      List<List<Offset>> faces,
      PortraitEdits edits,
    }) request) {
  final mask = BodyReshape.transformMask(request.mask, request.edits,
      head: _portraitHeadBounds(request.faces));
  return pickPersonForRemoval((
    mask: warpMask(mask, request.edits.shapes),
    point: request.point,
    faces: [
      for (final face in request.faces)
        if (face.length > 1) face[1]
    ],
  ));
}
