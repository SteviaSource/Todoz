/// Built-in German shopping catalogue (offline), quick-add spec parsing and
/// fuzzy search.
///
/// Category names and item names are *content*: they're written into the
/// Markdown files (`## Obst & Gemüse`, `- [ ] Milch · 2 L`), so they stay
/// German while the app chrome is English.
library;

/// A shop category (one `## Heading` in a list file).
class ShoppingCategory {
  const ShoppingCategory(this.name, this.emoji);

  final String name;
  final String emoji;
}

/// One catalogue entry: a tile in the add overlay.
class CatalogueItem {
  const CatalogueItem(
    this.name,
    this.emoji,
    this.category, {
    this.specs = const [],
    this.aliases = const [],
    this.tags = const [],
  });

  final String name;
  final String emoji;
  final String category;

  /// Typical specs, offered as quick chips in the edit sheet.
  final List<String> specs;

  /// Other words people type for the same thing ("Klopapier").
  final List<String> aliases;

  /// Search tags ("vegan"): a query matching a tag finds the item.
  final List<String> tags;

  bool get isVegan => tags.contains(ShoppingCatalogue.veganTag);
}

/// The result of parsing a quick-add entry like `Milch 2L`.
class ParsedEntry {
  const ParsedEntry(this.name, this.spec);

  final String name;
  final String spec;

  @override
  bool operator ==(Object other) =>
      other is ParsedEntry && other.name == name && other.spec == spec;

  @override
  int get hashCode => Object.hash(name, spec);

  @override
  String toString() => 'ParsedEntry($name, $spec)';
}

/// A search hit with its relevance score (higher = better).
class CatalogueMatch {
  const CatalogueMatch(this.item, this.score);

  final CatalogueItem item;
  final int score;

  /// Exact name (or alias) match.
  bool get isExact => score >= ShoppingCatalogue.scoreExact;

  /// Good enough to be the "best match" Enter adds.
  bool get isStrong => score >= ShoppingCatalogue.scorePrefix;
}

class ShoppingCatalogue {
  ShoppingCatalogue._();

  static const fallbackCategory = 'Sonstiges';
  static const fallbackEmoji = '📦';

  static const scoreExact = 100;
  static const scorePrefix = 80;
  static const scoreTag = 65;

  /// Tag for plant-based items; searching "vegan" lists them all.
  static const veganTag = 'vegan';
  static const _v = [veganTag];

  /// Default category order (the walk through a typical German supermarket).
  static const categories = <ShoppingCategory>[
    ShoppingCategory('Obst & Gemüse', '🥕'),
    ShoppingCategory('Brot & Backwaren', '🥖'),
    ShoppingCategory('Milch & Käse', '🧀'),
    ShoppingCategory('Fleisch & Fisch', '🐟'),
    ShoppingCategory('Vegan', '🌱'),
    ShoppingCategory('Vorrat', '🫙'),
    ShoppingCategory('Getränke', '🧃'),
    ShoppingCategory('Süßes & Snacks', '🍫'),
    ShoppingCategory('Tiefkühl', '🧊'),
    ShoppingCategory('Drogerie', '🧴'),
    ShoppingCategory('Haushalt', '🧹'),
    ShoppingCategory(fallbackCategory, fallbackEmoji),
  ];

