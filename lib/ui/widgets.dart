import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/tokens.dart';

/* ---------------- 卡片 ---------------- */

class YCard extends StatelessWidget {
  const YCard({
    super.key,
    required this.child,
    this.padding = EdgeInsets.zero,
    this.onTap,
    this.radius = YC.rXl,
  });

  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final card = Container(
      decoration: BoxDecoration(
        color: YC.card,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: YC.line),
        boxShadow: YC.shadowSoft,
      ),
      padding: padding,
      child: child,
    );
    if (onTap == null) return card;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: card,
    );
  }
}

/// 小标题一行：左边名字，右边可点的说明
class SectionTitle extends StatelessWidget {
  const SectionTitle(this.title, {super.key, this.trailing, this.onTrailing});

  final String title;
  final String? trailing;
  final VoidCallback? onTrailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 18, 2, 9),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              letterSpacing: .2,
            ),
          ),
          const Spacer(),
          if (trailing != null)
            GestureDetector(
              onTap: onTrailing,
              behavior: HitTestBehavior.opaque,
              child: Text(
                trailing!,
                style: TextStyle(fontSize: 11.5, color: YC.ink3),
              ),
            ),
        ],
      ),
    );
  }
}

/* ---------------- 二级页头部与按钮 ---------------- */

/// 二级页顶部：圆角返回键 + 小字 + 大标题
class SubHeader extends StatelessWidget {
  const SubHeader({super.key, required this.title, this.kicker});

  final String title;
  final String? kicker;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        GestureDetector(
          onTap: () => Navigator.of(context).maybePop(),
          behavior: HitTestBehavior.opaque,
          child: Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: YC.card,
              borderRadius: BorderRadius.circular(13),
              border: Border.all(color: YC.line),
              boxShadow: YC.shadowSoft,
            ),
            child: Icon(
              Icons.chevron_left_rounded,
              size: 22,
              color: YC.ink,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (kicker != null)
                Text(
                  kicker!,
                  style: TextStyle(
                    fontSize: 11,
                    color: YC.ink3,
                    letterSpacing: .9,
                  ),
                ),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w600,
                  height: 1.2,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// 圆角胶囊按钮：主按钮 sageDeep、幽灵按钮白底描边、danger 红字
class YButton extends StatelessWidget {
  const YButton({
    super.key,
    required this.text,
    this.onTap,
    this.ghost = false,
    this.danger = false,
    this.busy = false,
    this.icon,
  });

  final String text;
  final VoidCallback? onTap;
  final bool ghost;
  final bool danger;
  final bool busy;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null && !busy;
    final bg = ghost ? YC.card : (danger ? YC.danger : YC.sageDeep);
    final fg = ghost ? (danger ? YC.danger : YC.ink2) : Colors.white;
    return GestureDetector(
      onTap: enabled ? onTap : null,
      behavior: HitTestBehavior.opaque,
      child: Opacity(
        opacity: enabled ? 1 : .55,
        child: Container(
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(14),
            border: ghost
                ? Border.all(color: danger ? YC.dangerBorder : YC.line)
                : null,
            boxShadow: ghost
                ? null
                : [
                    BoxShadow(
                      color: YC.buttonShadow,
                      blurRadius: 14,
                      offset: const Offset(0, 6),
                      spreadRadius: -6,
                    ),
                  ],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (busy)
                SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2, color: fg),
                )
              else if (icon != null)
                Icon(icon, size: 16, color: fg),
              if (busy || icon != null) const SizedBox(width: 6),
              Text(
                text,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: fg,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/* ---------------- 环 ---------------- */

class RingProgress extends StatelessWidget {
  const RingProgress({
    super.key,
    required this.size,
    required this.progress,
    required this.stroke,
    required this.color,
    this.track,
    this.child,
    this.round = true,
  });

  final double size;
  final double progress;
  final double stroke;
  final Color color;
  final Color? track;
  final Widget? child;
  final bool round;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _RingPainter(
          progress: progress.clamp(0.0, 1.0),
          stroke: stroke,
          color: color,
          track: track ?? YC.progressTrack,
          round: round,
        ),
        child: Center(child: child),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({
    required this.progress,
    required this.stroke,
    required this.color,
    required this.track,
    required this.round,
  });

  final double progress;
  final double stroke;
  final Color color;
  final Color track;
  final bool round;

  @override
  void paint(Canvas canvas, Size size) {
    final r = (size.shortestSide - stroke) / 2;
    final center = Offset(size.width / 2, size.height / 2);
    final base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..color = track;
    canvas.drawCircle(center, r, base);
    if (progress <= 0) return;
    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = round ? StrokeCap.round : StrokeCap.butt
      ..color = color;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: r),
      -math.pi / 2,
      2 * math.pi * progress,
      false,
      arc,
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.progress != progress || old.color != color || old.stroke != stroke;
}

/* ---------------- 勾选框 ---------------- */

class TaskCheck extends StatelessWidget {
  const TaskCheck({super.key, required this.done, this.onTap});

  final bool done;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        width: 21,
        height: 21,
        decoration: BoxDecoration(
          color: done ? YC.sage : YC.checkBg,
          borderRadius: BorderRadius.circular(7),
          border: Border.all(
            color: done ? YC.sage : YC.checkBorder,
            width: 1.6,
          ),
        ),
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 180),
          opacity: done ? 1 : 0,
          child: const Center(
            child: Icon(Icons.check_rounded, size: 14, color: Colors.white),
          ),
        ),
      ),
    );
  }
}

