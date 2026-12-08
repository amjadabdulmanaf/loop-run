import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:latlong2/latlong.dart';

import '../../../core/api_client.dart';
import '../../../core/theme.dart';
import '../../../core/widgets/animated_loop_logo.dart';
import '../loop_models.dart';

Future<PlaceResult?> showPlaceSearch(
    BuildContext context, ApiClient api, LatLng? near) {
  return showModalBottomSheet<PlaceResult>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    builder: (_) => _PlaceSearchSheet(api: api, near: near),
  );
}

class _PlaceSearchSheet extends StatefulWidget {
  const _PlaceSearchSheet({required this.api, this.near});
  final ApiClient api;
  final LatLng? near;

  @override
  State<_PlaceSearchSheet> createState() => _PlaceSearchSheetState();
}

class _PlaceSearchSheetState extends State<_PlaceSearchSheet> {
  final _ctrl = TextEditingController();
  List<PlaceResult> _results = [];
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _run() async {
    final q = _ctrl.text.trim();
    if (q.length < 2) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final r = await widget.api
          .geocode(q, lat: widget.near?.latitude, lon: widget.near?.longitude);
      if (mounted) setState(() => _results = r);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 12, 20, 20 + inset),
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
            Text('Start from a place', style: AppText.display(24)),
            const SizedBox(height: 14),
            TextField(
              controller: _ctrl,
              autofocus: true,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _run(),
              style: AppText.body(size: 16),
              decoration: InputDecoration(
                hintText: 'Park, street, landmark…',
                filled: true,
                fillColor: AppColors.surfaceHigh,
                prefixIcon:
                    const Icon(Icons.search, color: AppColors.textSecondary),
                suffixIcon: _busy
                    ? const Padding(
                        padding: EdgeInsets.all(14),
                        child: AnimatedLoopLogo(size: 22, repeat: true))
                    : IconButton(
                        icon: const Icon(Icons.arrow_forward_rounded),
                        onPressed: _run),
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(18),
                    borderSide: BorderSide.none),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(18),
                  borderSide: const BorderSide(color: AppColors.lime),
                ),
              ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(_error!,
                    style: AppText.body(color: AppColors.coral, size: 13)),
              ),
            const SizedBox(height: 8),
            ConstrainedBox(
              constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(context).size.height * 0.4),
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: _results.length,
                itemBuilder: (_, i) => ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                  leading:
                      const Icon(Icons.place_outlined, color: AppColors.lime),
                  title: Text(_results[i].label, style: AppText.body()),
                  onTap: () => Navigator.pop(context, _results[i]),
                ).animate().fadeIn(delay: (50 * i).ms, duration: 300.ms).slideY(
                    begin: 0.3,
                    end: 0,
                    delay: (50 * i).ms,
                    curve: Curves.easeOutCubic),
              ),
            ),
          ]),
    );
  }
}
