/// Decent player names: everybody reads them (tables, leaderboard, friends),
/// so the coarsest swear words of the app's languages are refused. There is
/// no server that could check them, so it happens twice: my own name when it
/// is typed ([nameAllowed]) and everybody else's when it is read
/// ([cleanName]).
library;

/// Shown instead of a refused name (the neutral name of the player codes).
const String neutralName = 'Player';

/// Longest name (the database refuses longer ones).
const int maxNameLength = 16;

/// The name [raw] from the database, trimmed; [neutralName] when it is not
/// decent, '' when there is none.
String cleanName(Object? raw) {
  if (raw is! String) return '';
  final name = (raw.length > maxNameLength ? raw.substring(0, maxNameLength) : raw).trim();
  return nameAllowed(name) ? name : neutralName;
}

/// Whether [name] may be shown to other players.
bool nameAllowed(String name) {
  // Marks and invisible characters go first ("SİKTİR" in lower case has a
  // loose dot, a zero-width space splits a word nobody sees split).
  final text = name.toLowerCase().replaceAll(_invisible, '').split('').map((c) => _letters[c] ?? c).join();
  final tokens = text.split(_separators).where((t) => t.isNotEmpty).toList();
  // "f u c k" and "f.u.c.k": single letters in a row are read as one word.
  final spelled = StringBuffer();
  for (final t in <String>[...tokens, '  ']) {
    if (t.length == 1) {
      spelled.write(t);
      continue;
    }
    if (spelled.length > 1 && _refused('$spelled')) return false;
    spelled.clear();
    if (t != '  ' && _refused(t)) return false;
  }
  return true;
}

bool _refused(String token) {
  // "sh1t" with the digits read as letters, "amk31" without them.
  final read = token.split('').map((c) => _digits[c] ?? c).join();
  final bare = token.replaceAll(_notLetters, '');
  for (final word in <String>{read, bare}) {
    // "fuuuck": long runs are shortened to two letters and to one.
    for (final w in <String>{
      word.replaceAllMapped(_run, (m) => '${m[1]}${m[1]}'),
      word.replaceAllMapped(_pair, (m) => m[1]!),
    }) {
      if (_words.contains(w)) return true;
      final plain = w.split('').map((c) => _accents[c] ?? c).join();
      if (_parts.any(plain.contains)) return true;
    }
  }
  return false;
}

final RegExp _invisible = RegExp('[\u0300-\u036F\u00AD\u200B-\u200F\u202A-\u202E\u2060-\u2069\uFEFF]');
final RegExp _separators = RegExp(r'[^\p{L}\p{N}$@!]+', unicode: true);
final RegExp _notLetters = RegExp(r'[^\p{L}]', unicode: true);
final RegExp _run = RegExp(r'(.)\1{2,}');
final RegExp _pair = RegExp(r'(.)\1+');

const Map<String, String> _digits = <String, String>{
  '0': 'o', '1': 'i', '3': 'e', '4': 'a', '5': 's', '7': 't', r'$': 's', '@': 'a', '!': 'i', //
};

/// Spellings of the same letter in every word (Greek accents, final sigma, ё).
const Map<String, String> _letters = <String, String>{
  'ά': 'α', 'έ': 'ε', 'ή': 'η', 'ί': 'ι', 'ϊ': 'ι', 'ΐ': 'ι', 'ό': 'ο', 'ύ': 'υ', 'ϋ': 'υ', 'ΰ': 'υ', 'ώ': 'ω', //
  'ς': 'σ', 'ё': 'е',
};

/// Latin accents: only for [_parts], as they make other words of short ones
/// (Turkish "şık" is "elegant").
const Map<String, String> _accents = <String, String>{
  'ı': 'i', 'ş': 's', 'ç': 'c', 'ğ': 'g', 'ö': 'o', 'ü': 'u', 'á': 'a', 'à': 'a', 'â': 'a', 'ã': 'a', 'ä': 'a', //
  'é': 'e', 'è': 'e', 'ê': 'e', 'í': 'i', 'ì': 'i', 'î': 'i', 'ó': 'o', 'ò': 'o', 'ô': 'o', 'õ': 'o', 'ú': 'u', //
  'ù': 'u', 'û': 'u', 'ñ': 'n',
};