  static const items = <CatalogueItem>[
    // Obst & Gemüse
    CatalogueItem('Äpfel', '🍎', 'Obst & Gemüse',
        specs: ['1 kg', '6×', 'Bio'], aliases: ['Apfel']),
    CatalogueItem('Bananen', '🍌', 'Obst & Gemüse',
        specs: ['Bio'], aliases: ['Banane']),
    CatalogueItem('Tomaten', '🍅', 'Obst & Gemüse',
        specs: ['500 g', 'Cherry'], aliases: ['Tomate']),
    CatalogueItem('Avocado', '🥑', 'Obst & Gemüse',
        specs: ['2×'], aliases: ['Avocados']),
    CatalogueItem('Gurke', '🥒', 'Obst & Gemüse', aliases: ['Gurken']),
    CatalogueItem('Zwiebeln', '🧅', 'Obst & Gemüse',
        specs: ['1 kg', 'rot'], aliases: ['Zwiebel']),
    CatalogueItem('Knoblauch', '🧄', 'Obst & Gemüse'),
    CatalogueItem('Kartoffeln', '🥔', 'Obst & Gemüse',
        specs: ['1 kg', '2,5 kg', 'festkochend'], aliases: ['Kartoffel']),
    CatalogueItem('Karotten', '🥕', 'Obst & Gemüse',
        specs: ['1 kg'], aliases: ['Möhren', 'Karotte', 'Möhre']),
    CatalogueItem('Paprika', '🫑', 'Obst & Gemüse', specs: ['rot', 'gelb']),
    CatalogueItem('Salat', '🥬', 'Obst & Gemüse',
        aliases: ['Eisbergsalat', 'Kopfsalat']),
    CatalogueItem('Brokkoli', '🥦', 'Obst & Gemüse', aliases: ['Broccoli']),
    CatalogueItem('Zucchini', '🥒', 'Obst & Gemüse'),
    CatalogueItem('Pilze', '🍄', 'Obst & Gemüse',
        aliases: ['Champignons']),
    CatalogueItem('Mais', '🌽', 'Obst & Gemüse'),
    CatalogueItem('Zitronen', '🍋', 'Obst & Gemüse', aliases: ['Zitrone']),
    CatalogueItem('Orangen', '🍊', 'Obst & Gemüse', aliases: ['Orange']),
    CatalogueItem('Trauben', '🍇', 'Obst & Gemüse', aliases: ['Weintrauben']),
    CatalogueItem('Erdbeeren', '🍓', 'Obst & Gemüse', specs: ['500 g']),
    CatalogueItem('Heidelbeeren', '🫐', 'Obst & Gemüse',
        aliases: ['Blaubeeren']),
    CatalogueItem('Birnen', '🍐', 'Obst & Gemüse', aliases: ['Birne']),
    CatalogueItem('Kiwi', '🥝', 'Obst & Gemüse'),
    CatalogueItem('Ananas', '🍍', 'Obst & Gemüse'),
    CatalogueItem('Mango', '🥭', 'Obst & Gemüse'),
    CatalogueItem('Wassermelone', '🍉', 'Obst & Gemüse',
        aliases: ['Melone']),
    CatalogueItem('Ingwer', '🫚', 'Obst & Gemüse'),
    CatalogueItem('Kräuter', '🌿', 'Obst & Gemüse',
        aliases: ['Petersilie', 'Basilikum', 'Schnittlauch']),
    CatalogueItem('Spinat', '🥬', 'Obst & Gemüse'),
    CatalogueItem('Süßkartoffeln', '🍠', 'Obst & Gemüse',
        aliases: ['Süßkartoffel']),

    // Brot & Backwaren
    CatalogueItem('Brot', '🍞', 'Brot & Backwaren',
        specs: ['Vollkorn', 'Dinkel']),
    CatalogueItem('Baguette', '🥖', 'Brot & Backwaren'),
    CatalogueItem('Croissants', '🥐', 'Brot & Backwaren',
        aliases: ['Croissant']),
    CatalogueItem('Brötchen', '🥯', 'Brot & Backwaren',
        specs: ['6×'], aliases: ['Semmeln', 'Schrippen']),
    CatalogueItem('Brezeln', '🥨', 'Brot & Backwaren',
        aliases: ['Brezel', 'Brezn']),
    CatalogueItem('Knäckebrot', '🧇', 'Brot & Backwaren'),
    CatalogueItem('Toast', '🍞', 'Brot & Backwaren', aliases: ['Toastbrot']),
    CatalogueItem('Wraps', '🌯', 'Brot & Backwaren', aliases: ['Tortillas']),
    CatalogueItem('Kuchen', '🍰', 'Brot & Backwaren'),

    // Milch & Käse
    CatalogueItem('Milch', '🥛', 'Milch & Käse',
        specs: ['1 L', '2 L', 'Bio', 'Laktosefrei', 'H-Milch']),
    CatalogueItem('Hafermilch', '🥛', 'Milch & Käse',
        specs: ['1 L', '2 L', 'Barista'], aliases: ['Haferdrink'], tags: _v),
    CatalogueItem('Sojamilch', '🥛', 'Milch & Käse',
        specs: ['1 L', 'ungesüßt'], aliases: ['Sojadrink'], tags: _v),
    CatalogueItem('Mandelmilch', '🥛', 'Milch & Käse',
        specs: ['1 L', 'ungesüßt'], aliases: ['Mandeldrink'], tags: _v),
    CatalogueItem('Erbsenmilch', '🥛', 'Milch & Käse',
        specs: ['1 L'], aliases: ['Erbsendrink'], tags: _v),
    CatalogueItem('Sojajoghurt', '🥣', 'Milch & Käse',
        specs: ['500 g', 'Natur'], aliases: ['Sojagurt'], tags: _v),
    CatalogueItem('Haferjoghurt', '🥣', 'Milch & Käse',
        specs: ['400 g', 'Natur'], aliases: ['Hafergurt'], tags: _v),
    CatalogueItem('Vegane Butter', '🧈', 'Milch & Käse',
        specs: ['250 g'], aliases: ['Margarine', 'Pflanzenbutter'], tags: _v),
    CatalogueItem('Veganer Käse', '🧀', 'Milch & Käse',
        specs: ['gerieben', 'Scheiben'], aliases: ['Pflanzenkäse'], tags: _v),
    CatalogueItem('Buttermilch', '🥛', 'Milch & Käse'),
    CatalogueItem('Butter', '🧈', 'Milch & Käse', specs: ['250 g']),
    CatalogueItem('Eier', '🥚', 'Milch & Käse',
        specs: ['6', '10', 'Bio', 'Freiland'], aliases: ['Ei']),
    CatalogueItem('Käse', '🧀', 'Milch & Käse',
        specs: ['Gouda', 'gerieben', 'Scheiben']),
    CatalogueItem('Joghurt', '🥣', 'Milch & Käse',
        specs: ['500 g', 'Natur'], aliases: ['Jogurt']),
    CatalogueItem('Quark', '🥣', 'Milch & Käse', specs: ['500 g']),
    CatalogueItem('Sahne', '🥛', 'Milch & Käse',
        specs: ['200 ml'], aliases: ['Schlagsahne']),
    CatalogueItem('Frischkäse', '🧀', 'Milch & Käse'),
    CatalogueItem('Mozzarella', '🧀', 'Milch & Käse'),
    CatalogueItem('Parmesan', '🧀', 'Milch & Käse'),
    CatalogueItem('Feta', '🧀', 'Milch & Käse', aliases: ['Schafskäse']),
    CatalogueItem('Schmand', '🥛', 'Milch & Käse',
        aliases: ['Saure Sahne', 'Crème fraîche']),

    // Fleisch & Fisch
    CatalogueItem('Hähnchen', '🍗', 'Fleisch & Fisch',
        specs: ['500 g', 'Brust'], aliases: ['Hühnchen', 'Hähnchenbrust']),
    CatalogueItem('Hackfleisch', '🥩', 'Fleisch & Fisch',
        specs: ['500 g', 'gemischt', 'Rind'], aliases: ['Hack']),
    CatalogueItem('Steak', '🥩', 'Fleisch & Fisch'),
    CatalogueItem('Wurst', '🌭', 'Fleisch & Fisch', aliases: ['Würstchen']),
    CatalogueItem('Schinken', '🥓', 'Fleisch & Fisch'),
    CatalogueItem('Speck', '🥓', 'Fleisch & Fisch', aliases: ['Bacon']),
    CatalogueItem('Salami', '🍕', 'Fleisch & Fisch'),
    CatalogueItem('Lachs', '🐟', 'Fleisch & Fisch'),
    CatalogueItem('Fisch', '🐟', 'Fleisch & Fisch'),
    CatalogueItem('Garnelen', '🦐', 'Fleisch & Fisch',
        aliases: ['Shrimps', 'Krabben']),

    // Vegan
    CatalogueItem('Tofu', '🍱', 'Vegan', specs: ['natur', '400 g'], tags: _v),
    CatalogueItem('Räuchertofu', '🍱', 'Vegan', tags: _v),
    CatalogueItem('Seidentofu', '🍮', 'Vegan', tags: _v),
    CatalogueItem('Tempeh', '🫘', 'Vegan', tags: _v),
    CatalogueItem('Seitan', '🌾', 'Vegan', tags: _v),
    CatalogueItem('Sojaschnetzel', '🫘', 'Vegan',
        aliases: ['Sojagranulat'], tags: _v),
    CatalogueItem('Vegane Hackmasse', '🌱', 'Vegan',
        specs: ['250 g'], aliases: ['Veganes Hack', 'Veggie-Hack'], tags: _v),
    CatalogueItem('Vegane Burger', '🍔', 'Vegan',
        specs: ['2×'], aliases: ['Veggie-Burger', 'Burger-Patties'], tags: _v),
    CatalogueItem('Vegane Würstchen', '🌭', 'Vegan',
        aliases: ['Veggie-Würstchen', 'Vegane Wurst'], tags: _v),
    CatalogueItem('Hummus', '🫘', 'Vegan', aliases: ['Humus'], tags: _v),
    CatalogueItem('Falafel', '🧆', 'Vegan', tags: _v),

    // Vorrat
    CatalogueItem('Nudeln', '🍝', 'Vorrat',
        specs: ['500 g', 'Spaghetti', 'Penne'], aliases: ['Pasta', 'Spaghetti']),
    CatalogueItem('Reis', '🍚', 'Vorrat', specs: ['1 kg', 'Basmati']),
    CatalogueItem('Mehl', '🌾', 'Vorrat', specs: ['1 kg', 'Type 405']),
    CatalogueItem('Zucker', '🧂', 'Vorrat', specs: ['1 kg']),
    CatalogueItem('Salz', '🧂', 'Vorrat'),
    CatalogueItem('Pfeffer', '🧂', 'Vorrat'),
    CatalogueItem('Öl', '🫒', 'Vorrat',
        specs: ['Olivenöl', 'Rapsöl'], aliases: ['Olivenöl', 'Rapsöl']),
    CatalogueItem('Essig', '🫙', 'Vorrat'),
    CatalogueItem('Haferflocken', '🌾', 'Vorrat',
        specs: ['500 g', 'zart'], tags: _v),
    CatalogueItem('Chiasamen', '🌱', 'Vorrat', aliases: ['Chia'], tags: _v),
    CatalogueItem('Leinsamen', '🌾', 'Vorrat', tags: _v),
    CatalogueItem('Hefeflocken', '🧀', 'Vorrat', tags: _v),
    CatalogueItem('Agavendicksaft', '🍯', 'Vorrat',
        aliases: ['Agavensirup'], tags: _v),
    CatalogueItem('Kokosmilch', '🥥', 'Vorrat',
        specs: ['400 ml'], tags: _v),
    CatalogueItem('Müsli', '🥣', 'Vorrat', aliases: ['Cornflakes']),
    CatalogueItem('Honig', '🍯', 'Vorrat'),
    CatalogueItem('Marmelade', '🍓', 'Vorrat', aliases: ['Konfitüre']),
    CatalogueItem('Nutella', '🍫', 'Vorrat', aliases: ['Nuss-Nougat-Creme']),
    CatalogueItem('Erdnussbutter', '🥜', 'Vorrat'),
    CatalogueItem('Tomatensoße', '🥫', 'Vorrat',
        aliases: ['Passata', 'Tomatensauce', 'Dosentomaten']),
    CatalogueItem('Ketchup', '🍅', 'Vorrat'),
    CatalogueItem('Senf', '🌭', 'Vorrat'),
    CatalogueItem('Mayonnaise', '🥚', 'Vorrat', aliases: ['Mayo']),
    CatalogueItem('Brühe', '🍲', 'Vorrat', aliases: ['Gemüsebrühe']),
    CatalogueItem('Linsen', '🫘', 'Vorrat',
        specs: ['rot', 'Beluga'], tags: _v),
    CatalogueItem('Kichererbsen', '🫘', 'Vorrat', specs: ['Dose'], tags: _v),
    CatalogueItem('Kidneybohnen', '🫘', 'Vorrat', specs: ['Dose'], tags: _v),
    CatalogueItem('Bohnen', '🫘', 'Vorrat', tags: _v),
    CatalogueItem('Thunfisch', '🥫', 'Vorrat'),
    CatalogueItem('Kaffee', '☕', 'Vorrat',
        specs: ['500 g', 'Bohnen', 'gemahlen']),
    CatalogueItem('Tee', '🍵', 'Vorrat', specs: ['Grüntee', 'Pfefferminz']),
    CatalogueItem('Backpulver', '🧁', 'Vorrat', aliases: ['Hefe']),
    CatalogueItem('Gewürze', '🌶️', 'Vorrat', aliases: ['Paprikapulver']),
    CatalogueItem('Nüsse', '🥜', 'Vorrat',
        aliases: ['Walnüsse', 'Mandeln', 'Erdnüsse']),

    // Getränke
    CatalogueItem('Wasser', '💧', 'Getränke',
        specs: ['6×', 'still', 'medium'], aliases: ['Mineralwasser', 'Sprudel']),
    CatalogueItem('Saft', '🧃', 'Getränke',
        specs: ['1 L', 'Orange', 'Apfel'], aliases: ['Orangensaft', 'Apfelsaft']),
    CatalogueItem('Cola', '🥤', 'Getränke', specs: ['1,5 L', 'Zero']),
    CatalogueItem('Limo', '🥤', 'Getränke', aliases: ['Limonade', 'Spezi']),
    CatalogueItem('Bier', '🍺', 'Getränke',
        specs: ['Kasten', '6×'], aliases: ['Pils']),
    CatalogueItem('Wein', '🍷', 'Getränke',
        specs: ['rot', 'weiß'], aliases: ['Rotwein', 'Weißwein']),
    CatalogueItem('Sekt', '🍾', 'Getränke', aliases: ['Prosecco', 'Champagner']),
    CatalogueItem('Eistee', '🧋', 'Getränke'),
    CatalogueItem('Mate', '🧉', 'Getränke', aliases: ['Club-Mate']),
    CatalogueItem('Eiswürfel', '🧊', 'Getränke', aliases: ['Crushed Ice']),

    // Süßes & Snacks
    CatalogueItem('Schokolade', '🍫', 'Süßes & Snacks', aliases: ['Schoko']),
    CatalogueItem('Chips', '🥔', 'Süßes & Snacks', specs: ['Paprika', 'Salz']),
    CatalogueItem('Kekse', '🍪', 'Süßes & Snacks', aliases: ['Cookies']),
    CatalogueItem('Gummibärchen', '🧸', 'Süßes & Snacks',
        aliases: ['Fruchtgummi']),
    CatalogueItem('Popcorn', '🍿', 'Süßes & Snacks'),
    CatalogueItem('Salzstangen', '🥨', 'Süßes & Snacks'),
    CatalogueItem('Erdnüsse', '🥜', 'Süßes & Snacks'),
    CatalogueItem('Bonbons', '🍬', 'Süßes & Snacks'),
    CatalogueItem('Müsliriegel', '🍫', 'Süßes & Snacks'),

    // Tiefkühl
    CatalogueItem('Pizza', '🍕', 'Tiefkühl', aliases: ['TK-Pizza']),
    CatalogueItem('Eis', '🍨', 'Tiefkühl', aliases: ['Eiscreme', 'Speiseeis']),
    CatalogueItem('Pommes', '🍟', 'Tiefkühl'),
    CatalogueItem('TK-Gemüse', '🥦', 'Tiefkühl',
        aliases: ['Erbsen', 'Rahmspinat']),
    CatalogueItem('Fischstäbchen', '🐟', 'Tiefkühl'),
    CatalogueItem('Beeren TK', '🫐', 'Tiefkühl'),
    CatalogueItem('Gyoza', '🥟', 'Tiefkühl',
        aliases: ['Gyozas', 'Dumplings', 'Teigtaschen']),
    CatalogueItem('Vegane Gyoza', '🥟', 'Tiefkühl',
        aliases: ['Gemüse-Gyoza'], tags: _v),
    CatalogueItem('Edamame', '🫛', 'Tiefkühl', tags: _v),

    // Drogerie
    CatalogueItem('Zahnpasta', '🪥', 'Drogerie', aliases: ['Zahncreme']),
    CatalogueItem('Zahnbürste', '🪥', 'Drogerie'),
    CatalogueItem('Zahnseide', '🦷', 'Drogerie'),
    CatalogueItem('Shampoo', '🧴', 'Drogerie'),
    CatalogueItem('Duschgel', '🧴', 'Drogerie'),
    CatalogueItem('Seife', '🧼', 'Drogerie', aliases: ['Handseife']),
    CatalogueItem('Deo', '🧴', 'Drogerie', aliases: ['Deodorant']),
    CatalogueItem('Sonnencreme', '🧴', 'Drogerie', aliases: ['Sonnenschutz']),
    CatalogueItem('Taschentücher', '🤧', 'Drogerie', aliases: ['Tempos']),
    CatalogueItem('Wattepads', '⚪', 'Drogerie', aliases: ['Wattestäbchen']),
    CatalogueItem('Rasierer', '🪒', 'Drogerie', aliases: ['Rasierklingen']),
    CatalogueItem('Pflaster', '🩹', 'Drogerie'),
    CatalogueItem('Tampons', '🩸', 'Drogerie', aliases: ['Binden']),
    CatalogueItem('Creme', '🧴', 'Drogerie', aliases: ['Handcreme']),
    CatalogueItem('Windeln', '👶', 'Drogerie'),

    // Haushalt
    CatalogueItem('Toilettenpapier', '🧻', 'Haushalt',
        specs: ['8×', '3-lagig'], aliases: ['Klopapier', 'Klorolle']),
    CatalogueItem('Küchenrolle', '🧻', 'Haushalt', aliases: ['Küchenpapier']),
    CatalogueItem('Spülmittel', '🫧', 'Haushalt', aliases: ['Spüli']),
    CatalogueItem('Spülmaschinentabs', '🫧', 'Haushalt', aliases: ['Tabs']),
    CatalogueItem('Waschmittel', '🧺', 'Haushalt'),
    CatalogueItem('Weichspüler', '🧺', 'Haushalt'),
    CatalogueItem('Müllbeutel', '🗑️', 'Haushalt', aliases: ['Müllsäcke']),
    CatalogueItem('Schwämme', '🧽', 'Haushalt', aliases: ['Schwamm']),
    CatalogueItem('Putzmittel', '🧹', 'Haushalt', aliases: ['Allzweckreiniger']),
    CatalogueItem('Alufolie', '🥡', 'Haushalt', aliases: ['Frischhaltefolie']),
    CatalogueItem('Backpapier', '📜', 'Haushalt'),
    CatalogueItem('Batterien', '🔋', 'Haushalt'),
    CatalogueItem('Glühbirne', '💡', 'Haushalt', aliases: ['Lampe', 'LED']),
    CatalogueItem('Kerzen', '🕯️', 'Haushalt', aliases: ['Teelichter']),
    CatalogueItem('Servietten', '🧻', 'Haushalt'),
    CatalogueItem('Pappteller', '🍽️', 'Haushalt', aliases: ['Pappbecher']),
    CatalogueItem('Katzenfutter', '🐈', 'Haushalt', aliases: ['Tierfutter']),
    CatalogueItem('Hundefutter', '🐕', 'Haushalt'),
    CatalogueItem('Blumen', '💐', 'Haushalt'),
  ];

