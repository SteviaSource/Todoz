import 'shopping_catalogue.dart';

/// One line on a shopping list: `- [ ] 🍎 Äpfel · 1 kg` (+ `> note`).
class ShoppingItem {
  const ShoppingItem({
    required this.name,
    this.spec = '',
    this.emoji,
    this.note = '',
    this.category,
    this.bought = false,
  });

  final String name;
  final String spec;

  /// Leading emoji written in the file, if any. Display falls back to the
  /// catalogue emoji, then 📦 (see [displayEmoji]).
  final String? emoji;
  final String note;

  /// Category heading the item lives (or lived, when bought) under. Null
  /// for a bought item whose category comes from the catalogue.
  final String? category;
  final bool bought;

  /// Identity used by every list operation (case/umlaut-insensitive name).
  String get key => ShoppingCatalogue.fold(name);

  String get displayEmoji =>
      emoji ?? ShoppingCatalogue.lookup(name)?.emoji ?? ShoppingCatalogue.fallbackEmoji;

  /// Category for display/grouping: own > catalogue > Sonstiges.
  String get effectiveCategory =>
      category ??
      ShoppingCatalogue.lookup(name)?.category ??
      ShoppingCatalogue.fallbackCategory;

  bool get hasNote => note.trim().isNotEmpty;

