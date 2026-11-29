import 'package:expense_tracker/core/design_system/components/app_button.dart';
import 'package:expense_tracker/core/design_system/components/glass_sheet.dart';
import 'package:expense_tracker/core/design_system/components/pressable_scale.dart';
import 'package:expense_tracker/core/design_system/theme/app_theme.dart';
import 'package:expense_tracker/core/design_system/tokens/app_spacing.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Opens a full color picker: a live preview, presets, a saturation and
/// brightness square, hue and opacity sliders, and a hex field. Returns the
/// chosen color, or `null` if the user closes it.
Future<Color?> showColorPicker(
  BuildContext context, {
  required Color initial,
  List<Color> presets = const [],
  String title = 'Color',
}) => showGlassSheet<Color>(
  context,
  title: title,
  builder: (_) => _ColorPicker(initial: initial, presets: presets),
);

/// "#RRGGBB", or "#AARRGGBB" when not fully opaque.
String colorToHex(Color color) {
  final argb = color.toARGB32();
  final rgb = (argb & 0xFFFFFF).toRadixString(16).padLeft(6, '0');
  final alpha = (argb >> 24) & 0xFF;
  return alpha == 0xFF
      ? '#${rgb.toUpperCase()}'
      : '#${alpha.toRadixString(16).padLeft(2, '0').toUpperCase()}'
            '${rgb.toUpperCase()}';
}

/// Reads "#RGB", "#RRGGBB" or "#AARRGGBB" (the # is optional).
Color? colorFromHex(String input) {
  var hex = input.trim().replaceFirst('#', '');
  if (hex.length == 3) hex = hex.split('').map((c) => '$c$c').join();
  if (hex.length == 6) hex = 'FF$hex';
  if (hex.length != 8) return null;
  final value = int.tryParse(hex, radix: 16);
  return value == null ? null : Color(value);
}

class _ColorPicker extends StatefulWidget {
  const _ColorPicker({required this.initial, required this.presets});

  final Color initial;
  final List<Color> presets;

  @override
  State<_ColorPicker> createState() => _ColorPickerState();
}

class _ColorPickerState extends State<_ColorPicker> {
  late HSVColor _hsv = HSVColor.fromColor(widget.initial);
  late final TextEditingController _hex = TextEditingController(
    text: colorToHex(widget.initial),
  );
  final FocusNode _hexFocus = FocusNode();
  bool _hexInvalid = false;

  Color get _color => _hsv.toColor();

  @override
  void dispose() {
    _hex.dispose();
    _hexFocus.dispose();
    super.dispose();
  }

  void _set(HSVColor hsv) {
    setState(() {
      _hsv = hsv;
      _hexInvalid = false;
    });
    // Keep the hex field in step, except while the user is typing in it.
    if (!_hexFocus.hasFocus) _hex.text = colorToHex(hsv.toColor());
  }

  void _hexChanged(String text) {
    final color = colorFromHex(text);
    setState(() {
      _hexInvalid = color == null;
      if (color != null) _hsv = HSVColor.fromColor(color);
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final styles = context.textStyles;
    final color = _color;

    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Preview
          Row(
            children: [
              Semantics(
                label: 'Preview, ${colorToHex(color)}',
                child: _Checkered(
                  radius: AppRadii.lg,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 120),
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      color: color,
                      borderRadius: BorderRadius.circular(AppRadii.lg),
                      border: Border.all(color: colors.separator),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(colorToHex(color), style: styles.title3),
                    Text(
                      'Opacity ${(_hsv.alpha * 100).round()}%',
                      style: styles.footnote,
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (widget.presets.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.lg),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                for (final preset in widget.presets)
                  _Swatch(
                    color: preset,
                    selected: preset.toARGB32() == color.toARGB32(),
                    onTap: () => _set(HSVColor.fromColor(preset)),
                  ),
              ],
            ),
          ],
          const SizedBox(height: AppSpacing.lg),
          _SaturationValueBox(hsv: _hsv, onChanged: _set),
          const SizedBox(height: AppSpacing.lg),
          _Slider(
            label: 'Hue',
            value: _hsv.hue / 360,
            valueLabel: '${_hsv.hue.round()}°',
            track: const LinearGradient(
              colors: [
                Color(0xFFFF0000),
                Color(0xFFFFFF00),
                Color(0xFF00FF00),
                Color(0xFF00FFFF),
                Color(0xFF0000FF),
                Color(0xFFFF00FF),
                Color(0xFFFF0000),
              ],
            ),
            thumb: HSVColor.fromAHSV(1, _hsv.hue, 1, 1).toColor(),
            onChanged: (v) => _set(_hsv.withHue((v * 360).clamp(0, 360))),
          ),
          const SizedBox(height: AppSpacing.md),
          _Slider(
            label: 'Opacity',
            value: _hsv.alpha,
            valueLabel: '${(_hsv.alpha * 100).round()}%',
            checkered: true,
            track: LinearGradient(
              colors: [color.withValues(alpha: 0), color.withValues(alpha: 1)],
            ),
            thumb: color,
            onChanged: (v) => _set(_hsv.withAlpha(v.clamp(0, 1))),
          ),
          const SizedBox(height: AppSpacing.lg),
          DecoratedBox(
            decoration: BoxDecoration(
              color: colors.backgroundElevated,
              borderRadius: BorderRadius.circular(AppRadii.lg),
              border: Border.all(
                color: _hexInvalid ? colors.expense : colors.separator,
              ),
            ),
            child: TextField(
              controller: _hex,
              focusNode: _hexFocus,
              onChanged: _hexChanged,
              textCapitalization: TextCapitalization.characters,
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp('[#0-9a-fA-F]')),
                LengthLimitingTextInputFormatter(9),
              ],
              style: styles.body,
              decoration: InputDecoration(
                labelText: 'Hex',
                hintText: '#RRGGBB or #AARRGGBB',
                errorText: _hexInvalid ? 'Use #RRGGBB or #AARRGGBB' : null,
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.lg,
                  vertical: AppSpacing.md,
                ),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
          AppButton(
            label: 'Use this color',
            expanded: true,
            color: color.withValues(alpha: 1),
            onPressed: _hexInvalid
                ? null
                : () => Navigator.of(context).pop(color),
          ),
        ],
      ),
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch({
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: selected,
      child: PressableScale(
        onPressed: onTap,
        semanticLabel: colorToHex(color),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            border: Border.all(
              color: selected ? context.colors.label : Colors.transparent,
              width: 3,
            ),
          ),
        ),
      ),
    );
  }
}

