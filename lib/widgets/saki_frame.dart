import 'package:flutter/material.dart';
import '../theme/saki_theme.dart';

/// Builds the futuristic chamfered path (45-degree cut at top-right & bottom-left).
Path buildSakiChamferPath(Size size, double cut) {
  final c = cut.clamp(0.0, size.shortestSide / 2);
  return Path()
    ..moveTo(0, 0)
    ..lineTo(size.width - c, 0)
    ..lineTo(size.width, c)
    ..lineTo(size.width, size.height)
    ..lineTo(c, size.height)
    ..lineTo(0, size.height - c)
    ..close();
}

/// Builds a top-aligned hanging HUD tab path (flat top edge flush with header rail,
/// futuristic 45-degree chamfer at bottom-left corner).
Path buildSakiDropTabPath(Size size, double cut) {
  final c = cut.clamp(0.0, size.shortestSide / 2);
  return Path()
    ..moveTo(0, 0)
    ..lineTo(size.width, 0)
    ..lineTo(size.width, size.height)
    ..lineTo(c, size.height)
    ..lineTo(0, size.height - c)
    ..close();
}

class _SakiDropTabPainter extends CustomPainter {
  final double cut;
  final Color fillColor;
  final Color borderColor;
  final Color glowColor;
  final double strokeWidth;
  final double glowBlur;

  const _SakiDropTabPainter({
    required this.cut,
    required this.fillColor,
    required this.borderColor,
    required this.glowColor,
    required this.strokeWidth,
    required this.glowBlur,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final path = buildSakiDropTabPath(size, cut);

    final glowPaint = Paint()
      ..color = glowColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth + 2.2
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, glowBlur);
    canvas.drawPath(path, glowPaint);

    final fillPaint = Paint()
      ..color = fillColor
      ..style = PaintingStyle.fill;
    canvas.drawPath(path, fillPaint);

    final strokePaint = Paint()
      ..color = borderColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    canvas.drawPath(path, strokePaint);
  }

  @override
  bool shouldRepaint(covariant _SakiDropTabPainter oldDelegate) {
    return cut != oldDelegate.cut ||
        fillColor != oldDelegate.fillColor ||
        borderColor != oldDelegate.borderColor ||
        glowColor != oldDelegate.glowColor ||
        strokeWidth != oldDelegate.strokeWidth ||
        glowBlur != oldDelegate.glowBlur;
  }
}

/// Top-aligned hanging HUD tab button (Option B stepped drop-tab design).
class SakiDropTabButton extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final double width;
  final double height;
  final double cut;
  final double bottomPadding;

  const SakiDropTabButton({
    super.key,
    required this.child,
    required this.width,
    required this.height,
    this.onTap,
    this.cut = 8,
    this.bottomPadding = 7,
  });

  @override
  State<SakiDropTabButton> createState() => _SakiDropTabButtonState();
}