  // ------------------------------------------------------------- lookups

  static final Map<String, CatalogueItem> _byKey = () {
    final map = <String, CatalogueItem>{};
    for (final item in items) {
      map.putIfAbsent(fold(item.name), () => item);
    }
    // Aliases only fill gaps, never shadow a real item name.
    for (final item in items) {
      for (final alias in item.aliases) {
        map.putIfAbsent(fold(alias), () => item);
      }
    }
    return map;
  }();

  /// Catalogue entry for [name] (case/umlaut-insensitive, aliases too).
  static CatalogueItem? lookup(String name) => _byKey[fold(name)];

  static ShoppingCategory? category(String name) {
    final key = fold(stripLeadingEmoji(name).$2);
    for (final c in categories) {
      if (fold(c.name) == key) return c;
    }
    return null;
  }

  /// Canonical name when [name] is a built-in category, else [name].
  static String canonicalCategory(String name) =>
      category(name)?.name ?? name.trim();

  /// Emoji for a category heading: built-in emoji, the heading's own
  /// leading emoji, or 📦.
  static String categoryEmoji(String name) {
    final known = category(name);
    if (known != null) return known.emoji;
    return stripLeadingEmoji(name).$1 ?? fallbackEmoji;
  }

  /// Heading text without a leading emoji (for display).
  static String categoryLabel(String name) {
    final known = category(name);
    if (known != null) return known.name;
    return stripLeadingEmoji(name).$2;
  }

