/// Seed item used to populate the default vocabulary deck on first launch.
class SeedWordItem {
  const SeedWordItem({
    required this.wordRussian,
    required this.wordUzbek,
    required this.categoryNote,
  });

  final String wordRussian;
  final String wordUzbek;
  final String categoryNote;
}

class SeedData {
  SeedData._();

  static const String initialDeckTitle = '«УЛИЦА – KO‘CHA» - 3';
  static const String nounsCategory = 'Ot (Ko‘cha va tashkilotlar)';
  static const String verbsCategory = 'Fe’l';

  /// All 47 initial vocabulary entries (22 nouns + 25 verbs).
  static const List<SeedWordItem> initialWords = [
    // 22 street / object / organization nouns
    SeedWordItem(
      wordUzbek: 'bog‘',
      wordRussian: 'сад',
      categoryNote: nounsCategory,
    ),
    SeedWordItem(
      wordUzbek: 'to‘siq',
      wordRussian: 'забор, ограда',
      categoryNote: nounsCategory,
    ),
    SeedWordItem(
      wordUzbek: 'qatorlar',
      wordRussian: 'ряды',
      categoryNote: nounsCategory,
    ),
    SeedWordItem(
      wordUzbek: 'ustun',
      wordRussian: 'столбец, колонка',
      categoryNote: nounsCategory,
    ),
    SeedWordItem(
      wordUzbek: 'yo‘l harakati',
      wordRussian: 'дорожное движение',
      categoryNote: nounsCategory,
    ),
    SeedWordItem(
      wordUzbek: 'svetofor',
      wordRussian: 'светофоры',
      categoryNote: nounsCategory,
    ),
    SeedWordItem(
      wordUzbek: 'axlat qutisi',
      wordRussian: 'мусорный ящик',
      categoryNote: nounsCategory,
    ),
    SeedWordItem(
      wordUzbek: 'axlat qudug‘i',
      wordRussian: 'мусорная яма',
      categoryNote: nounsCategory,
    ),
    SeedWordItem(
      wordUzbek: 'axlat chiqindi',
      wordRussian: 'мусор',
      categoryNote: nounsCategory,
    ),
    SeedWordItem(
      wordUzbek: 'quduq',
      wordRussian: 'колодец',
      categoryNote: nounsCategory,
    ),
    SeedWordItem(
      wordUzbek: 'quvur',
      wordRussian: 'труба',
      categoryNote: nounsCategory,
    ),
    SeedWordItem(
      wordUzbek: 'chiqindi quvuri',
      wordRussian: 'труба для отходов',
      categoryNote: nounsCategory,
    ),
    SeedWordItem(
      wordUzbek: 'shahar atrofi',
      wordRussian: 'пригород',
      categoryNote: nounsCategory,
    ),
    SeedWordItem(
      wordUzbek: 'sim',
      wordRussian: 'провод, проволока',
      categoryNote: nounsCategory,
    ),
    SeedWordItem(
      wordUzbek: 'to‘xtash joyi',
      wordRussian: 'стоянка (автостоянка)',
      categoryNote: nounsCategory,
    ),
    SeedWordItem(
      wordUzbek: 'afisha',
      wordRussian: 'плакат',
      categoryNote: nounsCategory,
    ),
    SeedWordItem(
      wordUzbek: 'reklama',
      wordRussian: 'реклама',
      categoryNote: nounsCategory,
    ),
    SeedWordItem(
      wordUzbek: 'egasi, xo‘jayini',
      wordRussian: 'владелец',
      categoryNote: nounsCategory,
    ),
    SeedWordItem(
      wordUzbek: 'korxona, tashkilot',
      wordRussian: 'предприятие',
      categoryNote: nounsCategory,
    ),
    SeedWordItem(
      wordUzbek: 'qo‘shma korxona',
      wordRussian: 'совместное предприятие',
      categoryNote: nounsCategory,
    ),
    SeedWordItem(
      wordUzbek: 'aksiyadorlik jamiyati',
      wordRussian: 'акционерное общество',
      categoryNote: nounsCategory,
    ),
    SeedWordItem(
      wordUzbek: 'MCHJ – mas’uliyati cheklangan jamiyat',
      wordRussian: 'ООО – общество с ограниченной [ответственностью]',
      categoryNote: nounsCategory,
    ),

    // 25 verbs
    SeedWordItem(
      wordUzbek: 'gaplashmoq',
      wordRussian: 'разговаривать',
      categoryNote: verbsCategory,
    ),
    SeedWordItem(
      wordUzbek: 'yoqmoq',
      wordRussian: 'понравиться',
      categoryNote: verbsCategory,
    ),
    SeedWordItem(
      wordUzbek: 'chiqarmoq',
      wordRussian: 'выпускать',
      categoryNote: verbsCategory,
    ),
    SeedWordItem(
      wordUzbek: 'izhor qilmoq',
      wordRussian: 'выражать',
      categoryNote: verbsCategory,
    ),
    SeedWordItem(
      wordUzbek: 'talaffuz qilmoq',
      wordRussian: 'произнести',
      categoryNote: verbsCategory,
    ),
    SeedWordItem(
      wordUzbek: '(xizmat) ko‘rsatmoq',
      wordRussian: 'оказывать (услугу)',
      categoryNote: verbsCategory,
    ),
    SeedWordItem(
      wordUzbek: 'ko‘rsatmoq',
      wordRussian: 'указывать',
      categoryNote: verbsCategory,
    ),
    SeedWordItem(
      wordUzbek: 'sodir bo‘lmoq',
      wordRussian: 'случаться',
      categoryNote: verbsCategory,
    ),
    SeedWordItem(
      wordUzbek: 'o‘zgartirmoq',
      wordRussian: 'изменять',
      categoryNote: verbsCategory,
    ),
    SeedWordItem(
      wordUzbek: 'tushuntirmoq',
      wordRussian: 'объяснить',
      categoryNote: verbsCategory,
    ),
    SeedWordItem(
      wordUzbek: 'kechirmoq',
      wordRussian: 'простить',
      categoryNote: verbsCategory,
    ),
    SeedWordItem(
      wordUzbek: 'ketmoq (transportda)',
      wordRussian: 'уехать',
      categoryNote: verbsCategory,
    ),
    SeedWordItem(
      wordUzbek: 'o‘rganib chiqmoq',
      wordRussian: 'изучать',
      categoryNote: verbsCategory,
    ),
    SeedWordItem(
      wordUzbek: 'erishmoq',
      wordRussian: 'достигать',
      categoryNote: verbsCategory,
    ),
    SeedWordItem(
      wordUzbek: 'o‘qimoq',
      wordRussian: 'учиться',
      categoryNote: verbsCategory,
    ),
    SeedWordItem(
      wordUzbek: 'bosh irg‘amoq',
      wordRussian: 'кивнуть',
      categoryNote: verbsCategory,
    ),
    SeedWordItem(
      wordUzbek: 'baholamoq',
      wordRussian: 'оценивать',
      categoryNote: verbsCategory,
    ),
    SeedWordItem(
      wordUzbek: 'sotib olmoq',
      wordRussian: 'покупать',
      categoryNote: verbsCategory,
    ),
    SeedWordItem(
      wordUzbek: 'tushmoq; yiqilmoq',
      wordRussian: 'падать',
      categoryNote: verbsCategory,
    ),
    SeedWordItem(
      wordUzbek: 'qila olmoq',
      wordRussian: 'суметь',
      categoryNote: verbsCategory,
    ),
    SeedWordItem(
      wordUzbek: 'topmoq',
      wordRussian: 'обнаруживать',
      categoryNote: verbsCategory,
    ),
    SeedWordItem(
      wordUzbek: 'bermoq',
      wordRussian: 'отдать',
      categoryNote: verbsCategory,
    ),
    SeedWordItem(
      wordUzbek: 'bag‘ishlamoq',
      wordRussian: 'посвящать',
      categoryNote: verbsCategory,
    ),
    SeedWordItem(
      wordUzbek: 'xabar bermoq',
      wordRussian: 'сообщать',
      categoryNote: verbsCategory,
    ),
    SeedWordItem(
      wordUzbek: 'yo‘qolib qolmoq',
      wordRussian: 'исчезнуть',
      categoryNote: verbsCategory,
    ),
  ];
}