/// Saturation left to right, brightness bottom to top, for the current hue.
class _SaturationValueBox extends StatelessWidget {
  const _SaturationValueBox({required this.hsv, required this.onChanged});

  final HSVColor hsv;
  final ValueChanged<HSVColor> onChanged;

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 1.7,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final size = constraints.biggest;
          void pick(Offset p) => onChanged(
            hsv
                .withSaturation((p.dx / size.width).clamp(0, 1))
                .withValue((1 - p.dy / size.height).clamp(0, 1)),
          );
          return Semantics(
            label: 'Saturation and brightness',
            value:
                '${(hsv.saturation * 100).round()}% saturation, '
                '${(hsv.value * 100).round()}% brightness',
            child: GestureDetector(
              onPanDown: (d) => pick(d.localPosition),
              onPanUpdate: (d) => pick(d.localPosition),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(AppRadii.lg),
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: ColoredBox(
                        color: HSVColor.fromAHSV(1, hsv.hue, 1, 1).toColor(),
                      ),
                    ),
                    const Positioned.fill(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [Color(0xFFFFFFFF), Color(0x00FFFFFF)],
                          ),
                        ),
                      ),
                    ),
                    const Positioned.fill(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Color(0x00000000), Color(0xFF000000)],
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      left: hsv.saturation * size.width - 12,
                      top: (1 - hsv.value) * size.height - 12,
                      child: _Thumb(color: hsv.withAlpha(1).toColor()),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// A gradient track with a round thumb, draggable and adjustable with a
/// screen reader (5% a step).
class _Slider extends StatelessWidget {
  const _Slider({
    required this.label,
    required this.value,
    required this.valueLabel,
    required this.track,
    required this.thumb,
    required this.onChanged,
    this.checkered = false,
  });

  final String label;
  final double value;
  final String valueLabel;
  final Gradient track;
  final Color thumb;
  final ValueChanged<double> onChanged;
  final bool checkered;

  @override
  Widget build(BuildContext context) {
    final styles = context.textStyles;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Text(label, style: styles.subheadline)),
            Text(valueLabel, style: styles.footnote),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        Semantics(
          slider: true,
          label: label,
          value: valueLabel,
          increasedValue: label,
          decreasedValue: label,
          onIncrease: () => onChanged((value + 0.05).clamp(0, 1)),
          onDecrease: () => onChanged((value - 0.05).clamp(0, 1)),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              void pick(double dx) => onChanged((dx / width).clamp(0, 1));
              final bar = Container(
                height: 28,
                decoration: BoxDecoration(
                  gradient: track,
                  borderRadius: BorderRadius.circular(AppRadii.pill),
                ),
              );
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onHorizontalDragDown: (d) => pick(d.localPosition.dx),
                onHorizontalDragUpdate: (d) => pick(d.localPosition.dx),
                child: SizedBox(
                  height: 36,
                  child: Stack(
                    alignment: Alignment.centerLeft,
                    children: [
                      if (checkered)
                        _Checkered(radius: AppRadii.pill, child: bar)
                      else
                        bar,
                      Positioned(
                        left: (value * width - 14).clamp(0, width - 28),
                        child: _Thumb(color: thumb, size: 28),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _Thumb extends StatelessWidget {
  const _Thumb({required this.color, this.size = 24});

  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: const Color(0xFFFFFFFF), width: 3),
        boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 6)],
      ),
    );
  }
}

/// A checkerboard behind [child], so transparency is visible.
class _Checkered extends StatelessWidget {
  const _Checkered({required this.child, required this.radius});

  final Widget child;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: CustomPaint(painter: const _CheckerPainter(), child: child),
    );
  }
}

class _CheckerPainter extends CustomPainter {
  const _CheckerPainter();

  @override
  void paint(Canvas canvas, Size size) {
    const cell = 8.0;
    final light = Paint()..color = const Color(0xFFFFFFFF);
    final dark = Paint()..color = const Color(0xFFDDDDDD);
    canvas.drawRect(Offset.zero & size, light);
    for (var y = 0.0; y < size.height; y += cell) {
      for (var x = 0.0; x < size.width; x += cell) {
        if (((x / cell).floor() + (y / cell).floor()).isOdd) {
          canvas.drawRect(Rect.fromLTWH(x, y, cell, cell), dark);
        }
      }
    }
  }

  @override
  bool shouldRepaint(_CheckerPainter oldDelegate) => false;
}