  /// Default sort index of a category (unknown → just before Sonstiges).
  static int categoryIndex(String name) {
    final known = category(name);
    if (known == null) return categories.length - 1;
    final i = categories.indexOf(known);
    // Sonstiges always sorts after unknown, user-made headings.
    return known.name == fallbackCategory ? categories.length : i;
  }

  static List<CatalogueItem> itemsIn(String category) {
    final key = fold(category);
    return [for (final i in items) if (fold(i.category) == key) i];
  }

  // ------------------------------------------------------------- search

  /// Ranks catalogue items (plus [extra] user-made items) against [query].
  ///
  /// Exact name/alias > prefix > contains > the query contains the item
  /// ("Hafermilch" → Milch) > a shared word part of 5+ letters
  /// ("Hafermilch" → Haferflocken, Buttermilch).
  static List<CatalogueMatch> search(
    String query, {
    Iterable<CatalogueItem> extra = const [],
    int limit = 12,
  }) {
    final q = fold(query);
    if (q.isEmpty) return const [];
    final seen = <String>{};
    final hits = <CatalogueMatch>[];
    for (final item in [...extra, ...items]) {
      final key = fold(item.name);
      if (!seen.add(key)) continue;
      var best = _score(q, key);
      for (final alias in item.aliases) {
        final s = _score(q, fold(alias));
        if (s > best) best = s - 1; // the real name wins ties
      }
      // "vegan" / "veg" lists everything tagged vegan, below name hits.
      if (best < scoreTag && q.length >= 3 && item.tags.any((t) => fold(t).startsWith(q))) {
        best = scoreTag;
      }
      if (best > 0) hits.add(CatalogueMatch(item, best));
    }
    hits.sort((a, b) {
      final byScore = b.score.compareTo(a.score);
      if (byScore != 0) return byScore;
      return a.item.name.length.compareTo(b.item.name.length);
    });
    return hits.length > limit ? hits.sublist(0, limit) : hits;
  }

