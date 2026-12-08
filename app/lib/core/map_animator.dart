import 'package:flutter/widgets.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

/// Smooth (eased) camera moves for flutter_map.
class MapAnimator {
  MapAnimator(this._vsync, this.controller);

  final TickerProvider _vsync;
  final MapController controller;
  AnimationController? _anim;

  void animateTo(LatLng dest, double zoom,
      {Duration duration = const Duration(milliseconds: 900),
      Curve curve = Curves.easeInOutCubic}) {
    final cam = controller.camera;
    final lat = Tween(begin: cam.center.latitude, end: dest.latitude);
    final lng = Tween(begin: cam.center.longitude, end: dest.longitude);
    final z = Tween(begin: cam.zoom, end: zoom);

    _anim?.dispose();
    final c = AnimationController(vsync: _vsync, duration: duration);
    final a = CurvedAnimation(parent: c, curve: curve);
    c.addListener(() => controller.move(
        LatLng(lat.evaluate(a), lng.evaluate(a)), z.evaluate(a)));
    _anim = c..forward();
  }

  /// Camera centre that puts [point] in the middle of the *visible* part of the
  /// map, i.e. between a top overlay of [topInset] px and a bottom overlay of
  /// [bottomInset] px (header / bottom sheet), instead of the screen centre.
  LatLng centerShowing(LatLng point, double zoom,
      {double topInset = 0, double bottomInset = 0}) {
    final cam = controller.camera;
    final dy = (bottomInset - topInset) / 2;
    return cam.unprojectAtZoom(
        cam.projectAtZoom(point, zoom) + Offset(0, dy), zoom);
  }

  void animateToVisible(LatLng point, double zoom,
          {double topInset = 0, double bottomInset = 0}) =>
      animateTo(
          centerShowing(point, zoom,
              topInset: topInset, bottomInset: bottomInset),
          zoom);

  void jumpToVisible(LatLng point, double zoom,
      {double topInset = 0, double bottomInset = 0}) {
    _anim?.stop();
    controller.move(
        centerShowing(point, zoom,
            topInset: topInset, bottomInset: bottomInset),
        zoom);
  }

  void animateFit(LatLngBounds bounds, EdgeInsets padding) {
    final target = CameraFit.bounds(bounds: bounds, padding: padding)
        .fit(controller.camera);
    animateTo(target.center, target.zoom);
  }

  void dispose() => _anim?.dispose();
}
