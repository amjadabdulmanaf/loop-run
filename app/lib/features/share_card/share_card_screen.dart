import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../core/downloads.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets/glass_icon_button.dart';
import '../../core/widgets/gradient_action_button.dart';
import '../../data/run_database.dart';
import '../run_tracker/activity_gpx.dart';
import 'loop_mark.dart';
import 'route_art.dart';
import 'share_card.dart';

Future<void> openShareCard(BuildContext context, ActivityDetail detail) {
  return Navigator.of(context).push(PageRouteBuilder(
    transitionDuration: const Duration(milliseconds: 420),
    pageBuilder: (_, __, ___) => ShareCardScreen(detail: detail),
    transitionsBuilder: (_, a, __, child) => FadeTransition(
      opacity: a,
      child: SlideTransition(
        position: Tween(begin: const Offset(0, 0.05), end: Offset.zero)
            .animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)),
        child: child,
      ),
    ),
  ));
}

/// "Flex this loop": preview + options for the share poster, then share or save it as a PNG.
class ShareCardScreen extends StatefulWidget {
  const ShareCardScreen({super.key, required this.detail});

  final ActivityDetail detail;

  @override
  State<ShareCardScreen> createState() => _ShareCardScreenState();
}

class _ShareCardScreenState extends State<ShareCardScreen> {
  final _posterKey = GlobalKey();
  ShareFormat _format = ShareFormat.story;
  ShareAccent _accent = ShareAccent.all.first;
  bool _hideStart = true; // private by default: loops usually start at home
  bool _busy = false;
  late RouteArt _art =
      RouteArt.fromActivity(widget.detail, hideStart: _hideStart);

  void _setHideStart(bool v) {
    HapticFeedback.selectionClick();
    setState(() {
      _hideStart = v;
      _art = RouteArt.fromActivity(widget.detail, hideStart: v);
    });
  }

  /// Renders the poster at 3x (1080 px wide) as PNG bytes.
  Future<Uint8List> _render() async {
    final boundary =
        _posterKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 3);
    try {
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      return data!.buffer.asUint8List();
    } finally {
      image.dispose();
    }
  }

  String get _fileName => activityFileName(widget.detail.activity, ext: 'png');

  Future<void> _run(Future<void> Function(Uint8List png) action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action(await _render());
    } catch (e) {
      _toast('Could not create your poster: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _share() => _run((png) {
        final a = widget.detail.activity;
        return Downloads.shareImage(_fileName, png,
            text:
                'Flexing my ${formatDistance(a.distanceM)} ${a.mode == 'walk' ? 'walk' : 'run'} loop · made with LoopRun');
      });

  Future<void> _save() => _run((png) async {
        final path = await Downloads.saveImage(_fileName, png);
        HapticFeedback.mediumImpact();
        _toast(path != null
            ? 'Saved to $path'
            : 'Could not save here, use Share instead.');
      });

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    return Scaffold(
      body: Padding(
        padding: EdgeInsets.only(top: pad.top + 8, bottom: pad.bottom + 12),
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(children: [
              GlassIconButton(
                  icon: Icons.arrow_back_rounded,
                  onTap: () => Navigator.of(context).pop()),
              const SizedBox(width: 12),
              const LoopMark(color: AppColors.lime, width: 30),
              const SizedBox(width: 10),
              Text('Flex this loop', style: AppText.display(22)),
            ]),
          ),
          const SizedBox(height: 14),
          // Live preview, scaled to fit; the RepaintBoundary keeps the poster's own size.
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Center(
                // One poster at a time (the capture key must be unique), animated on format change.
                child: AnimatedSize(
                  duration: const Duration(milliseconds: 300),
                  curve: Curves.easeOutCubic,
                  child: FittedBox(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(18),
                        boxShadow: [
                          BoxShadow(
                              color: _accent.from.withValues(alpha: 0.18),
                              blurRadius: 40)
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(18),
                        child: RepaintBoundary(
                          key: _posterKey,
                          child: ShareCard(
                            detail: widget.detail,
                            format: _format,
                            accent: _accent,
                            art: _art,
                            hideStart: _hideStart,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          _controls(),
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(children: [
              GlassIconButton(
                tooltip: 'Save to Photos',
                size: 58,
                onTap: _busy ? null : _save,
                child: const Icon(Icons.download_rounded,
                    color: AppColors.textPrimary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: GradientActionButton(
                  label: 'Flex it',
                  icon: Icons.north_east_rounded,
                  loading: _busy,
                  loadingLabel: 'Getting it ready…',
                  onPressed: _share,
                ),
              ),
            ]),
          )
              .animate()
              .fadeIn(delay: 200.ms)
              .slideY(begin: 0.4, end: 0, curve: Curves.easeOutCubic),
        ]),
      ),
    );
  }

  Widget _controls() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(children: [
        Row(children: [
          for (final f in ShareFormat.values) ...[
            _chip(
              label: f.label,
              icon: f == ShareFormat.story
                  ? Icons.crop_portrait_rounded
                  : Icons.crop_square_rounded,
              selected: f == _format,
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() => _format = f);
              },
            ),
            const SizedBox(width: 8),
          ],
        ]),
        const SizedBox(height: 12),
        Row(children: [
          Text('COLOUR', style: AppText.label()),
          const Spacer(),
          for (final a in ShareAccent.all)
            GestureDetector(
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() => _accent = a);
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                margin: const EdgeInsets.only(left: 6),
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(colors: [a.from, a.to]),
                  border: Border.all(
                      color: a == _accent ? Colors.white : Colors.transparent,
                      width: 2.5),
                ),
              ),
            ),
        ]),
        const SizedBox(height: 6),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          activeThumbColor: AppColors.lime,
          title: Text('Hide start area', style: AppText.body(size: 15)),
          subtitle: Text(
              'Trims the first and last 200 m so your home stays private',
              style: AppText.body(color: AppColors.textSecondary, size: 12)),
          value: _hideStart,
          onChanged: _setHideStart,
        ),
      ]),
    );
  }

  Widget _chip(
      {required String label,
      required IconData icon,
      required bool selected,
      required VoidCallback onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? AppColors.lime : AppColors.surface,
          borderRadius: BorderRadius.circular(20),
          border:
              Border.all(color: selected ? AppColors.lime : AppColors.border),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon,
              size: 16, color: selected ? Colors.black : AppColors.textPrimary),
          const SizedBox(width: 6),
          Text(label,
              style: AppText.body(
                  size: 13,
                  color: selected ? Colors.black : AppColors.textPrimary)),
        ]),
      ),
    );
  }
}
