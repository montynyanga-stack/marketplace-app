import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final supabase = Supabase.instance.client;

String priceText(Map<String, dynamic> l) {
  final p = (l['price'] as num).toDouble();
  final s = p == p.roundToDouble() ? p.toStringAsFixed(0) : p.toStringAsFixed(2);
  return '${l['currency_code'] ?? 'ZMW'} $s';
}

const listingCols =
    'id, title, price, currency_code, sale_type, min_order_quantity, unit_label';

class FavState extends ChangeNotifier {
  final Set<String> ids = {};

  Future<void> load() async {
    try {
      final rows = await supabase.from('favourites').select('listing_id');
      ids
        ..clear()
        ..addAll(rows.map((r) => r['listing_id'] as String));
      notifyListeners();
    } catch (_) {}
  }

  Future<String?> toggle(String listingId) async {
    final uid = supabase.auth.currentUser?.id;
    if (uid == null) return 'Please log in.';
    final had = ids.contains(listingId);
    if (had) {
      ids.remove(listingId);
    } else {
      ids.add(listingId);
    }
    notifyListeners();
    try {
      if (had) {
        await supabase
            .from('favourites')
            .delete()
            .eq('user_id', uid)
            .eq('listing_id', listingId);
      } else {
        await supabase
            .from('favourites')
            .insert({'user_id': uid, 'listing_id': listingId});
      }
      return null;
    } catch (e) {
      if (had) {
        ids.add(listingId);
      } else {
        ids.remove(listingId);
      }
      notifyListeners();
      return 'Could not update favourite: $e';
    }
  }
}

final favs = FavState();