  static int _score(String q, String key) {
    if (key == q) return scoreExact;
    if (key.startsWith(q)) return scorePrefix;
    if (key.split(RegExp(r'[\s-]')).any((w) => w.startsWith(q))) return 70;
    if (key.contains(q)) return 60;
    if (key.length >= 4 && q.contains(key)) return 50;
    if (q.length >= 5 && _sharesPart(q, key, 5)) return 30;
    return 0;
  }

  static bool _sharesPart(String a, String b, int n) {
    if (b.length < n) return false;
    for (var i = 0; i + n <= a.length; i++) {
      if (b.contains(a.substring(i, i + n))) return true;
    }
    return false;
  }

  /// Lowercase and fold umlauts/ß so "apfel" finds "Äpfel".
  static String fold(String s) => s
      .trim()
      .toLowerCase()
      .replaceAll('ä', 'a')
      .replaceAll('ö', 'o')
      .replaceAll('ü', 'u')
      .replaceAll('ß', 'ss')
      .replaceAll(RegExp(r'\s+'), ' ');

  // ------------------------------------------------------------- parsing

  static final _unitPattern =
      r'(kg|g|gr|mg|l|ltr|liter|ml|cl|x|×|stk\.?|stück|pck\.?|packung(?:en)?|pkg|dose(?:n)?|flasche(?:n)?|becher|bund|beutel|rolle(?:n)?|kasten)';

