// lib/category_tree.dart
//
// Categories form a tree through categories.parent_id, e.g.
// Food › Fruits & Vegetables › Fresh Vegetables. Built from the rows loaded
// from Supabase; ordered by sort_order, then name.

import 'common.dart';

class CategoryTree {
  CategoryTree(List<RowMap> categories) {
    for (final c in categories) {
      final id = c['id'];
      if (id == null) continue;
      _byId[id] = c;
      final parent = c['parent_id'];
      // Unknown parents (deleted / not loaded) are treated as top level.
      (_children[parent] ??= []).add(c);
    }
    // Re-home children whose parent isn't in the list.
    for (final key in _children.keys.toList()) {
      if (key != null && !_byId.containsKey(key)) {
        (_children[null] ??= []).addAll(_children.remove(key)!);
      }
    }
    for (final list in _children.values) {
      list.sort((a, b) {
        final so = asInt(a['sort_order']).compareTo(asInt(b['sort_order']));
        if (so != 0) return so;
        return (a['name'] ?? '').toString().toLowerCase().compareTo(
          (b['name'] ?? '').toString().toLowerCase(),
        );
      });
    }
  }

  final Map<Object?, RowMap> _byId = {};
  final Map<Object?, List<RowMap>> _children = {};

  RowMap? byId(Object? id) => id == null ? null : _byId[id];

  List<RowMap> get topLevel => childrenOf(null);

  /// Direct children; null = top-level categories.
  List<RowMap> childrenOf(Object? id) => _children[id] ?? const [];

  bool hasChildren(Object? id) => childrenOf(id).isNotEmpty;

  Object? parentOf(Object? id) {
    final p = byId(id)?['parent_id'];
    return _byId.containsKey(p) ? p : null;
  }

  /// Root → [id], e.g. [Food, Fruits & Vegetables, Fresh Vegetables].
  List<RowMap> pathOf(Object? id) {
    final path = <RowMap>[];
    var current = byId(id);
    final seen = <Object?>{};
    while (current != null && seen.add(current['id'])) {
      path.insert(0, current);
      current = byId(current['parent_id']);
    }
    return path;
  }

  /// "Food › Fruits & Vegetables › Fresh Vegetables"
  String pathLabel(Object? id, {String separator = ' › '}) =>
      pathOf(id).map((c) => (c['name'] ?? '').toString()).join(separator);

  /// [id] and every category below it.
  Set<Object?> subtreeIds(Object? id) {
    final out = <Object?>{};
    void walk(Object? node) {
      if (!out.add(node)) return;
      for (final c in childrenOf(node)) {
        walk(c['id']);
      }
    }

    walk(id);
    return out;
  }

  /// Every category in tree order (parents before children) with its depth.
  List<(RowMap, int)> flatten() {
    final out = <(RowMap, int)>[];
    void walk(Object? parent, int depth) {
      for (final c in childrenOf(parent)) {
        out.add((c, depth));
        walk(c['id'], depth + 1);
      }
    }

    walk(null, 0);
    return out;
  }

  /// First category whose name equals [name] (case-insensitive).
  RowMap? findByName(String name) {
    final n = name.toLowerCase();
    for (final c in _byId.values) {
      if ((c['name'] ?? '').toString().toLowerCase() == n) return c;
    }
    return null;
  }
}
