import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show Uint8List;

class FilterPreviews extends StatelessWidget {
  const FilterPreviews({
    super.key,
    required this.photo,
    required this.names,
    required this.matrices,
    required this.selected,
    required this.onSelected,
  }) : assert(names.length == matrices.length);

  final Uint8List photo;
  final List<String> names;
  final List<List<double>?> matrices;
  final int selected;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final thumbnail = ResizeImage(
      MemoryImage(photo),
      width: 192,
      height: 192,
      policy: ResizeImagePolicy.fit,
    );
    final colors = Theme.of(context).colorScheme;
    return Center(
      child: SizedBox(
        height: 94,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: names.length,
          separatorBuilder: (_, __) => const SizedBox(width: 8),
          itemBuilder: (context, index) {
            final name = names[index];
            final active = index == selected;
            final matrix = matrices[index];
            final image = Image(
              image: thumbnail,
              fit: BoxFit.cover,
              filterQuality: FilterQuality.low,
              excludeFromSemantics: true,
            );
            return Semantics(
              selected: active,
              child: Tooltip(
                message: name,
                excludeFromSemantics: true,
                child: SizedBox(
                  width: 74,
                  child: Material(
                    color: active
                        ? colors.primaryContainer
                        : colors.surfaceContainerHighest,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                      side: BorderSide(
                        color: active ? colors.primary : colors.outlineVariant,
                        width: active ? 2 : 1,
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => onSelected(index),
                      child: Padding(
                        padding: EdgeInsets.all(active ? 2 : 1),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              child: matrix == null
                                  ? image
                                  : ColorFiltered(
                                      colorFilter: ColorFilter.matrix(matrix),
                                      child: image,
                                    ),
                            ),
                            Padding(
                              padding: const EdgeInsets.fromLTRB(4, 4, 4, 3),
                              child: Text(
                                name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: active
                                      ? colors.onPrimaryContainer
                                      : colors.onSurfaceVariant,
                                  fontSize: 10,
                                  fontWeight: active
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