  static final _trailing = RegExp(
    '^(.*\\S)\\s+(\\d+(?:[.,]\\d+)?)\\s*$_unitPattern?\\.?\$',
    caseSensitive: false,
    unicode: true,
  );

  static final _leading = RegExp(
    '^(\\d+(?:[.,]\\d+)?)\\s*$_unitPattern?\\.?\\s+(\\D.*)\$',
    caseSensitive: false,
    unicode: true,
  );

  /// Parses `Milch 2L`, `500g Mehl`, `2x Spülmittel`, `Eier 10` or the
  /// file format `Eier · 10 · Bio` into name + normalised spec.
  static ParsedEntry parseEntry(String input) {
    final text = input.trim().replaceAll(RegExp(r'\s+'), ' ');
    final dot = text.indexOf('·');
    if (dot > 0) {
      return ParsedEntry(
        text.substring(0, dot).trim(),
        text.substring(dot + 1).trim(),
      );
    }
    final t = _trailing.firstMatch(text);
    if (t != null) {
      return ParsedEntry(t.group(1)!.trim(), _formatAmount(t.group(2)!, t.group(3)));
    }
    final l = _leading.firstMatch(text);
    if (l != null) {
      return ParsedEntry(l.group(3)!.trim(), _formatAmount(l.group(1)!, l.group(2)));
    }
    return ParsedEntry(text, '');
  }