class _SakiDropTabButtonState extends State<SakiDropTabButton> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed == value) return;
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final borderColor =
        _pressed ? SakiColors.highlightBorder : SakiColors.accentCyan;
    final fillColor =
        _pressed ? SakiColors.highlightFill : SakiColors.bgSurface;
    final glowColor = _pressed
        ? SakiColors.accentCyan.withValues(alpha: 0.55)
        : SakiColors.glowCyan;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _setPressed(true),
      onTapUp: (_) {
        _setPressed(false);
        widget.onTap?.call();
      },
      onTapCancel: () => _setPressed(false),
      child: SizedBox(
        width: widget.width,
        height: widget.height,
        child: CustomPaint(
          painter: _SakiDropTabPainter(
            cut: widget.cut,
            fillColor: fillColor,
            borderColor: borderColor,
            glowColor: glowColor,
            strokeWidth: _pressed ? 1.5 : 1.2,
            glowBlur: _pressed ? 7.0 : 4.5,
          ),
          child: Align(
            alignment: Alignment.bottomCenter,
            child: Padding(
              padding: EdgeInsets.only(bottom: widget.bottomPadding),
              child: DefaultTextStyle.merge(
                style: SakiTypography.uiText(
                  color: _pressed
                      ? SakiColors.highlightBorder
                      : SakiColors.accentCyan,
                ),
                child: widget.child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SakiChamferPainter extends CustomPainter {
  final double cut;
  final Color fillColor;
  final Color borderColor;
  final Color glowColor;
  final double strokeWidth;
  final double glowBlur;

  const _SakiChamferPainter({
    required this.cut,
    required this.fillColor,
    required this.borderColor,
    required this.glowColor,
    required this.strokeWidth,
    required this.glowBlur,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final path = buildSakiChamferPath(size, cut);

    // Subtle outer glow around the sky-blue outline (not overexposed).
    final glowPaint = Paint()
      ..color = glowColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth + 2.2
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, glowBlur);
    canvas.drawPath(path, glowPaint);

    // Uniform surface fill.
    final fillPaint = Paint()
      ..color = fillColor
      ..style = PaintingStyle.fill;
    canvas.drawPath(path, fillPaint);

    // Crisp sky-blue wireframe outline.
    final strokePaint = Paint()
      ..color = borderColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    canvas.drawPath(path, strokePaint);
  }

  @override
  bool shouldRepaint(covariant _SakiChamferPainter oldDelegate) {
    return cut != oldDelegate.cut ||
        fillColor != oldDelegate.fillColor ||
        borderColor != oldDelegate.borderColor ||
        glowColor != oldDelegate.glowColor ||
        strokeWidth != oldDelegate.strokeWidth ||
        glowBlur != oldDelegate.glowBlur;
  }
}

/// Static futuristic sci-fi container with chamfered corners and subtle glow.
class SakiPanel extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double cut;
  final bool highlighted;
  final bool dimmed;

  const SakiPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(12),
    this.cut = 9,
    this.highlighted = false,
    this.dimmed = false,
  });

  @override
  Widget build(BuildContext context) {
    final borderColor = highlighted
        ? SakiColors.highlightBorder
        : (dimmed ? SakiColors.cyanDim : SakiColors.accentCyan);
    final fillColor =
        highlighted ? SakiColors.highlightFill : SakiColors.bgSurface;
    final glowColor = dimmed
        ? Colors.transparent
        : (highlighted
            ? SakiColors.accentCyan.withValues(alpha: 0.55)
            : SakiColors.glowCyan);

    return CustomPaint(
      painter: _SakiChamferPainter(
        cut: cut,
        fillColor: fillColor,
        borderColor: borderColor,
        glowColor: glowColor,
        strokeWidth: highlighted ? 1.5 : 1.2,
        glowBlur: highlighted ? 7.0 : 4.5,
      ),
      child: Padding(
        padding: padding,
        child: child,
      ),
    );
  }
}

/// Interactive sci-fi button that highlights immediately on press.
class SakiButton extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final VoidCallback? onPressStart;
  final VoidCallback? onPressEnd;
  final EdgeInsetsGeometry padding;
  final double cut;
  final bool active;
  final bool enabled;

  const SakiButton({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.onPressStart,
    this.onPressEnd,
    this.padding = const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
    this.cut = 8,
    this.active = false,
    this.enabled = true,
  });

  @override
  State<SakiButton> createState() => _SakiButtonState();
}

class _SakiButtonState extends State<SakiButton> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed == value) return;
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final isHighlighted = widget.enabled && (_pressed || widget.active);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: widget.enabled
          ? (_) {
              _setPressed(true);
              widget.onPressStart?.call();
            }
          : null,
      onTapUp: widget.enabled
          ? (_) {
              _setPressed(false);
              widget.onPressEnd?.call();
              widget.onTap?.call();
            }
          : null,
      onTapCancel: widget.enabled
          ? () {
              _setPressed(false);
              widget.onPressEnd?.call();
            }
          : null,
      onLongPress: widget.enabled && widget.onLongPress != null
          ? () {
              _setPressed(false);
              widget.onPressEnd?.call();
              widget.onLongPress!.call();
            }
          : null,
      child: SakiPanel(
        padding: widget.padding,
        cut: widget.cut,
        highlighted: isHighlighted,
        dimmed: !widget.enabled,
        child: DefaultTextStyle.merge(
          style: SakiTypography.uiText(
            color: widget.enabled
                ? (isHighlighted
                    ? SakiColors.highlightBorder
                    : SakiColors.accentCyan)
                : SakiColors.cyanDim,
          ),
          child: widget.child,
        ),
      ),
    );
  }
}

