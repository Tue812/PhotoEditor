import 'package:flutter/material.dart';

typedef EditControl = ({String label, Widget? art, Widget slider});

class ControlStrip extends StatefulWidget {
  const ControlStrip(this.controls, {super.key});
  final List<EditControl> controls;

  @override
  State<ControlStrip> createState() => _ControlStripState();
}

class _ControlStripState extends State<ControlStrip> {
  int index = 0;

  @override
  Widget build(BuildContext context) {
    final active = index < widget.controls.length ? index : 0;
    return LayoutBuilder(builder: (context, bounds) {
      final tall = bounds.maxHeight >= 100;
      final accent = Theme.of(context).colorScheme.primary;
      return Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        SizedBox(
            height: bounds.maxHeight < 80 ? 34 : 44,
            child: KeyedSubtree(
                key: ValueKey(active), child: widget.controls[active].slider)),
        Flexible(
            child: SizedBox(
                height: tall ? 60 : 40,
                child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: widget.controls.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 5),
                    itemBuilder: (context, i) {
                      final item = widget.controls[i];
                      final selected = active == i;
                      return Semantics(
                          selected: selected,
                          button: true,
                          child: Material(
                              color: selected
                                  ? accent.withValues(alpha: .12)
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(12),
                              child: InkWell(
                                  borderRadius: BorderRadius.circular(12),
                                  onTap: () {
                                    setState(() => index = i);
                                    Scrollable.of(context,
                                            axis: Axis.horizontal)
                                        .position
                                        .ensureVisible(
                                            context.findRenderObject()!,
                                            alignment: .5,
                                            duration: const Duration(
                                                milliseconds: 180),
                                            curve: Curves.easeOut);
                                  },
                                  child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 10),
                                      child: Column(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            if (tall && item.art != null)
                                              Flexible(
                                                  child: FittedBox(
                                                      child: item.art)),
                                            Text(item.label,
                                                style: TextStyle(
                                                    fontSize: 11,
                                                    color: selected
                                                        ? accent
                                                        : Colors.white70,
                                                    fontWeight: selected
                                                        ? FontWeight.w600
                                                        : FontWeight.normal)),
                                          ])))));
                    }))),
      ]);
    });
  }
}