  static String _formatAmount(String number, String? unit) {
    final n = number.replaceAll('.', ',');
    if (unit == null || unit.isEmpty) return n;
    final u = unit.toLowerCase().replaceAll('.', '');
    switch (u) {
      case 'x':
      case '×':
        return '$n×';
      case 'l':
      case 'ltr':
      case 'liter':
        return '$n L';
      case 'gr':
      case 'g':
        return '$n g';
      case 'stk':
      case 'stück':
        return '$n Stk';
      case 'pck':
      case 'pkg':
      case 'packung':
      case 'packungen':
        return '$n Pck';
      case 'kg':
      case 'mg':
      case 'ml':
      case 'cl':
        return '$n $u';
      default:
        // Dose, Flasche, Becher, Bund, … keep their capitalised noun.
        return '$n ${u[0].toUpperCase()}${u.substring(1)}';
    }
  }

  // The analyzer's regexp validator doesn't know the Unicode property
  // escapes the Dart VM supports (covered by tests).
  static final _emojiPrefix = RegExp(
    // ignore: valid_regexps
    r'^(\p{Extended_Pictographic}(?:\uFE0F|\u200D\p{Extended_Pictographic}|[\u{1F3FB}-\u{1F3FF}])*)\s*(.*)$',
    unicode: true,
  );

  /// Splits a leading emoji off [text]: `🍎 Äpfel` → (`🍎`, `Äpfel`).
  static (String?, String) stripLeadingEmoji(String text) {
    final m = _emojiPrefix.firstMatch(text.trim());
    if (m == null) return (null, text.trim());
    return (m.group(1), m.group(2)!.trim());
  }

  /// Starter lists for frame 11 / the "Start with" choice in frame 09.
  static const templates = <ShoppingTemplate>[
    ShoppingTemplate('Zuhause', '🏠', 'Groceries',
        ['Milch', 'Brot', 'Eier', 'Butter', 'Äpfel', 'Bananen', 'Kaffee']),
    ShoppingTemplate('Drogerie', '🧴', 'Bathroom',
        ['Zahnpasta', 'Duschgel', 'Shampoo', 'Toilettenpapier']),
    ShoppingTemplate('Party', '🎉', 'Snacks, drinks',
        ['Chips', 'Salzstangen', 'Bier', 'Cola', 'Eiswürfel', 'Servietten']),
  ];
}

/// A starter list.
class ShoppingTemplate {
  const ShoppingTemplate(this.title, this.icon, this.subtitle, this.items);

  final String title;
  final String icon;
  final String subtitle;
  final List<String> items;
}
