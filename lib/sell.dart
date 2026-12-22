import 'dart:typed_data';
import 'design.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'common.dart';
import 'seller_location.dart';

class SellFormScreen extends StatefulWidget {
  final bool startWithPhotos;
  const SellFormScreen({super.key, this.startWithPhotos = false});

  @override
  State<SellFormScreen> createState() => _SellFormScreenState();
}

class _SellFormScreenState extends State<SellFormScreen> {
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
  String myName = '';
  String? myAvatar;

  @override
  void initState() {
    super.initState();
    titleCtrl.addListener(() {
      if (mounted) setState(() {});
    });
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
      try {
        final me = await supabase
            .from('profiles')
            .select('full_name, business_name, avatar_path')
            .eq('id', supabase.auth.currentUser!.id)
            .maybeSingle();
        final biz = (me?['business_name'] as String?)?.trim() ?? '';
        final name = (me?['full_name'] as String?)?.trim() ?? '';
        myName = biz.isNotEmpty ? biz : name;
        myAvatar = me?['avatar_path'] as String?;
      } catch (_) {}
      // Default category so people never have to choose one.
      String? def;
      final cands = leafCats
          .where((x) => x['requires_bulk'] != true && x['uses_condition'] == true)
          .toList();
      int rank(Map<String, dynamic> m) {
        final n = (m['name'] as String).toLowerCase();
        return (n.contains('other') || n.contains('general') || n.contains('misc'))
            ? 0
            : 1;
      }
      cands.sort((a, b) => rank(a).compareTo(rank(b)));
      for (final x in cands.take(10)) {
        try {
          final rows = await supabase
              .rpc('category_form_fields', params: {'p_category_id': x['id']});
          final f = List<Map<String, dynamic>>.from(rows as List);
          if (!f.any((e) => e['is_required'] == true)) {
            def = x['id'] as String;
            break;
          }
        } catch (_) {}
      }
      if (mounted) setState(() => ready = true);
      if (def != null && mounted) await onCategory(def);
      if (mounted && widget.startWithPhotos) pickPhotos();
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
      final list = List<Map<String, dynamic>>.from(rows as List)
          .where((f) => f['is_required'] == true)
          .toList();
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
    final priceTxt = priceCtrl.text.trim();
    final price = priceTxt.isEmpty ? 0.0 : double.tryParse(priceTxt);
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
        Navigator.pop(context, true);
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

  static const conditionLabels = {
    'new': 'New',
    'like_new': 'Like new',
    'used': 'Used',
    'refurbished': 'Refurbished',
  };

  String? get locName {
    for (final x in locs) {
      if (x['id'] == locId) return x['name'] as String;
    }
    return null;
  }

  Future<void> pickFromSheet(
      String title, List<MapEntry<String, String>> options, String? current,
      void Function(String) onPick) async {
    final h = MediaQuery.of(context).size.height;
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: h * 0.7),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(title,
                    style: const TextStyle(
                        fontSize: 18, fontWeight: FontWeight.bold)),
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final o in options)
                      ListTile(
                        title: Text(o.value),
                        trailing: o.key == current
                            ? Icon(LucideIcons.check, color: context.sv.brandPrimary)
                            : null,
                        onTap: () {
                          Navigator.pop(ctx);
                          onPick(o.key);
                        },
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void chooseCategory() => pickFromSheet(
        'Choose a category',
        [for (final x in leafCats) MapEntry(x['id'] as String, catLabel(x))],
        catId,
        (id) => onCategory(id),
      );

  void chooseArea() => pickFromSheet(
        'Choose an area',
        [for (final x in locs) MapEntry(x['id'] as String, x['name'] as String)],
        locId,
        (id) => setState(() => locId = id),
      );

  void chooseCondition() => pickFromSheet(
        'Condition',
        [for (final e in conditionLabels.entries) MapEntry(e.key, e.value)],
        condition,
        (v) => setState(() => condition = v),
      );

  Future<void> choosePrice() async {
    final ctrl = TextEditingController(text: priceCtrl.text);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Price'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
              prefixText: 'ZMW ', border: OutlineInputBorder()),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Done')),
        ],
      ),
    );
    final text = ctrl.text.trim();
    if (ok == true && mounted) setState(() => priceCtrl.text = text);
  }

  Widget optionRow(IconData icon, Color color, String label,
      {String? value, VoidCallback? onTap}) {
    return ListTile(
      leading: Icon(icon, color: color, size: 28),
      title: Text(label, style: const TextStyle(fontSize: 17)),
      subtitle: value == null ? null : Text(value),
      trailing: value == null ? null : const Icon(LucideIcons.chevronRight),
      onTap: busy ? null : onTap,
    );
  }

  Widget photoStrip() {
    if (photos.isEmpty) return const SizedBox.shrink();
    return SizedBox(
      height: 104,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        children: [
          for (var i = 0; i < photos.length; i++)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Stack(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Image.memory(photos[i],
                        width: 92,
                        height: 92,
                        fit: BoxFit.cover,
                        cacheWidth: 200),
                  ),
                  Positioned(
                    top: 4,
                    right: 4,
                    child: InkWell(
                      onTap: () => setState(() => photos.removeAt(i)),
                      child: const CircleAvatar(
                          radius: 11,
                          backgroundColor: Colors.black54,
                          child:
                              Icon(LucideIcons.x, size: 14, color: Colors.white)),
                    ),
                  ),
                ],
              ),
            ),
          if (photos.length < 10)
            InkWell(
              onTap: busy ? null : pickPhotos,
              child: Container(
                width: 92,
                height: 92,
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(LucideIcons.imagePlus),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final c = cat;
    final showBulk = bulk || (c != null && c['requires_bulk'] == true);
    final canPost =
        !busy && titleCtrl.text.trim().length >= 3 && locId != null;
    final av = myAvatar ?? '';
    return Scaffold(
      appBar: AppBar(
        title: const Text('Create post'),
        actions: [
          TextButton(
            onPressed: canPost ? submit : null,
            child: const Text('Post',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
      bottomNavigationBar: !ready
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: FilledButton(
                  onPressed: canPost ? submit : null,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(busy ? step : 'Post',
                        style: const TextStyle(fontSize: 17)),
                  ),
                ),
              ),
            ),
      body: !ready
          ? Center(
              child: error != null
                  ? Padding(
                      padding: const EdgeInsets.all(24), child: Text(error!))
                  : const CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.only(top: 8, bottom: 16),
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(children: [
                    CircleAvatar(
                      radius: 24,
                      backgroundColor: cs.primaryContainer,
                      backgroundImage: av.isEmpty
                          ? null
                          : NetworkImage(supabase.storage
                              .from('avatars')
                              .getPublicUrl(av)),
                      child: av.isEmpty
                          ? Icon(LucideIcons.userRound, color: cs.primary)
                          : null,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(myName.isEmpty ? 'You' : myName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontSize: 17, fontWeight: FontWeight.bold)),
                          const SizedBox(height: 4),
                          InkWell(
                            borderRadius: BorderRadius.circular(8),
                            onTap: busy ? null : chooseArea,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: cs.surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(LucideIcons.mapPin, size: 16),
                                  const SizedBox(width: 4),
                                  Flexible(
                                    child: Text(locName ?? 'Choose area',
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w600)),
                                  ),
                                  const Icon(LucideIcons.chevronDown, size: 20),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ]),
                ),
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                    child: Text(error!, style: TextStyle(color: cs.error)),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: TextField(
                    controller: titleCtrl,
                    textCapitalization: TextCapitalization.sentences,
                    style:
                        const TextStyle(fontSize: 22, fontWeight: FontWeight.w600),
                    decoration: const InputDecoration(
                      hintText: 'Product name',
                      border: InputBorder.none,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: TextField(
                    controller: descCtrl,
                    maxLines: null,
                    minLines: 2,
                    textCapitalization: TextCapitalization.sentences,
                    style: const TextStyle(fontSize: 18),
                    decoration: const InputDecoration(
                      hintText: 'Write a caption for your product (optional)',
                      border: InputBorder.none,
                    ),
                  ),
                ),
                photoStrip(),
                const Divider(height: 24),
                optionRow(LucideIcons.image, Colors.green,
                    'Photos (${photos.length}/10)',
                    onTap: pickPhotos),
                if (c == null || c['uses_condition'] == true)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                    child: Row(children: [
                      const Icon(LucideIcons.star,
                          color: Colors.amber, size: 28),
                      const SizedBox(width: 16),
                      for (final k in const ['new', 'used'])
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(conditionLabels[k]!),
                            selected: condition == k,
                            onSelected:
                                busy ? null : (_) => setState(() => condition = k),
                          ),
                        ),
                    ]),
                  ),
                ExpansionTile(
                  key: ValueKey(fields.isNotEmpty || showBulk),
                  initiallyExpanded: fields.isNotEmpty || showBulk,
                  shape: const Border(),
                  collapsedShape: const Border(),
                  leading: const Icon(LucideIcons.slidersHorizontal, size: 28),
                  title: const Text('More details (optional)',
                      style: TextStyle(fontSize: 17)),
                  children: [
                    optionRow(LucideIcons.tags, Colors.blue, 'Category',
                        value: c == null ? 'Choose a category' : catLabel(c),
                        onTap: chooseCategory),
                    optionRow(LucideIcons.tag, Colors.orange, 'Price',
                        value: priceCtrl.text.trim().isEmpty
                            ? 'Add a price (ZMW)'
                            : 'ZMW ${priceCtrl.text.trim()}',
                        onTap: choosePrice),
                    SwitchListTile(
                      secondary: const Icon(LucideIcons.badgePercent,
                          color: Colors.purple, size: 28),
                      title: const Text('Negotiable',
                          style: TextStyle(fontSize: 17)),
                      value: negotiable,
                      onChanged:
                          busy ? null : (v) => setState(() => negotiable = v),
                    ),
                    if (c != null && c['requires_bulk'] != true)
                      SwitchListTile(
                        secondary: const Icon(LucideIcons.package,
                            color: Colors.teal, size: 28),
                        title: const Text('Sell in bulk',
                            style: TextStyle(fontSize: 17)),
                        value: bulk,
                        onChanged:
                            busy ? null : (v) => setState(() => bulk = v),
                      ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (fieldsLoading)
                            const Padding(
                              padding: EdgeInsets.only(bottom: 12),
                              child: Center(child: CircularProgressIndicator()),
                            ),
                          if (fields.isNotEmpty)
                            const SvSectionTitle('Product details'),
                          for (final f in fields) attrField(f),
                          if (showBulk) ...[
                            const SvSectionTitle('Bulk order'),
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
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
    );
  }
}


/// The Sell entry point. Sellers must share their location first (anti-scam).
/// Once it is available the normal Create post form opens.
class SellScreen extends StatefulWidget {
  final bool startWithPhotos;
  const SellScreen({super.key, this.startWithPhotos = false});

  @override
  State<SellScreen> createState() => _SellScreenState();
}

class _SellScreenState extends State<SellScreen> with WidgetsBindingObserver {
  bool checking = true;
  bool allowed = false;
  bool failedRead = false;
  LocState state = LocState.needExplain;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    check();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Coming back from the phone's settings re-checks automatically.
  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed && !allowed && !checking) check();
  }

  Future<void> check({bool ask = false}) async {
    if (mounted) setState(() => checking = true);
    var st = ask ? await SellerLocation.request() : await SellerLocation.status();
    var ok = false;
    var failed = false;
    if (st == LocState.ok) {
      ok = await SellerLocation.readAndSave();
      failed = !ok;
    }
    if (!mounted) return;
    setState(() {
      state = st;
      allowed = ok;
      failedRead = failed;
      checking = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (allowed) return SellFormScreen(startWithPhotos: widget.startWithPhotos);
    final cs = Theme.of(context).colorScheme;
    Widget content;
    if (checking) {
      content = const Center(child: CircularProgressIndicator());
    } else {
      String title = 'Turn on location to sell';
      String text =
          'To keep Savanna safe from scammers, sellers must share their location. '
          'Buyers never see your exact position, only your general area. '
          'Without location you cannot post.';
      String button = 'Allow location';
      VoidCallback action = () => check(ask: true);
      VoidCallback? second;
      String? secondLabel;
      if (state == LocState.servicesOff) {
        title = 'Location is switched off';
        text =
            'Switch on Location in your phone settings, then come back. We check again as soon as you return.';
        button = 'Open location settings';
        action = () => SellerLocation.openLocationSettings();
        second = () => check();
        secondLabel = 'I have turned it on';
      } else if (state == LocState.deniedForever) {
        title = 'Location permission is blocked';
        text =
            'Allow Location for Savanna in your phone settings, then come back. We check again as soon as you return.';
        button = 'Open app settings';
        action = () => SellerLocation.openAppSettings();
        second = () => check();
        secondLabel = 'I have allowed it';
      } else if (failedRead) {
        title = 'We could not get your location';
        text =
            'Move to a spot with better signal, make sure Location is on, and try again.';
        button = 'Try again';
        action = () => check();
      }
      content = ListView(
        padding: const EdgeInsets.all(28),
        children: [
          const SizedBox(height: 40),
          Icon(LucideIcons.mapPin, size: 72, color: cs.primary),
          const SizedBox(height: 18),
          Text(title,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          Text(text,
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 15, height: 1.45, color: cs.onSurfaceVariant)),
          const SizedBox(height: 26),
          FilledButton(
            onPressed: action,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(button, style: const TextStyle(fontSize: 16)),
            ),
          ),
          if (second != null) ...[
            const SizedBox(height: 8),
            TextButton(onPressed: second, child: Text(secondLabel!)),
          ],
        ],
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Sell')),
      body: content,
    );
  }
}
