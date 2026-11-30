// Categories form a tree: Food › Fruits & Vegetables › Fresh Vegetables.

import 'package:daily_basket/category_tree.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> cat(
  String id,
  String name, {
  String? parent,
  int sort = 0,
}) => {'id': id, 'name': name, 'parent_id': parent, 'sort_order': sort};

void main() {
  final tree = CategoryTree([
    cat('home', 'Home Cleaning', sort: 3),
    cat('food', 'Food', sort: 1),
    cat('baby', 'Baby Food & Care', sort: 2),
    cat('fv', 'Fruits & Vegetables', parent: 'food', sort: 1),
    cat('meat', 'Meat & Fish', parent: 'food', sort: 2),
    cat('veg', 'Fresh Vegetables', parent: 'fv', sort: 2),
    cat('fruit', 'Fresh Fruits', parent: 'fv', sort: 1),
    cat('wipes', 'Baby Wipes', parent: 'baby'),
    cat('orphan', 'Lost', parent: 'deleted-parent', sort: 9),
  ]);

  test('top level is sorted by sort_order', () {
    expect(tree.topLevel.map((c) => c['id']), [
      'food',
      'baby',
      'home',
      'orphan', // unknown parent → treated as top level
    ]);
  });

  test('children are sorted', () {
    expect(tree.childrenOf('fv').map((c) => c['name']), [
      'Fresh Fruits',
      'Fresh Vegetables',
    ]);
    expect(tree.hasChildren('food'), isTrue);
    expect(tree.hasChildren('veg'), isFalse);
  });

  test('parent and path', () {
    expect(tree.parentOf('veg'), 'fv');
    expect(tree.parentOf('food'), isNull);
    expect(tree.parentOf('orphan'), isNull);
    expect(
      tree.pathLabel('veg'),
      'Food › Fruits & Vegetables › Fresh Vegetables',
    );
    expect(tree.pathLabel(null), '');
  });

  test('subtree includes every level below', () {
    expect(tree.subtreeIds('food'), {'food', 'fv', 'meat', 'veg', 'fruit'});
    expect(tree.subtreeIds('veg'), {'veg'});
  });

  test('flatten lists parents before children with depth', () {
    final flat = tree.flatten().map((e) => '${e.$2}:${e.$1['id']}').toList();
    expect(flat.take(6), [
      '0:food',
      '1:fv',
      '2:fruit',
      '2:veg',
      '1:meat',
      '0:baby',
    ]);
  });

  test('findByName is case-insensitive', () {
    expect(tree.findByName('fresh vegetables')?['id'], 'veg');
    expect(tree.findByName('nope'), isNull);
  });

  test('a flat list (no parents) still works', () {
    final flat = CategoryTree([cat('a', 'Vegetables'), cat('b', 'Fruits')]);
    expect(flat.topLevel.map((c) => c['name']), ['Fruits', 'Vegetables']);
    expect(flat.pathLabel('a'), 'Vegetables');
  });
}