/// Refused anywhere in a word: long enough not to turn up in real names.
const List<String> _parts = <String>[
  // English
  'fuck', 'bitch', 'nigger', 'nigga', 'faggot', 'asshole', 'dickhead', 'cocksuck', 'hitler', 'siegheil', //
  // Turkish
  'orospu', 'siktir', 'amcik', 'aminako', 'yarrak', 'dalyarak', 'pezevenk', 'gotveren', //
  // German, French, Spanish, Italian, Portuguese
  'arschloch', 'hurensohn', 'fotze', 'wichser', 'schlampe', 'schwuchtel', 'missgeburt', 'connard', 'connasse', //
  'salope', 'encule', 'gilipollas', 'hijoputa', 'hijodeputa', 'maricon', 'cabron', 'vaffanculo', 'caralho', //
  'filhodaputa',
  // Greek, Russian, Bulgarian
  'πουταν', 'хуй', 'пизд', 'пидор', 'пидар', 'долбоеб', 'педераст', //
  // Arabic, Chinese
  'شرموط', 'قحب', 'منيوك', 'متناك', '傻逼', '傻屄', '操你', '肏', '草泥马', '妈逼', '他妈的', '你妈的', '婊子', '鸡巴', //
];

/// Refused as a whole word only: "Hancock", "Scunthorpe" and "Harshit" are
/// fine.
const Set<String> _words = <String>{
  // English
  'shit', 'shitty', 'bullshit', 'shithead', 'cunt', 'cunts', 'twat', 'slut', 'sluts', 'whore', 'whores', 'pussy', //
  'penis', 'vagina', 'dildo', 'cock', 'cocks', 'bastard', 'wanker', 'rape', 'rapist', 'porn', 'porno', 'sex', //
  'anal', 'cum', 'fag', 'fags', 'tranny', 'chink', 'nazi', 'nazis', 'pedo', 'pedophile', 'kys', //
  // Turkish
  'sik', 'siken', 'sikik', 'sikiş', 'sikerim', 'sikeyim', 'yarak', 'amına', 'amk', 'aq', 'oç', 'piç', 'göt', //
  'ibne', 'kahpe', 'gavat', 'kaltak', 'kancık', 'sürtük', 'yavşak', 'şerefsiz', 'taşak', //
  // German, French, Spanish, Italian, Portuguese
  'ficken', 'nutte', 'pute', 'putain', 'puta', 'puto', 'putas', 'coño', 'mierda', 'pendejo', 'cazzo', 'stronzo', //
  'stronza', 'puttana', 'minchia', 'coglione', 'frocio', 'bastardo', 'merda', 'porra', 'foda', 'fodase', //
  'viado', 'buceta', 'arrombado',
  // Greek (without accents), also in Latin letters
  'μαλακα', 'μαλακασ', 'μαλακεσ', 'μαλακια', 'μαλακισμενοσ', 'μαλακισμενη', 'μουνι', 'μουνια', 'πουτσα', //
  'πουτσοσ', 'πουτσο', 'καριολα', 'καριολησ', 'αρχιδι', 'αρχιδια', 'πουστησ', 'πουστη', 'γαμω', 'γαμωτο', //
  'γαμησου', 'γαμιεσαι', 'γαμημενοσ', 'γαμημενη', 'γαμημενο', 'γαμιολα', 'μπασταρδοσ', //
  'malaka', 'malakas', 'malakes', 'malakia', 'mouni', 'poutsa', 'poutsos', 'poutana', 'putana', 'kariola', //
  'kariolis', 'poustis', 'pousti', 'arxidi', 'arxidia', 'gamoto', 'gamimeno', 'gamisou', 'gamiesai', //
  // Russian and Bulgarian, also in Latin letters
  'сука', 'суки', 'бля', 'блять', 'блядь', 'мудак', 'мудила', 'гандон', 'гондон', 'ебать', 'ебал', 'ебаный', //
  'еблан', 'уебок', 'шлюха', 'залупа', 'курва', 'путка', 'шибан', 'шибаняк', 'копеле', //
  'cyka', 'blyat', 'pidor', 'pizda', 'pizdec', 'kurva', 'kurwa', //
  // Arabic
  'كس', 'كسمك', 'زب', 'زبي', 'عرص', 'طيز',
};
