/// Clean order-item parsing for the orders list/detail. Handles the
/// structured itemsData list, a JSON-ish items list, and the legacy
/// Dart-map string that used to leak raw "{id: a1, qty: 1, ...}" text
/// onto the customer's orders page.
List<Map<String, dynamic>> parseOrderItems(Map<String, dynamic> order) {
  for (final key in ['itemsData', 'items']) {
    final v = order[key];
    if (v is List && v.isNotEmpty) {
      return v
          .whereType<Map>()
          .map((e) => e.cast<String, dynamic>())
          .toList();
    }
  }
  final raw = '${order['items'] ?? ''}'.trim();
  if (raw.isEmpty) return const [];
  if (!raw.contains('{')) {
    // Plain summary text written by placeOrder: keep as one line item.
    return [
      {'name': raw, 'qty': 1},
    ];
  }
  final items = <Map<String, dynamic>>[];
  // Legacy format: [{id: a1, qty: 1, url: , name: عباية..., size: XL,
  // color: , image: assets/..., images: [], priceSar: 129, ...}, {...}]
  for (final chunk in raw.split(RegExp(r'\},\s*\{'))) {
    String? field(String name) {
      final m = RegExp(
        '(?:^|[,{\\s])$name:\\s*([^,}]+)',
      ).firstMatch(chunk);
      final v = m?.group(1)?.trim();
      return (v == null || v.isEmpty || v == '[]') ? null : v;
    }

    final name = field('name');
    if (name == null) continue;
    items.add({
      'id': field('id') ?? '',
      'name': name,
      'size': field('size') ?? '',
      'color': field('color') ?? '',
      'image': field('image') ?? '',
      'qty': int.tryParse(field('qty') ?? '') ?? 1,
      'priceSar': num.tryParse(field('priceSar') ?? '') ?? 0,
      'url': field('url') ?? '',
    });
  }
  return items;
}

/// One clean Arabic summary line per item: name · size · colour · qty.
String orderItemsSummary(Map<String, dynamic> order) {
  final items = parseOrderItems(order);
  if (items.isEmpty) return '';
  return items
      .map((it) {
        final parts = <String>[
          '${it['name'] ?? ''}'.trim(),
          if ('${it['size'] ?? ''}'.trim().isNotEmpty) 'مقاس ${it['size']}',
          if ('${it['color'] ?? ''}'.trim().isNotEmpty)
            'اللون ${it['color']}',
          'العدد ${it['qty'] ?? 1}',
        ];
        return parts.where((e) => e.isNotEmpty).join(' · ');
      })
      .join('\n');
}
