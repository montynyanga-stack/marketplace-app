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
  List<Map<String, dynamic>> fields = [];
  final Map<String, TextEditingController> attrCtrls = {};
  final List<TextEditingController> allCtrls = [];
  final Map<String, dynamic> attrVals = {};
  final List<Uint8List> photos = [];
  String? catId;
  String? locId;
  String condition = 'used';
  bool negotiable = false;
  bool bulk = false;
  bool busy = false;
  bool ready = false;
  bool fieldsLoading = false;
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
    for (final c in allCtrls) {
      c.dispose();
    }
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
      if (mounted) setState(() => error = 'Could not load form data.');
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

  Future<void> onCategory(String? v) async {
    setState(() {
      catId = v;
      error = null;
      fields = [];
      attrCtrls.clear();
      attrVals.clear();
      fieldsLoading = v != null;
    });
    if (v == null) return;
    try {
      final rows = await supabase
          .rpc('category_form_fields', params: {'p_category_id': v});
      final list = List<Map<String, dynamic>>.from(rows as List);
      for (final f in list) {
        final key = f['key'] as String;
        final type = f['data_type'] as String;
        if (type == 'text' || type == 'number') {
          final c = TextEditingController();
          allCtrls.add(c);
          attrCtrls[key] = c;
        } else if (type == 'boolean') {
          attrVals[key] = false;
        }
      }
      if (mounted && catId == v) {
        setState(() {
          fields = list;
          fieldsLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          fieldsLoading = false;
          error = 'Could not load extra fields for this category.';
        });
      }
    }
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
      if (mounted) setState(() => error = 'Could not pick photos.');
    }
  }

  // Returns the attributes map, or null after setting an error message.
  Map<String, dynamic>? collectAttributes() {
    final attrs = <String, dynamic>{};
    for (final f in fields) {
      final key = f['key'] as String;
      final label = f['label'] as String;
      final type = f['data_type'] as String;
      final required = f['is_required'] == true;
      if (type == 'text') {
        final t = attrCtrls[key]?.text.trim() ?? '';
        if (t.isEmpty) {
          if (required) {
            setState(() => error = '$label is required.');
            return null;
          }
          continue;
        }
        if (t.length > 200) {
          setState(() => error = '$label is too long (max 200).');
          return null;
        }
        attrs[key] = t;
      } else if (type == 'number') {
        final t = attrCtrls[key]?.text.trim() ?? '';
        if (t.isEmpty) {
          if (required) {
            setState(() => error = '$label is required.');
            return null;
          }
          continue;
        }
        final n = double.tryParse(t);
        if (n == null) {
          setState(() => error = '$label must be a number.');
          return null;
        }
        attrs[key] = n == n.roundToDouble() ? n.toInt() : n;
      } else if (type == 'boolean') {
        attrs[key] = attrVals[key] == true;
      } else if (type == 'select') {
        final v = attrVals[key];
        if (v == null) {
          if (required) {
            setState(() => error = 'Choose $label.');
            return null;
          }
          continue;
        }
        attrs[key] = v;
      }
    }
    return attrs;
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
    final attrs = collectAttributes();
    if (attrs == null) return;

    setState(() {
      busy = true;
      error = null;
      step = 'Creating listing...';
    });
    String? lid;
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
        'attributes': attrs,
      };
      if (c['uses_condition'] == true) data['condition'] = condition;
      if (isBulk) {
        data['min_order_quantity'] = minQty;
        data['unit_label'] = unit;
      }
      final row =
          await supabase.from('listings').insert(data).select('id').single();
      lid = row['id'] as String;

      for (var i = 0; i < photos.length; i++) {
        if (mounted) {
          setState(
              () => step = 'Uploading photo ${i + 1} of ${photos.length}...');
        }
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
      await supabase
          .from('listings')
          .update({'status': 'active'}).eq('id', lid);

      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Listing published!')));
        Navigator.pop(context);
      }
    } catch (e) {
      if (lid != null) {
        try {
          await supabase.from('listings').delete().eq('id', lid);
        } catch (_) {}
      }
      final msg = e is PostgrestException ? e.message : e.toString();
      if (mounted) setState(() => error = 'Failed: $msg');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget attrField(Map<String, dynamic> f) {
    final key = f['key'] as String;
    final type = f['data_type'] as String;
    final label = (f['label'] as String) + (f['is_required'] == true ? ' *' : '');
    Widget w;
    if (type == 'text' || type == 'number') {
      w = TextField(
        controller: attrCtrls[key],
        keyboardType: type == 'number'
            ? const TextInputType.numberWithOptions(decimal: true)
            : TextInputType.text,
        decoration: InputDecoration(
            labelText: label, border: const OutlineInputBorder()),
      );
    } else if (type == 'boolean') {
      w = SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(label),
        value: attrVals[key] == true,
        onChanged: (v) => setState(() => attrVals[key] = v),
      );
    } else {
      final opts = (f['options'] is List)
          ? (f['options'] as List).map((e) => e.toString()).toList()
          : <String>[];
      w = DropdownButtonFormField<String>(
        key: ValueKey('$catId-$key'),
        value: attrVals[key] as String?,
        isExpanded: true,
        decoration: InputDecoration(
            labelText: label, border: const OutlineInputBorder()),
        items: [
          for (final o in opts) DropdownMenuItem(value: o, child: Text(o)),
        ],
        onChanged: (v) => setState(() => attrVals[key] = v),
      );
    }
    return Padding(padding: const EdgeInsets.only(bottom: 12), child: w);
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
                          value: x['id'] as String,
                          child: Text(catLabel(x),
                              overflow: TextOverflow.ellipsis)),
                  ],
                  onChanged: onCategory,
                ),
                const SizedBox(height: 12),
                if (fieldsLoading)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 12),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                for (final f in fields) attrField(f),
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
                const SizedBox(height: 24),
              ],
            ),
    );
  }
}