  ShoppingItem copyWith({
    String? name,
    String? spec,
    String? emoji,
    bool clearEmoji = false,
    String? note,
    String? category,
    bool? bought,
  }) {
    return ShoppingItem(
      name: name ?? this.name,
      spec: spec ?? this.spec,
      emoji: clearEmoji ? null : (emoji ?? this.emoji),
      note: note ?? this.note,
      category: category ?? this.category,
      bought: bought ?? this.bought,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ShoppingItem &&
      other.name == name &&
      other.spec == spec &&
      other.emoji == emoji &&
      other.note == note &&
      other.category == category &&
      other.bought == bought;

  @override
  int get hashCode => Object.hash(name, spec, emoji, note, category, bought);

  @override
  String toString() => 'ShoppingItem($name · $spec, $category, bought: $bought)';
}

/// A shopping list stored as `<vault>/Todoz/einkauf/<slug>.md`.
///
/// ```
/// ---
/// title: Zuhause
/// icon: 🏠
/// order: [Obst & Gemüse, Brot & Backwaren]
/// ---
/// ## Obst & Gemüse
/// - [ ] 🍎 Äpfel · 1 kg
///   > die kleinen am Strauch
/// ## Zuletzt gekauft
/// - [x] Brot
/// ```
///
/// Parsing is forgiving because the files are edited by hand in Obsidian:
/// missing frontmatter, odd spacing, `*`/`+` bullets, bullets without a
/// checkbox, items above the first heading, `- [x]` under a category and
/// `- [ ]` under "Zuletzt gekauft" all work. Unknown headings stay their
/// own category; unknown frontmatter keys and free text are preserved.
class ShoppingList {
  const ShoppingList({
    required this.fileName,
    required this.title,
    this.icon = defaultIcon,
    this.order = const [],
    this.items = const [],
    this.bought = const [],
    this.extraFrontmatter = const [],
    this.preamble = const [],
    this.sectionExtras = const {},
  });

  static const folder = 'Todoz/einkauf';
  static const boughtHeading = 'Zuletzt gekauft';
  static const boughtCap = 30;
  static const defaultIcon = '🛒';

  final String fileName;
  final String title;
  final String icon;

  /// User's category order (frontmatter `order:`), may be empty.
  final List<String> order;

  /// Open items, in file order.
  final List<ShoppingItem> items;

  /// Recently bought, newest first, capped at [boughtCap] when written.
  final List<ShoppingItem> bought;

  /// Unknown frontmatter lines, written back verbatim.
  final List<String> extraFrontmatter;

  /// Free text above the first heading.
  final List<String> preamble;

  /// Free text inside category sections, keyed by category.
  final Map<String, List<String>> sectionExtras;

  String get slug => fileName.endsWith('.md')
      ? fileName.substring(0, fileName.length - 3)
      : fileName;

  /// Vault-relative path, e.g. `Todoz/einkauf/zuhause.md`.
  String get path => '$folder/$fileName';

  int get openCount => items.length;

  ShoppingList copyWith({
    String? title,
    String? icon,
    List<String>? order,
    List<ShoppingItem>? items,
    List<ShoppingItem>? bought,
  }) {
    return ShoppingList(
      fileName: fileName,
      title: title ?? this.title,
      icon: icon ?? this.icon,
      order: order ?? this.order,
      items: items ?? this.items,
      bought: bought ?? this.bought,
      extraFrontmatter: extraFrontmatter,
      preamble: preamble,
      sectionExtras: sectionExtras,
    );
  }

  // ------------------------------------------------------------ queries

  ShoppingItem? openItem(String name) {
    final key = ShoppingCatalogue.fold(name);
    for (final i in items) {
      if (i.key == key) return i;
    }
    return null;
  }

  ShoppingItem? boughtItem(String name) {
    final key = ShoppingCatalogue.fold(name);
    for (final i in bought) {
      if (i.key == key) return i;
    }
    return null;
  }

  bool contains(String name) => openItem(name) != null;

  /// Categories that have open items, in display (= file) order.
  List<String> get categories {
    final present = <String>[];
    for (final i in items) {
      final c = i.effectiveCategory;
      if (!present.contains(c)) present.add(c);
    }
    return sortCategories(present);
  }

  /// Sorts [names] by the list's `order:`, then the catalogue's default
  /// order, keeping the given order for ties.
  List<String> sortCategories(Iterable<String> names) {
    final list = names.toList();
    final folded = [for (final o in order) ShoppingCatalogue.fold(o)];
    int rank(String c) {
      final i = folded.indexOf(ShoppingCatalogue.fold(c));
      if (i >= 0) return i;
      return 1000 + ShoppingCatalogue.categoryIndex(c);
    }

    final indexed = [for (var i = 0; i < list.length; i++) (i, list[i])];
    indexed.sort((a, b) {
      final r = rank(a.$2).compareTo(rank(b.$2));
      return r != 0 ? r : a.$1.compareTo(b.$1);
    });
    return [for (final e in indexed) e.$2];
  }

  /// Every category the settings screen can reorder: built-in ones plus
  /// any the user made, in the current effective order.
  List<String> get allCategories {
    final names = <String>[
      for (final c in ShoppingCatalogue.categories) c.name,
    ];
    for (final c in [...order, ...items.map((i) => i.effectiveCategory)]) {
      final canon = ShoppingCatalogue.canonicalCategory(c);
      if (!names.any((n) => ShoppingCatalogue.fold(n) == ShoppingCatalogue.fold(canon))) {
        names.add(canon);
      }
    }
    return sortCategories(names);
  }

  List<ShoppingItem> itemsIn(String category) {
    final key = ShoppingCatalogue.fold(category);
    return [
      for (final i in items)
        if (ShoppingCatalogue.fold(i.effectiveCategory) == key) i,
    ];
  }

  // ------------------------------------------------------------ operations
  //
  // Pure and name-based, so the repository can re-apply them to a freshly
  // read file before writing (merging with concurrent edits).

  /// Adds [item] as open. No-op when an open item with that name exists
  /// (the spec is filled in if the existing one had none). A matching
  /// bought entry is taken off "Zuletzt gekauft".
  ShoppingList addItem(ShoppingItem item) {
    final existing = openItem(item.name);
    if (existing != null) {
      if (existing.spec.isEmpty && item.spec.isNotEmpty) {
        return updateItem(existing.name, existing.copyWith(spec: item.spec));
      }
      return this;
    }
    final prior = boughtItem(item.name);
    final added = ShoppingItem(
      name: item.name.trim(),
      spec: item.spec.isNotEmpty ? item.spec : (prior?.spec ?? ''),
      emoji: item.emoji ?? prior?.emoji,
      note: item.note.isNotEmpty ? item.note : (prior?.note ?? ''),
      category: _canonCategory(item.category ?? prior?.category ?? item.effectiveCategory),
    );
    return copyWith(
      items: [...items, added],
      bought: [for (final b in bought) if (b.key != item.key) b],
    );
  }

  /// Moves the open item [name] to the top of "Zuletzt gekauft".
  ShoppingList markBought(String name) {
    final item = openItem(name);
    if (item == null) return this;
    final rest = [...items]..removeAt(items.indexOf(item));
    final entry = item.copyWith(bought: true);
    return copyWith(
      items: rest,
      bought: [entry, for (final b in bought) if (b.key != item.key) b]
          .take(boughtCap)
          .toList(),
    );
  }

  /// Puts the bought item [name] back on the list, into the category it
  /// was remembered under (else the catalogue's, else Sonstiges).
  ShoppingList markOpen(String name) {
    final item = boughtItem(name);
    if (item == null) return this;
    final remaining = [for (final b in bought) if (b.key != item.key) b];
    if (contains(name)) return copyWith(bought: remaining);
    return copyWith(
      items: [
        ...items,
        item.copyWith(bought: false, category: _canonCategory(item.effectiveCategory)),
      ],
      bought: remaining,
    );
  }

  /// Removes the open item [name] (not to "bought": it's just gone).
  ShoppingList removeItem(String name) {
    final key = ShoppingCatalogue.fold(name);
    final index = items.indexWhere((i) => i.key == key);
    if (index < 0) return this;
    return copyWith(items: [...items]..removeAt(index));
  }

  /// Replaces the open item [originalName] with [updated] (spec, note,
  /// category, rename). No-op when it's gone.
  ShoppingList updateItem(String originalName, ShoppingItem updated) {
    final key = ShoppingCatalogue.fold(originalName);
    var done = false;
    final next = <ShoppingItem>[];
    for (final i in items) {
      if (!done && i.key == key) {
        done = true;
        next.add(updated.copyWith(
          bought: false,
          category: _canonCategory(updated.effectiveCategory),
        ));
      } else {
        next.add(i);
      }
    }
    return done ? copyWith(items: next) : this;
  }

  ShoppingList clearBought() => copyWith(bought: const []);

  static String _canonCategory(String c) => ShoppingCatalogue.canonicalCategory(c);

  // ------------------------------------------------------------ Markdown

  static final _heading = RegExp(r'^(#{1,6})\s+(.*?)\s*#*\s*$');
  static final _bullet = RegExp(r'^\s*[-*+]\s+(?:\[([ xX]?)\]\s*)?(.*)$');
  static final _bareCheckbox = RegExp(r'^\s*[-*+]?\s*\[([ xX]?)\]\s*(.*)$');
  static final _note = RegExp(r'^\s*>\s?(.*)$');
  static final _categoryComment = RegExp(r'\s*%%\s*(.*?)\s*%%\s*$');
  static final _specSplit = RegExp(r'\s*·\s*');

  static bool isBoughtHeading(String text) {
    final key = ShoppingCatalogue.fold(ShoppingCatalogue.stripLeadingEmoji(text).$2);
    return key == 'zuletzt gekauft' || key == 'recently bought' || key == 'gekauft';
  }

  /// Parses a list file. [fileName] gives the fallback title.
  static ShoppingList parse(String content, {required String fileName}) {
    final lines = content.replaceAll('\r\n', '\n').replaceAll('\r', '\n').split('\n');
    var start = 0;
    String? title;
    String? icon;
    var order = <String>[];
    final extraFm = <String>[];

    // ---- frontmatter
    if (lines.isNotEmpty && lines.first.trim() == '---') {
      final end = lines.indexWhere((l) => l.trim() == '---' || l.trim() == '...', 1);
      if (end > 0) {
        String? currentKey;
        for (final raw in lines.sublist(1, end)) {
          final kv = RegExp(r'^([A-Za-z0-9_-]+)\s*:\s*(.*)$').firstMatch(raw);
          if (kv != null) {
            currentKey = kv.group(1)!.toLowerCase();
            final value = kv.group(2)!.trim();
            switch (currentKey) {
              case 'title':
                title = _unquote(value);
                continue;
              case 'icon':
                icon = _unquote(value);
                continue;
              case 'order':
                order = _parseFlowList(value);
                continue;
            }
            extraFm.add(raw);
            continue;
          }
          final item = RegExp(r'^\s+-\s*(.*)$').firstMatch(raw) ??
              RegExp(r'^-\s+(.*)$').firstMatch(raw);
          if (currentKey == 'order' && item != null) {
            final v = _unquote(item.group(1)!.trim());
            if (v.isNotEmpty) order.add(v);
            continue;
          }
          if (currentKey == 'title' || currentKey == 'icon' || currentKey == 'order') {
            continue; // stray continuation of a key we own
          }
          extraFm.add(raw);
        }
        start = end + 1;
      }
    }

    // ---- body
    final open = <ShoppingItem>[];
    final handChecked = <ShoppingItem>[];
    final boughtList = <ShoppingItem>[];
    final preamble = <String>[];
    final extras = <String, List<String>>{};
    String? section; // null = above the first heading
    var inBought = false;
    var sawHeading = false;
    int? lastOpen;
    int? lastChecked;
    int? lastBought;

    void resetLast() => lastOpen = lastChecked = lastBought = null;

    for (final raw in lines.sublist(start)) {
      final line = raw.trimRight();
      if (line.trim().isEmpty) {
        resetLast();
        if (!sawHeading) preamble.add(''); // keep paragraphs apart
        continue;
      }

      final h = _heading.firstMatch(line);
      if (h != null && !(h.group(1)!.length == 1 && !sawHeading)) {
        sawHeading = true;
        resetLast();
        final text = h.group(2)!.trim();
        if (isBoughtHeading(text)) {
          inBought = true;
          section = null;
        } else {
          inBought = false;
          section = text.isEmpty ? ShoppingCatalogue.fallbackCategory : _canonCategory(text);
        }
        continue;
      }

      final n = _note.firstMatch(line);
      if (n != null && (lastOpen != null || lastChecked != null || lastBought != null)) {
        final text = n.group(1)!;
        ShoppingItem withNote(ShoppingItem i) =>
            i.copyWith(note: i.note.isEmpty ? text : '${i.note}\n$text');
        if (lastOpen != null) {
          open[lastOpen!] = withNote(open[lastOpen!]);
        } else if (lastChecked != null) {
          handChecked[lastChecked!] = withNote(handChecked[lastChecked!]);
        } else {
          boughtList[lastBought!] = withNote(boughtList[lastBought!]);
        }
        continue;
      }

      final b = _bullet.firstMatch(line) ??
          (line.trimLeft().startsWith('[') ? _bareCheckbox.firstMatch(line) : null);
      if (b != null) {
        final checked = (b.group(1) ?? '').toLowerCase() == 'x';
        final item = _parseItemText(b.group(2)!);
        if (item == null) {
          resetLast();
          (section == null ? preamble : extras.putIfAbsent(section, () => [])).add(raw);
          continue;
        }
        resetLast();
        if (inBought) {
          if (checked) {
            boughtList.add(item.copyWith(bought: true));
            lastBought = boughtList.length - 1;
          } else {
            open.add(item.copyWith(
              category: _canonCategory(item.effectiveCategory),
            ));
            lastOpen = open.length - 1;
          }
        } else {
          final cat = section ?? _canonCategory(item.effectiveCategory);
          if (checked) {
            handChecked.add(item.copyWith(bought: true, category: cat));
            lastChecked = handChecked.length - 1;
          } else {
            open.add(item.copyWith(category: cat));
            lastOpen = open.length - 1;
          }
        }
        continue;
      }

      // Free text: keep it where it was.
      resetLast();
      if (inBought) continue; // nothing sensible to keep it with
      (section == null ? preamble : extras.putIfAbsent(section, () => [])).add(raw);
    }

    // Items ticked by hand under a category count as just bought.
    final allBought = <ShoppingItem>[];
    for (final i in [...handChecked, ...boughtList]) {
      if (allBought.any((b) => b.key == i.key)) continue;
      allBought.add(i);
    }

    return ShoppingList(
      fileName: fileName,
      title: (title == null || title.isEmpty) ? titleFromFileName(fileName) : title,
      icon: (icon == null || icon.isEmpty) ? defaultIcon : icon,
      order: order,
      items: open,
      bought: allBought.take(boughtCap).toList(),
      extraFrontmatter: extraFm,
      preamble: _trimBlank(preamble),
      sectionExtras: extras,
    );
  }

  static ShoppingItem? _parseItemText(String text) {
    var t = text.trim();
    String? category;
    final c = _categoryComment.firstMatch(t);
    if (c != null) {
      final v = c.group(1)!.trim();
      if (v.isNotEmpty) category = _canonCategory(v);
      t = t.substring(0, c.start).trim();
    }
    final (emoji, rest) = ShoppingCatalogue.stripLeadingEmoji(t);
    final parts = rest.split(_specSplit);
    final name = parts.first.trim();
    if (name.isEmpty) return null;
    final spec = parts.skip(1).map((s) => s.trim()).where((s) => s.isNotEmpty).join(' · ');
    return ShoppingItem(name: name, spec: spec, emoji: emoji, category: category);
  }

  /// Serialises the list (sections in display order, bought last).
  String toMarkdown() {
    final b = StringBuffer()
      ..writeln('---')
      ..writeln('title: ${_yamlScalar(title)}')
      ..writeln('icon: ${_yamlScalar(icon)}');
    if (order.isNotEmpty) {
      b.writeln('order: [${order.map(_yamlFlowItem).join(', ')}]');
    }
    for (final l in extraFrontmatter) {
      b.writeln(l);
    }
    b.writeln('---');
    if (preamble.isNotEmpty) {
      for (final l in preamble) {
        b.writeln(l);
      }
      b.writeln();
    }

    final sections = <String>[...categories];
    for (final s in sectionExtras.keys) {
      if (!sections.any((x) => ShoppingCatalogue.fold(x) == ShoppingCatalogue.fold(s))) {
        sections.add(s);
      }
    }
    for (final cat in sortCategories(sections)) {
      b.writeln('## $cat');
      for (final i in itemsIn(cat)) {
        _writeItem(b, i, checked: false);
      }
      for (final e in sectionExtras.entries) {
        if (ShoppingCatalogue.fold(e.key) == ShoppingCatalogue.fold(cat)) {
          for (final l in e.value) {
            b.writeln(l);
          }
        }
      }
    }
    if (bought.isNotEmpty) {
      b.writeln('## $boughtHeading');
      for (final i in bought.take(boughtCap)) {
        _writeItem(b, i, checked: true);
      }
    }
    return b.toString();
  }

  static void _writeItem(StringBuffer b, ShoppingItem i, {required bool checked}) {
    final emoji = i.emoji == null ? '' : '${i.emoji} ';
    final spec = i.spec.trim().isEmpty ? '' : ' · ${i.spec.trim()}';
    var line = '- [${checked ? 'x' : ' '}] $emoji${i.name}$spec';
    if (checked) {
      // Remember the category of a bought item when the catalogue wouldn't
      // know it, as an Obsidian comment (hidden in reading view).
      final fromCatalogue =
          ShoppingCatalogue.lookup(i.name)?.category ?? ShoppingCatalogue.fallbackCategory;
      final cat = i.category;
      if (cat != null && ShoppingCatalogue.fold(cat) != ShoppingCatalogue.fold(fromCatalogue)) {
        line += ' %%$cat%%';
      }
    }
    b.writeln(line);
    if (i.hasNote) {
      for (final n in i.note.split('\n')) {
        b.writeln('  > $n');
      }
    }
  }

  // ------------------------------------------------------------ helpers

  static List<String> _trimBlank(List<String> lines) {
    var s = 0, e = lines.length;
    while (s < e && lines[s].trim().isEmpty) {
      s++;
    }
    while (e > s && lines[e - 1].trim().isEmpty) {
      e--;
    }
    return lines.sublist(s, e);
  }

  static String _unquote(String v) {
    final t = v.trim();
    if (t.length >= 2 &&
        ((t.startsWith('"') && t.endsWith('"')) || (t.startsWith("'") && t.endsWith("'")))) {
      return t.substring(1, t.length - 1).replaceAll(r'\"', '"').replaceAll("''", "'");
    }
    return t;
  }

  static List<String> _parseFlowList(String value) {
    var v = value.trim();
    if (v.isEmpty) return [];
    if (v.startsWith('[') && v.endsWith(']')) v = v.substring(1, v.length - 1);
    final out = <String>[];
    final buf = StringBuffer();
    String? quote;
    for (final ch in v.split('')) {
      if (quote != null) {
        if (ch == quote) {
          quote = null;
        } else {
          buf.write(ch);
        }
      } else if (ch == '"' || ch == "'") {
        quote = ch;
      } else if (ch == ',') {
        final s = buf.toString().trim();
        if (s.isNotEmpty) out.add(s);
        buf.clear();
      } else {
        buf.write(ch);
      }
    }
    final s = buf.toString().trim();
    if (s.isNotEmpty) out.add(s);
    return out;
  }

  static final _plainSafe = RegExp(r'''^[^\s\-?:,\[\]{}#&*!|>'"%@`][^:#]*$''');

  static String _yamlScalar(String v) {
    if (v.isNotEmpty && _plainSafe.hasMatch(v) && v.trim() == v) return v;
    return '"${v.replaceAll(r'\', r'\\').replaceAll('"', r'\"')}"';
  }

  static String _yamlFlowItem(String v) {
    if (RegExp(r'[,\[\]{}"#:]').hasMatch(v) || v.trim() != v) {
      return '"${v.replaceAll('"', r'\"')}"';
    }
    return v;
  }

  /// `wochen-markt.md` → `Wochen markt`.
  static String titleFromFileName(String fileName) {
    var t = fileName.endsWith('.md') ? fileName.substring(0, fileName.length - 3) : fileName;
    t = t.replaceAll(RegExp(r'[-_]+'), ' ').trim();
    if (t.isEmpty) return 'Einkauf';
    return t[0].toUpperCase() + t.substring(1);
  }

  /// File-system friendly slug: `Wochenmarkt Süd` → `wochenmarkt-sued`.
  static String slugify(String title) {
    final s = title
        .toLowerCase()
        .replaceAll('ä', 'ae')
        .replaceAll('ö', 'oe')
        .replaceAll('ü', 'ue')
        .replaceAll('ß', 'ss')
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    return s.isEmpty ? 'liste' : s;
  }
}
