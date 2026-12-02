import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'common.dart';

class SellScreen extends StatefulWidget {
  const SellScreen({super.key});

  @override
  State<SellScreen> createState() => _SellScreenState();
}

class _SellScreenState extends State<SellScreen> {
  final titleCtrl = TextEditingController();
  final descCtrl = TextEditingController();
  final priceCtrl = TextEditingController();
  final minQtyCtrl = TextEditingController();
  final unitCtrl = TextEditingController();

  List<Map<String, dynamic>> allCats = [];
  List<Map<String, dynamic>> leafCats = [];
  List<Map<String, dynamic>> locs = [];
  final List<Uint8List> photos = [];
  String? catId;
  String? locId;
  String condition = 'used';
  bool negotiable = false;
  bool bulk = false;
  bool busy = false;
  bool ready = false;
  String? error;
  String step = '';

  @override
  void initState() {
    super.initState();
    loadLists();
  }

  @override
  void dispose() {
    titleCtrl.dispose();
    descCtrl.dispose();
    priceCtrl.dispose();
    minQtyCtrl.dispose();
    unitCtrl.dispose();
    super.dispose();
  }

  Future<void> loadLists() async {
    try {
      final c = await supabase
          .from('categories')
          .select('id, name, parent_id, uses_condition, requires_bulk')
          .eq('is_active', true)
          .order('display_order');
      final l = await supabase
          .from('locations')
          .select('id, name')
          .eq('is_active', true)
          .order('name');
      allCats = List<Map<String, dynamic>>.from(c);
      locs = List<Map<String, dynamic>>.from(l);
      final parents = allCats.map((x) => x['parent_id']).toSet();
      leafCats = allCats.where((x) => !parents.contains(x['id'])).toList();
      if (mounted) setState(() => ready = true);
    } catch (e) {
      if (mounted) setState(() => error = 'Could not load form data: $e');
    }
  }

  Map<String, dynamic>? get cat {
    for (final c in allCats) {
      if (c['id'] == catId) return c;
    }
    return null;
  }

  String catLabel(Map<String, dynamic> c) {
    final pid = c['parent_id'];
    for (final p in allCats) {
      if (p['id'] == pid) return '${p['name']} > ${c['name']}';
    }
    return c['name'] as String;
  }

