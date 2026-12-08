import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/downloads.dart';
import '../../core/theme.dart';
import '../../data/run_database.dart';
import '../run_tracker/activity_gpx.dart';

/// Strava brand orange.
const stravaOrange = Color(0xFFFC5200);

const _stravaUploadPage = 'https://www.strava.com/upload/select';
const _stravaDashboard = 'https://www.strava.com/dashboard';

Future<void> _open(BuildContext context, String url, LaunchMode mode) async {
  final ok = await launchUrl(Uri.parse(url), mode: mode);
  if (!ok && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open the browser.')));
  }
}

/// Orange Strava-style button.
class StravaButton extends StatelessWidget {
  const StravaButton(
      {super.key,
      required this.label,
      required this.onPressed,
      required this.icon});

  final String label;
  final VoidCallback onPressed;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 50,
      child: FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: stravaOrange,
          foregroundColor: Colors.white,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(25)),
        ),
        onPressed: onPressed,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 20),
          const SizedBox(width: 10),
          Flexible(
            child: Text(label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppText.display(16,
                    color: Colors.white, weight: FontWeight.w600)),
          ),
        ]),
      ),
    );
  }
}

/// Summary screen: "Upload to Strava" (manual, free).
///
/// Saves the run as GPX in Download/LoopRun, then guides the user through
/// Strava's upload page. "I've uploaded it" marks the activity as sent.
class StravaUploadCard extends StatefulWidget {
  const StravaUploadCard(
      {super.key, required this.detail, this.compact = false});

  final ActivityDetail detail;

  /// Narrow layout for sitting next to another button (shorter labels).
  final bool compact;

  @override
  State<StravaUploadCard> createState() => _StravaUploadCardState();
}

class _StravaUploadCardState extends State<StravaUploadCard> {
  late bool _sent = widget.detail.activity.sentToStrava;

  Future<void> _upload() async {
    final d = widget.detail;
    final name = activityFileName(d.activity);
    final gpx = activityGpx(d);
    final savedPath = await Downloads.saveText(name, gpx);
    if (!mounted) return;

    final uploaded = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (_) => _UploadGuideSheet(
        fileName: name,
        savedPath: savedPath,
        onShareFile: () =>
            Downloads.share(name, gpx, subject: activityTitle(d.activity)),
      ),
    );
    if (uploaded == true) {
      await RunDatabase.instance.markSentToStrava(d.activity.id);
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      setState(() => _sent = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.detail.points.length < 2) return const SizedBox.shrink();
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 350),
      transitionBuilder: (c, a) => FadeTransition(
          opacity: a, child: ScaleTransition(scale: a, child: c)),
      child: _sent
          ? Container(
              key: const ValueKey('sent'),
              padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
              decoration: BoxDecoration(
                color: stravaOrange.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: stravaOrange.withValues(alpha: 0.5)),
              ),
              child: Row(children: [
                const Icon(Icons.check_circle_rounded, color: stravaOrange)
                    .animate()
                    .scaleXY(
                        begin: 0.4,
                        end: 1,
                        duration: 450.ms,
                        curve: Curves.easeOutBack),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(widget.compact ? 'On Strava' : 'Sent to Strava',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.display(17)),
                ),
                TextButton.icon(
                  // Opens the Strava app if installed.
                  onPressed: () => _open(context, _stravaDashboard,
                      LaunchMode.externalApplication),
                  icon: const Icon(Icons.open_in_new_rounded,
                      size: 18, color: stravaOrange),
                  label: Text(widget.compact ? 'Open' : 'Open Strava',
                      style: AppText.body(color: stravaOrange, size: 14)),
                ),
              ]),
            )
          : StravaButton(
              key: const ValueKey('upload'),
              label: 'Upload to Strava',
              icon: Icons.upload_rounded,
              onPressed: _upload,
            ),
    );
  }
}

/// Step-by-step guide. Pops `true` when the user confirms the upload.
class _UploadGuideSheet extends StatelessWidget {
  const _UploadGuideSheet(
      {required this.fileName,
      required this.savedPath,
      required this.onShareFile});

  final String fileName;
  final String? savedPath; // null = couldn't save to Downloads on this phone
  final Future<void> Function() onShareFile;

  Widget _step(int n, String title, String body) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 26,
            height: 26,
            alignment: Alignment.center,
            decoration: BoxDecoration(
                color: stravaOrange.withValues(alpha: 0.15),
                shape: BoxShape.circle),
            child: Text('$n', style: AppText.display(14, color: stravaOrange)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: AppText.body(size: 15)),
              const SizedBox(height: 2),
              Text(body,
                  style:
                      AppText.body(color: AppColors.textSecondary, size: 12)),
            ]),
          ),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final saved = savedPath != null;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
        child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                      color: AppColors.border,
                      borderRadius: BorderRadius.circular(2)),
                ),
              ),
              const SizedBox(height: 18),
              Text('Upload to Strava', style: AppText.display(24)),
              const SizedBox(height: 16),
              if (saved)
                _step(1, 'Saved to your phone ✓', '$savedPath')
              else
                _step(1, 'Save the file',
                    'Tap "Save file" below and choose Files / Downloads.'),
              _step(2, 'Open Strava\'s upload page',
                  'Log in to Strava if it asks.'),
              _step(3, 'Choose the file',
                  'Tap "Choose files" and pick $fileName from Downloads › LoopRun.'),
              Text(
                'Tip: if the page asks you to use the Strava app, tap "Open in Chrome instead", '
                'then turn on "Desktop site" in Chrome\'s ⋮ menu.',
                style: AppText.body(color: AppColors.textSecondary, size: 12),
              ),
              const SizedBox(height: 18),
              if (!saved) ...[
                OutlinedButton.icon(
                  onPressed: onShareFile,
                  icon: const Icon(Icons.save_alt_rounded),
                  label: const Text('Save file'),
                ),
                const SizedBox(height: 10),
              ],
              StravaButton(
                label: 'Open Strava upload',
                icon: Icons.open_in_new_rounded,
                // In-app browser tab: the Strava app itself can't import files.
                onPressed: () => _open(
                    context, _stravaUploadPage, LaunchMode.inAppBrowserView),
              ),
              const SizedBox(height: 6),
              TextButton(
                onPressed: () => _open(
                    context, _stravaUploadPage, LaunchMode.externalApplication),
                child: Text('Open in Chrome instead',
                    style:
                        AppText.body(color: AppColors.textSecondary, size: 13)),
              ),
              const Divider(color: AppColors.border),
              TextButton.icon(
                onPressed: () => Navigator.pop(context, true),
                icon: const Icon(Icons.check_rounded, color: stravaOrange),
                label: Text('I\'ve uploaded it',
                    style: AppText.body(color: stravaOrange, size: 15)),
              ),
            ]),
      ),
    );
  }
}