/// Futuristic chamfered text input.
/// Per spec: user-entered text is pure white (#FFFFFF), and input boxes do NOT
/// flash with press-highlight color on tap.
class SakiInputField extends StatelessWidget {
  final TextEditingController controller;
  final String hintText;
  final int? maxLines;
  final int minLines;
  final ValueChanged<String>? onChanged;
  final TextInputAction? textInputAction;

  const SakiInputField({
    super.key,
    required this.controller,
    required this.hintText,
    this.maxLines = 1,
    this.minLines = 1,
    this.onChanged,
    this.textInputAction,
  });

  @override
  Widget build(BuildContext context) {
    return SakiPanel(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      cut: 8,
      highlighted: false,
      child: TextField(
        controller: controller,
        maxLines: maxLines,
        minLines: minLines,
        onChanged: onChanged,
        textInputAction: textInputAction,
        style: SakiTypography.inputText(),
        cursorColor: SakiColors.accentCyan,
        decoration: InputDecoration(
          isDense: true,
          border: InputBorder.none,
          hintText: hintText,
          hintStyle: SakiTypography.uiText(
            fontSize: 14,
            color: SakiColors.cyanDim,
            glow: false,
          ),
        ),
      ),
    );
  }
}

/// Shows a futuristic confirmation dialog in SAKI Mobile style.
Future<bool> showSakiConfirmDialog({
  required BuildContext context,
  required String title,
  required String message,
  String confirmLabel = '确认',
  String cancelLabel = '取消',
}) async {
  final result = await showDialog<bool>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.78),
    builder: (ctx) {
      return Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        child: SakiPanel(
          padding: const EdgeInsets.all(18),
          cut: 12,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                title,
                style: SakiTypography.uiText(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 1.2,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                message,
                style: SakiTypography.uiText(
                  fontSize: 13,
                  glow: false,
                ),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: SakiButton(
                      onTap: () => Navigator.of(ctx).pop(false),
                      child: Center(child: Text(cancelLabel)),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: SakiButton(
                      onTap: () => Navigator.of(ctx).pop(true),
                      child: Center(child: Text(confirmLabel)),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    },
  );
  return result ?? false;
}

/// Prompts the user for a password (e.g. for encrypting or decrypting a `.saki` file).
/// Returns null if cancelled, or the entered string (may be empty if optional).
Future<String?> showSakiPasswordDialog({
  required BuildContext context,
  required String title,
  required String message,
  String hintText = '输入密码...',
  String confirmLabel = '确认',
}) async {
  final controller = TextEditingController();
  final result = await showDialog<String?>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.8),
    builder: (ctx) {
      return Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        child: SakiPanel(
          padding: const EdgeInsets.all(18),
          cut: 12,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                title,
                style: SakiTypography.uiText(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 1.2,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                message,
                style: SakiTypography.uiText(
                  fontSize: 12,
                  glow: false,
                ),
              ),
              const SizedBox(height: 12),
              SakiPanel(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                cut: 8,
                child: TextField(
                  controller: controller,
                  obscureText: true,
                  autofocus: true,
                  style: SakiTypography.inputText(),
                  cursorColor: SakiColors.accentCyan,
                  decoration: InputDecoration(
                    isDense: true,
                    border: InputBorder.none,
                    hintText: hintText,
                    hintStyle: SakiTypography.uiText(
                      fontSize: 13,
                      color: SakiColors.cyanDim,
                      glow: false,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: SakiButton(
                      onTap: () => Navigator.of(ctx).pop(null),
                      child: const Center(child: Text('取消')),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: SakiButton(
                      onTap: () => Navigator.of(ctx).pop(controller.text),
                      child: Center(child: Text(confirmLabel)),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    },
  );
  controller.dispose();
  return result;
}