  Future<void> pickPhotos() async {
    try {
      final files = await ImagePicker()
          .pickMultiImage(maxWidth: 1280, maxHeight: 1280, imageQuality: 70);
      for (final f in files) {
        if (photos.length >= 10) break;
        photos.add(await f.readAsBytes());
      }
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) setState(() => error = 'Could not pick photos: $e');
    }
  }

  Future<void> submit() async {
    final title = titleCtrl.text.trim();
    final price = double.tryParse(priceCtrl.text.trim());
    final c = cat;
    if (title.length < 3) {
      setState(() => error = 'Enter a title (3+ characters).');
      return;
    }
    if (c == null) {
      setState(() => error = 'Choose a category.');
      return;
    }
    if (price == null || price < 0) {
      setState(() => error = 'Enter a valid price.');
      return;
    }
    if (locId == null) {
      setState(() => error = 'Choose an area.');
      return;
    }
    if (photos.isEmpty) {
      setState(() => error = 'Add at least one photo.');
      return;
    }
    final isBulk = bulk || c['requires_bulk'] == true;
    final minQty = int.tryParse(minQtyCtrl.text.trim());
    final unit = unitCtrl.text.trim();
    if (isBulk && (minQty == null || minQty < 2 || unit.isEmpty)) {
      setState(() => error = 'Bulk needs a minimum quantity (2+) and a unit.');
      return;
    }

    setState(() {
      busy = true;
      error = null;
      step = 'Creating listing...';
    });
    try {
      final uid = supabase.auth.currentUser!.id;
      final data = <String, dynamic>{
        'seller_id': uid,
        'category_id': catId,
        'title': title,
        'description': descCtrl.text.trim(),
        'price': price,
        'is_negotiable': negotiable,
        'location_id': locId,
        'sale_type': isBulk ? 'bulk' : 'individual',
      };
      if (c['uses_condition'] == true) data['condition'] = condition;
      if (isBulk) {
        data['min_order_quantity'] = minQty;
        data['unit_label'] = unit;
      }
      final row =
          await supabase.from('listings').insert(data).select('id').single();
      final lid = row['id'] as String;

      for (var i = 0; i < photos.length; i++) {
        if (mounted) setState(() => step = 'Uploading photo ${i + 1} of ${photos.length}...');
        final path = '$uid/$lid/${i + 1}.jpg';
        await supabase.storage.from('listing-images').uploadBinary(
              path,
              photos[i],
              fileOptions: const FileOptions(contentType: 'image/jpeg'),
            );
        await supabase.from('listing_images').insert({
          'listing_id': lid,
          'storage_path': path,
          'display_order': i,
        });
      }

      if (mounted) setState(() => step = 'Publishing...');
      await supabase.from('listings').update({'status': 'active'}).eq('id', lid);

      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Listing published!')));
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) setState(() => error = 'Failed: $e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = cat;
    final showBulk = bulk || (c != null && c['requires_bulk'] == true);
    return Scaffold(
      appBar: AppBar(title: const Text('Sell something')),
      body: !ready
          ? Center(
              child: error != null
                  ? Padding(
                      padding: const EdgeInsets.all(24), child: Text(error!))
                  : const CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(
                      labelText: 'Title', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: catId,
                  isExpanded: true,
                  decoration: const InputDecoration(
                      labelText: 'Category', border: OutlineInputBorder()),
                  items: [
                    for (final x in leafCats)
                      DropdownMenuItem(
                          value: x['id'] as String, child: Text(catLabel(x))),
                  ],
                  onChanged: (v) => setState(() => catId = v),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: priceCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                      labelText: 'Price (ZMW)', border: OutlineInputBorder()),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Negotiable'),
                  value: negotiable,
                  onChanged: (v) => setState(() => negotiable = v),
                ),
                if (c != null && c['uses_condition'] == true) ...[
                  DropdownButtonFormField<String>(
                    value: condition,
                    decoration: const InputDecoration(
                        labelText: 'Condition', border: OutlineInputBorder()),
                    items: const [
                      DropdownMenuItem(value: 'new', child: Text('New')),
                      DropdownMenuItem(
                          value: 'like_new', child: Text('Like new')),
                      DropdownMenuItem(value: 'used', child: Text('Used')),
                      DropdownMenuItem(
                          value: 'refurbished', child: Text('Refurbished')),
                    ],
                    onChanged: (v) => setState(() => condition = v ?? 'used'),
                  ),
                  const SizedBox(height: 12),
                ],
                if (c != null && c['requires_bulk'] != true)
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Sell in bulk'),
                    value: bulk,
                    onChanged: (v) => setState(() => bulk = v),
                  ),
                if (showBulk) ...[
                  TextField(
                    controller: minQtyCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                        labelText: 'Minimum order quantity',
                        border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: unitCtrl,
                    decoration: const InputDecoration(
                        labelText: 'Unit (e.g. bag, box)',
                        border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 12),
                ],
                DropdownButtonFormField<String>(
                  value: locId,
                  isExpanded: true,
                  decoration: const InputDecoration(
                      labelText: 'Area', border: OutlineInputBorder()),
                  items: [
                    for (final x in locs)
                      DropdownMenuItem(
                          value: x['id'] as String,
                          child: Text(x['name'] as String)),
                  ],
                  onChanged: (v) => setState(() => locId = v),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: descCtrl,
                  maxLines: 4,
                  decoration: const InputDecoration(
                      labelText: 'Description',
                      alignLabelWithHint: true,
                      border: OutlineInputBorder()),
                ),
                const SizedBox(height: 16),
                Text('Photos (${photos.length}/10)',
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (var i = 0; i < photos.length; i++)
                      Stack(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: Image.memory(photos[i],
                                width: 90,
                                height: 90,
                                fit: BoxFit.cover,
                                cacheWidth: 200),
                          ),
                          Positioned(
                            top: 0,
                            right: 0,
                            child: InkWell(
                              onTap: () => setState(() => photos.removeAt(i)),
                              child: const CircleAvatar(
                                  radius: 11,
                                  backgroundColor: Colors.black54,
                                  child: Icon(Icons.close,
                                      size: 14, color: Colors.white)),
                            ),
                          ),
                        ],
                      ),
                    if (photos.length < 10)
                      InkWell(
                        onTap: busy ? null : pickPhotos,
                        child: Container(
                          width: 90,
                          height: 90,
                          decoration: BoxDecoration(
                            border: Border.all(color: Colors.grey),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Icon(Icons.add_a_photo_outlined),
                        ),
                      ),
                  ],
                ),
                if (error != null) ...[
                  const SizedBox(height: 12),
                  Text(error!,
                      style: TextStyle(
                          color: Theme.of(context).colorScheme.error)),
                ],
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: busy ? null : submit,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(busy ? step : 'Publish listing'),
                  ),
                ),
              ],
            ),
    );
  }
}