/* ---------------- 小药丸 ---------------- */

class Pill extends StatelessWidget {
  const Pill(
    this.text, {
    super.key,
    this.color,
    this.background,
  });

  final String text;
  final Color? color;
  final Color? background;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: background ?? YC.oat,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(text, style: TextStyle(fontSize: 11, color: color ?? YC.ink2)),
    );
  }
}

/* ---------------- 空状态 ---------------- */

class EmptyLine extends StatelessWidget {
  const EmptyLine(
    this.text, {
    super.key,
    this.padding = const EdgeInsets.symmetric(vertical: 6),
  });

  final String text;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Text(text, style: TextStyle(fontSize: 10.5, color: YC.ink3)),
    );
  }
}

/* ---------------- Toast ---------------- */

/// 全局 Navigator 的 key：页面 pop 之后还能弹 toast（不然 context 已经失效）
final rootNavKey = GlobalKey<NavigatorState>();

void showToast(BuildContext context, String text) {
  final ctx = rootNavKey.currentContext ?? context;
  final overlay = Overlay.of(ctx, rootOverlay: true);
  late OverlayEntry entry;
  var removed = false;

  void close() {
    if (removed) return;
    removed = true;
    entry.remove();
  }

  entry = OverlayEntry(
    builder: (_) => _ToastLayer(text: text, onDone: close),
  );
  overlay.insert(entry);
}

class _ToastLayer extends StatefulWidget {
  const _ToastLayer({required this.text, required this.onDone});

  final String text;
  final VoidCallback onDone;

  @override
  State<_ToastLayer> createState() => _ToastLayerState();
}

class _ToastLayerState extends State<_ToastLayer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
  )..forward();

  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(const Duration(milliseconds: 1900), () async {
      if (!mounted) return;
      await _c.reverse();
      if (mounted) widget.onDone();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottom = 100 + MediaQuery.paddingOf(context).bottom;
    return Positioned(
      left: 0,
      right: 0,
      bottom: bottom,
      child: IgnorePointer(
        child: FadeTransition(
          opacity: _c,
          child: SlideTransition(
            position: Tween(
              begin: const Offset(0, .3),
              end: Offset.zero,
            ).animate(CurvedAnimation(parent: _c, curve: Curves.easeOutCubic)),
            child: Center(
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 40),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: YC.toastBg,
                  borderRadius: BorderRadius.circular(99),
                  boxShadow: [
                    BoxShadow(
                      color: YC.toastShadow,
                      blurRadius: 18,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: Text(
                  widget.text,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    color: YC.toastFg,
                    height: 1.5,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/* ---------------- 虚线分隔 ---------------- */

class DashedDivider extends StatelessWidget {
  const DashedDivider({super.key, this.color});

  final Color? color;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        const dash = 4.0;
        const gap = 4.0;
        final n = (c.maxWidth / (dash + gap)).floor();
        return Row(
          children: List.generate(
            n,
            (_) => Container(
              width: dash,
              height: 1,
              margin: const EdgeInsets.only(right: gap),
              color: color ?? YC.dash,
            ),
          ),
        );
      },
    );
  }
}
