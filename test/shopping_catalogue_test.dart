import 'package:flutter_test/flutter_test.dart';
import 'package:todoz/models/shopping_catalogue.dart';

void main() {
  group('parseEntry (quick-add spec parsing)', () {
    final cases = <String, ParsedEntry>{
      'Milch 2L': const ParsedEntry('Milch', '2 L'),
      'Milch 2 l': const ParsedEntry('Milch', '2 L'),
      'Hafermilch 2l': const ParsedEntry('Hafermilch', '2 L'),
      'Mehl 500g': const ParsedEntry('Mehl', '500 g'),
      'Kaffee 500 gr': const ParsedEntry('Kaffee', '500 g'),
      'Spülmittel 2x': const ParsedEntry('Spülmittel', '2×'),
      'Avocado 2×': const ParsedEntry('Avocado', '2×'),
      'Eier 10': const ParsedEntry('Eier', '10'),
      'Äpfel 1,5 kg': const ParsedEntry('Äpfel', '1,5 kg'),
      'Cola 1.5L': const ParsedEntry('Cola', '1,5 L'),
      'Sahne 200ml': const ParsedEntry('Sahne', '200 ml'),
      '2x Spülmittel': const ParsedEntry('Spülmittel', '2×'),
      '500g Hackfleisch': const ParsedEntry('Hackfleisch', '500 g'),
      'Brötchen 6 Stk': const ParsedEntry('Brötchen', '6 Stk'),
      'Tomaten 2 Dosen': const ParsedEntry('Tomaten', '2 Dosen'),
      'Eier · 10 · Bio': const ParsedEntry('Eier', '10 · Bio'),
      '  Brot  ': const ParsedEntry('Brot', ''),
      'Zahnseide': const ParsedEntry('Zahnseide', ''),
      '7up': const ParsedEntry('7up', ''),
    };
    cases.forEach((input, expected) {
      test('"$input"', () => expect(ShoppingCatalogue.parseEntry(input), expected));
    });
  });

  group('lookup', () {
    test('is case- and umlaut-insensitive and knows aliases', () {
      expect(ShoppingCatalogue.lookup('milch')!.category, 'Milch & Käse');
      expect(ShoppingCatalogue.lookup('Apfel')!.name, 'Äpfel');
      expect(ShoppingCatalogue.lookup('aepfel'), isNull);
      expect(ShoppingCatalogue.lookup('Klopapier')!.name, 'Toilettenpapier');
      expect(ShoppingCatalogue.lookup('Zahnseide')!.category, 'Drogerie');
      expect(ShoppingCatalogue.lookup('Quatsch'), isNull);
    });

    test('every catalogue item belongs to a known category', () {
      for (final i in ShoppingCatalogue.items) {
        expect(ShoppingCatalogue.category(i.category), isNotNull, reason: i.name);
      }
    });

    test('categories map emoji and canonical names', () {
      expect(ShoppingCatalogue.categoryEmoji('Obst & Gemüse'), '🥕');
      expect(ShoppingCatalogue.canonicalCategory('obst & gemüse'), 'Obst & Gemüse');
      expect(ShoppingCatalogue.canonicalCategory('🥕 Obst & Gemüse'), 'Obst & Gemüse');
      expect(ShoppingCatalogue.categoryEmoji('🎁 Geschenke'), '🎁');
      expect(ShoppingCatalogue.categoryLabel('🎁 Geschenke'), 'Geschenke');
      expect(ShoppingCatalogue.categoryEmoji('Baumarkt'), '📦');
      // Sonstiges sorts last, unknown just before it.
      expect(ShoppingCatalogue.categoryIndex('Sonstiges'),
          greaterThan(ShoppingCatalogue.categoryIndex('Baumarkt')));
      expect(ShoppingCatalogue.categoryIndex('Obst & Gemüse'), 0);
    });
  });

  group('search', () {
    List<String> names(String q) =>
        ShoppingCatalogue.search(q).map((m) => m.item.name).toList();

    test('exact first, then prefix', () {
      final hits = ShoppingCatalogue.search('Milch');
      expect(hits.first.item.name, 'Milch');
      expect(hits.first.isExact, isTrue);
      expect(names('Mil'), contains('Milch'));
      expect(ShoppingCatalogue.search('Mil').first.isStrong, isTrue);
    });

    test('"Hafermilch" → Hafermilch, plus Milch, Buttermilch, Haferflocken', () {
      final n = names('Hafermilch');
      expect(n.first, 'Hafermilch');
      expect(n, containsAll(['Milch', 'Buttermilch', 'Haferflocken']));
    });

    test('umlaut folding and aliases', () {
      expect(names('apfel').first, 'Äpfel');
      expect(names('klopapier').first, 'Toilettenpapier');
    });

    test('extra (own) items are searched too, and win ties', () {
      final hits = ShoppingCatalogue.search('Zahnsei',
          extra: const [CatalogueItem('Zahnseide extra', '🦷', 'Drogerie')]);
      expect(hits.map((h) => h.item.name), contains('Zahnseide extra'));
    });

    test('nothing for empty or unrelated queries', () {
      expect(ShoppingCatalogue.search('  '), isEmpty);
      expect(ShoppingCatalogue.search('xyzzy'), isEmpty);
    });
  });

  group('vegan & Gyoza', () {
    const veganNames = [
      'Tofu', 'Räuchertofu', 'Seidentofu', 'Tempeh', 'Seitan', 'Sojaschnetzel',
      'Vegane Hackmasse', 'Vegane Burger', 'Vegane Würstchen', 'Hafermilch',
      'Sojamilch', 'Mandelmilch', 'Erbsenmilch', 'Kokosmilch', 'Sojajoghurt',
      'Haferjoghurt', 'Vegane Butter', 'Veganer Käse', 'Hefeflocken', 'Hummus',
      'Falafel', 'Linsen', 'Kichererbsen', 'Kidneybohnen', 'Edamame',
      'Vegane Gyoza', 'Agavendicksaft', 'Chiasamen', 'Leinsamen', 'Haferflocken',
    ];

    test('Gyoza is in Tiefkühl with an emoji', () {
      final g = ShoppingCatalogue.lookup('gyoza')!;
      expect(g.name, 'Gyoza');
      expect(g.category, 'Tiefkühl');
      expect(g.emoji, '🥟');
      expect(ShoppingCatalogue.lookup('Dumplings')!.name, 'Gyoza');
      expect(ShoppingCatalogue.search('Gyoza').first.item.name, 'Gyoza');
    });

    test('every vegan item exists, is tagged vegan and has an emoji', () {
      for (final name in veganNames) {
        final item = ShoppingCatalogue.lookup(name);
        expect(item, isNotNull, reason: name);
        expect(item!.name, name);
        expect(item.isVegan, isTrue, reason: name);
        expect(item.emoji, isNotEmpty, reason: name);
        expect(ShoppingCatalogue.category(item.category), isNotNull, reason: name);
      }
      expect(ShoppingCatalogue.category('Vegan')!.emoji, '🌱');
      expect(ShoppingCatalogue.itemsIn('Vegan').map((i) => i.name),
          containsAll(['Tofu', 'Tempeh', 'Seitan', 'Hummus', 'Falafel']));
      expect(ShoppingCatalogue.lookup('Margarine')!.name, 'Vegane Butter');
      expect(ShoppingCatalogue.lookup('Milch')!.isVegan, isFalse);
    });

    test('names are unique', () {
      final keys = ShoppingCatalogue.items.map((i) => ShoppingCatalogue.fold(i.name)).toList();
      expect(keys.toSet().length, keys.length);
    });

    test('"vegan" search finds every vegan-tagged item', () {
      final hits = ShoppingCatalogue.search('vegan', limit: 200).map((m) => m.item.name).toSet();
      expect(hits, containsAll(veganNames));
      expect(hits, isNot(contains('Milch')));
      expect(hits, isNot(contains('Hackfleisch')));
      // Name hits still beat tag-only hits.
      final tofu = ShoppingCatalogue.search('Tofu').first;
      expect(tofu.item.name, 'Tofu');
      expect(tofu.isExact, isTrue);
      expect(ShoppingCatalogue.search('veg', limit: 200).map((m) => m.item.name),
          contains('Tempeh'));
    });
  });

  test('stripLeadingEmoji handles ZWJ sequences and plain text', () {
    expect(ShoppingCatalogue.stripLeadingEmoji('🍎 Äpfel'), ('🍎', 'Äpfel'));
    expect(ShoppingCatalogue.stripLeadingEmoji('🧑‍🍳Koch'), ('🧑‍🍳', 'Koch'));
    expect(ShoppingCatalogue.stripLeadingEmoji('1 kg'), (null, '1 kg'));
  });
}
