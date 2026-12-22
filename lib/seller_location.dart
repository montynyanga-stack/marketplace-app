import 'package:geolocator/geolocator.dart';
import 'common.dart';

enum LocState { needExplain, servicesOff, deniedForever, ok }

/// Sellers must share their location to reduce scams. The position is saved
/// privately (only the owner can read it). Buyers never see it.
class SellerLocation {
  /// Checks without showing any phone prompt.
  static Future<LocState> status() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      return LocState.servicesOff;
    }
    final p = await Geolocator.checkPermission();
    if (p == LocationPermission.deniedForever) return LocState.deniedForever;
    if (p == LocationPermission.denied) return LocState.needExplain;
    return LocState.ok;
  }

  /// Shows the phone's permission prompt when needed.
  static Future<LocState> request() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      return LocState.servicesOff;
    }
    var p = await Geolocator.checkPermission();
    if (p == LocationPermission.denied) {
      p = await Geolocator.requestPermission();
    }
    if (p == LocationPermission.deniedForever) return LocState.deniedForever;
    if (p == LocationPermission.denied) return LocState.needExplain;
    return LocState.ok;
  }

  /// Reads the position and stores it. Returns false only if the phone could
  /// not give a position. A storage problem does not stop the seller.
  static Future<bool> readAndSave() async {
    final Position pos;
    try {
      pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          timeLimit: Duration(seconds: 20),
        ),
      );
    } catch (_) {
      return false;
    }
    try {
      await supabase.from('seller_locations').upsert({
        'user_id': supabase.auth.currentUser!.id,
        'lat': pos.latitude,
        'lng': pos.longitude,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      });
    } catch (_) {}
    return true;
  }

  static Future<void> openLocationSettings() async {
    try {
      await Geolocator.openLocationSettings();
    } catch (_) {}
  }

  static Future<void> openAppSettings() async {
    try {
      await Geolocator.openAppSettings();
    } catch (_) {}
  }
}
