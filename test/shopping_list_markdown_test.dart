import 'package:flutter_test/flutter_test.dart';
import 'package:todoz/models/shopping_list.dart';

ShoppingList parse(String md, [String fileName = 'zuhause.md']) =>
    ShoppingList.parse(md, fileName: fileName);

void main() {
  const designExample = '''---
title: Zuhause
icon: 🏠
order: [Obst & Gemüse, Brot & Backwaren, Milch & Käse]
---
## Obst & Gemüse
- [ ] 🍎 Äpfel · 1 kg
- [ ] Bananen
- [ ] Tomaten
  > die kleinen am Strauch
## Milch & Käse
- [ ] Milch · 2 L
## Zuletzt gekauft
- [x] Brot
- [x] Kaffee · 500 g
''';

  group('parse (design B1 example)', () {
    final l = parse(designExample);

    test('frontmatter', () {
      expect(l.title, 'Zuhause');
      expect(l.icon, '🏠');
      expect(l.order, ['Obst & Gemüse', 'Brot & Backwaren', 'Milch & Käse']);
      expect(l.path, 'Todoz/einkauf/zuhause.md');
    });

    test('open items with emoji, spec, note and category', () {
      expect(l.items.map((i) => i.name), ['Äpfel', 'Bananen', 'Tomaten', 'Milch']);
      final apfel = l.items.first;
      expect(apfel.emoji, '🍎');
      expect(apfel.spec, '1 kg');
      expect(apfel.category, 'Obst & Gemüse');
      expect(l.openItem('tomaten')!.note, 'die kleinen am Strauch');
      expect(l.openItem('Milch')!.spec, '2 L');
      expect(l.categories, ['Obst & Gemüse', 'Milch & Käse']);
    });

    test('bought items, newest first', () {
      expect(l.bought.map((i) => i.name), ['Brot', 'Kaffee']);
      expect(l.bought.every((i) => i.bought), isTrue);
      expect(l.bought.last.spec, '500 g');
    });

    test('round-trips byte for byte', () {
      expect(l.toMarkdown(), designExample);
    });
  });

  group('hand-edited files (Obsidian)', () {
    test('missing frontmatter → title from file name, default icon', () {
      final l = parse('- [ ] Milch\n- [ ] Zahnseide\n', 'wochen-markt.md');
      expect(l.title, 'Wochen markt');
      expect(l.icon, '🛒');
      // Items above any heading use the catalogue, else Sonstiges.
      expect(l.openItem('Milch')!.category, 'Milch & Käse');
      expect(l.openItem('Zahnseide')!.category, 'Drogerie');
      final again = parse(l.toMarkdown(), 'wochen-markt.md');
      expect(again.toMarkdown(), l.toMarkdown());
    });

    test('odd spacing, other bullets, missing checkboxes, CRLF', () {
      const md = '---\r\ntitle:   Party  \r\n---\r\n'
          '##   Getränke   \r\n'
          '*   [ ]   Bier  ·  Kasten\r\n'
          '+ [] Cola\r\n'
          '- Chips\r\n'
          '-   [X] Eiswürfel\r\n';
      final l = parse(md, 'party.md');
      expect(l.title, 'Party');
      expect(l.items.map((i) => '${i.name}|${i.spec}|${i.category}'), [
        'Bier|Kasten|Getränke',
        'Cola||Getränke',
        'Chips||Getränke',
      ]);
      // Ticked by hand under a category → bought, category remembered.
      expect(l.bought.single.name, 'Eiswürfel');
      expect(l.bought.single.category, 'Getränke');
    });

    test('unknown headings stay their own category, free text is kept', () {
      const md = '''---
title: Baumarkt
icon: 🔨
tags: [einkauf]
aliases:
  - Baumarktliste
---
# Baumarkt

Notizen für Samstag.
## Werkzeug
Schrauben gibt es hinten links.
- [ ] Schrauben · 4×40
## Obst & Gemüse
- [ ] Bananen
''';
      final l = parse(md, 'baumarkt.md');
      expect(l.categories, ['Obst & Gemüse', 'Werkzeug']);
      expect(l.openItem('Schrauben')!.category, 'Werkzeug');
      final out = l.toMarkdown();
      expect(out, contains('tags: [einkauf]'));
      expect(out, contains('aliases:\n  - Baumarktliste'));
      expect(out, contains('# Baumarkt\n\nNotizen für Samstag.'));
      expect(out, contains('## Werkzeug\n- [ ] Schrauben · 4×40\nSchrauben gibt es hinten links.'));
      // Stable after one normalising write.
      expect(parse(out, 'baumarkt.md').toMarkdown(), out);
    });

    test('heading variants map to built-in categories', () {
      final l = parse('## 🥕 obst & gemüse\n- [ ] Gurke\n');
      expect(l.openItem('Gurke')!.category, 'Obst & Gemüse');
      expect(l.toMarkdown(), contains('## Obst & Gemüse\n- [ ] Gurke'));
    });

    test('unticked items under "Zuletzt gekauft" go back on the list', () {
      final l = parse('## Zuletzt gekauft\n- [ ] Milch\n- [x] Brot\n');
      expect(l.items.single.name, 'Milch');
      expect(l.items.single.category, 'Milch & Käse');
      expect(l.bought.single.name, 'Brot');
    });

    test('order as a YAML block list and quoted values', () {
      const md = '---\ntitle: "Zuhause: Wochenende"\nicon: \'🏠\'\norder:\n  - Getränke\n  - "Obst & Gemüse"\n---\n'
          '## Obst & Gemüse\n- [ ] Bananen\n## Getränke\n- [ ] Bier\n';
      final l = parse(md);
      expect(l.title, 'Zuhause: Wochenende');
      expect(l.icon, '🏠');
      expect(l.order, ['Getränke', 'Obst & Gemüse']);
      expect(l.categories, ['Getränke', 'Obst & Gemüse']);
      final out = l.toMarkdown();
      expect(out, contains('title: "Zuhause: Wochenende"'));
      expect(out, contains('order: [Getränke, Obst & Gemüse]'));
      expect(parse(out).title, 'Zuhause: Wochenende');
    });

    test('empty / garbage content does not throw', () {
      expect(parse('').items, isEmpty);
      expect(parse('---\n').title, 'Zuhause');
      expect(parse('- [ ]\n- [ ] ·\n> lonely quote\n').items, isEmpty);
    });

    test('bought history is capped at 30', () {
      final lines = [for (var i = 0; i < 40; i++) '- [x] Ding $i'].join('\n');
      final l = parse('## Zuletzt gekauft\n$lines\n');
      expect(l.bought, hasLength(ShoppingList.boughtCap));
      expect(l.bought.first.name, 'Ding 0');
    });

    test('own category of a bought item survives as an Obsidian comment', () {
      var l = parse('## Baumarkt\n- [ ] Dübel\n');
      l = l.markBought('Dübel');
      final out = l.toMarkdown();
      expect(out, contains('- [x] Dübel %%Baumarkt%%'));
      final back = parse(out).markOpen('Dübel');
      expect(back.openItem('Dübel')!.category, 'Baumarkt');
    });
  });

  group('operations', () {
    final base = parse(designExample);

    test('markBought moves to the top of bought, markOpen restores', () {
      final b = base.markBought('Bananen');
      expect(b.contains('Bananen'), isFalse);
      expect(b.bought.first.name, 'Bananen');
      final o = b.markOpen('bananen');
      expect(o.openItem('Bananen')!.category, 'Obst & Gemüse');
      expect(o.boughtItem('Bananen'), isNull);
    });

    test('bought keeps one entry per name', () {
      final b = base.addItem(const ShoppingItem(name: 'Brot', category: 'Brot & Backwaren'))
          .markBought('Brot');
      expect(b.bought.where((i) => i.name == 'Brot'), hasLength(1));
      expect(b.bought.first.name, 'Brot');
    });

    test('addItem takes it off bought and reuses its spec', () {
      final a = base.addItem(const ShoppingItem(name: 'kaffee', category: 'Vorrat'));
      expect(a.openItem('Kaffee')!.spec, '500 g');
      expect(a.boughtItem('Kaffee'), isNull);
      // Adding twice is a no-op, but fills an empty spec.
      final twice = a.addItem(const ShoppingItem(name: 'Bananen', spec: '6×'));
      expect(twice.itemsIn('Obst & Gemüse').where((i) => i.name == 'Bananen'), hasLength(1));
      expect(twice.openItem('Bananen')!.spec, '6×');
    });

    test('updateItem / removeItem / clearBought', () {
      final u = base.updateItem(
        'Milch',
        base.openItem('Milch')!.copyWith(spec: '1 L', note: 'Bio', category: 'Getränke'),
      );
      expect(u.openItem('Milch')!.spec, '1 L');
      expect(u.itemsIn('Getränke').single.note, 'Bio');
      expect(u.toMarkdown(), contains('- [ ] Milch · 1 L\n  > Bio'));
      expect(base.removeItem('Milch').contains('Milch'), isFalse);
      expect(base.clearBought().bought, isEmpty);
      expect(base.updateItem('Nope', const ShoppingItem(name: 'X')), same(base));
    });

    test('sections are written in category order', () {
      final l = parse('## Haushalt\n- [ ] Spülmittel\n## Obst & Gemüse\n- [ ] Gurke\n');
      expect(l.categories, ['Obst & Gemüse', 'Haushalt']);
      final reordered = l.copyWith(order: ['Haushalt']);
      expect(reordered.categories, ['Haushalt', 'Obst & Gemüse']);
      expect(reordered.allCategories.first, 'Haushalt');
    });
  });

  test('slugify', () {
    expect(ShoppingList.slugify('Zuhause'), 'zuhause');
    expect(ShoppingList.slugify('Wochenmarkt Süd!'), 'wochenmarkt-sued');
    expect(ShoppingList.slugify('🎉'), 'liste');
  });
}
