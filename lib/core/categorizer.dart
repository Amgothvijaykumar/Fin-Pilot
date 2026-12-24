import 'category_words.dart';
import 'payee.dart';
import 'txn.dart';
import 'upi_id.dart';

export 'category_words.dart' show people, uncategorised;

const selfTransfer = 'Self transfer';

const categories = <String>[
  'Food', 'Groceries', 'Shopping', 'Transport', 'Bills', 'Rent',
  'Healthcare', 'Education', 'Entertainment', 'Loans & EMI', people, 'Cash',
  'Salary', 'Interest', 'Refund', selfTransfer, 'Other', uncategorised,
];

class CategoryResult {
  const CategoryResult(this.category, {this.needsReview = false});
  final String category;
  final bool needsReview;
}

/// Decides what a payment was for. The first of these that fits is used:
/// the user's own choice, the user's own money, a known brand, a word that
/// describes a shop, then a person's name. A small payment to a shop or stranger is
/// then marked as likely food. Anything else is left for the user.
class Categorizer {
  Categorizer([Map<String, String> learned = const {}, String ownName = ''])
      : _learned = {...learned},
        _ownName = _nameWords(ownName);

  /// Raised when the rules improve, so that saved payments are sorted again.
  static const rulesVersion = '2';

  final Map<String, String> _learned;
  final Set<String> _ownName;

  static final _brands = _rules(brands), _shops = _rules(shopWords);
  static final _credits = _rules(creditWords);
  static final _own = _words(ownMoney), _business = _words(businessWords);
  static final _person = _words('$familyWords|$personWords');
  static final _family = _words(familyWords);

  /// slice keeps savings in "atoms".
  static final _atom = RegExp(r'^(?:TRANSFER (?:FROM|TO)|ADD MONEY TO)\b.* ATOM$');

  static Map<String, RegExp> _rules(Map<String, String> words) =>
      words.map((category, w) => MapEntry(category, _words(w)));

  static RegExp _words(String alternatives) =>
      RegExp('\\b(?:$alternatives)S?\\b');

  /// Whole words by their category, to recognise one that the bank cut short.
  static final _whole = <String, String>{
    for (final rules in [shopWords, brands])
      for (final MapEntry(key: category, value: words) in rules.entries)
        for (final word in words.split('|'))
          if (word.length > 4 && !word.contains(' ')) word: category,
  };

  static String _normalise(String s) =>
      s.toUpperCase().replaceAll(RegExp('[^A-Z]+'), ' ').trim();

  static Set<String> _nameWords(String name) => _normalise(name)
      .split(' ')
      .where((w) => w.isNotEmpty && !const {'MR', 'MRS', 'MS', 'TO'}.contains(w))
      .toSet();

  static final _unnamed =
      RegExp(r'^(?:Account|Fund) Transfer\b', caseSensitive: false);

  /// Key used to remember a correction for the same payee.
  static String merchantKey(String description, bool isCredit) {
    // These name no payee, so one choice must not apply to all of them.
    if (_unnamed.hasMatch(description)) return '';
    const noise = {
      'UPI', 'POS', 'DEBIT', 'CREDIT', 'NEFT', 'IMPS', 'RTGS', 'ACH', 'DR', 'CR', 'REF', 'NO',
      'TO', 'BY', 'FROM', 'TRANSFER', 'ID', 'XXXX',
      // Payment apps, and "Payment from ..." cut short, do not name a payee.
      'GPAY', 'PAYTM', 'BHARATPE', 'PHONEPE', 'PAID', 'RECEIVED', 'UTR', 'PAY', 'PAYM', 'PAYME', 'PAYMEN', 'PAYMENT',
    };
    final words = _normalise(description)
        .split(' ')
        .where((w) => w.length > 1 && !noise.contains(w))
        .take(3)
        .join(' ');
    return words.isEmpty ? '' : '${isCredit ? 'C' : 'D'}:$words';
  }

  /// Keys that link this payment to others with the same payee: its hidden UPI
  /// ID first, as names can be shared, then its name.
  static List<String> payeeKeys(Txn t) =>
      _keys(t.description, t.isCredit, t.payeeCode);

  static List<String> _keys(String masked, bool isCredit, String code) => [
        if (code.isNotEmpty) '${isCredit ? 'C' : 'D'}#$code',
        if (merchantKey(masked, isCredit) case final key when key.isNotEmpty) key,
      ];

  /// Remembers a correction. Returns the key, or '' if there is no usable name.
  String learn(String maskedDescription, bool isCredit, String category) {
    final key = merchantKey(maskedDescription, isCredit);
    if (key.isNotEmpty) _learned[key] = category;
    return key;
  }

  /// The largest payment to a shop of unknown kind that is likely to be food.
  ///
  /// NPCI's figures for November 2026 (UPI ecosystem statistics, by merchant
  /// category): fast food, restaurants, bakeries, pan shops and sweet shops had
  /// 389 crore payments, averaging Rs 70 to Rs 234. Groceries had 398 crore,
  /// averaging Rs 235. So the smaller the payment, the more likely it is food.
  static const likelyFoodPaise = 20000;

  /// A stranger paid this little is more likely a stall than a friend.
  static const smallStallPaise = 5000;

  /// [paidMe] holds names, from [payee], and payee codes that have sent the user
  /// money. [amountPaise] is 0 if it is not known.
  CategoryResult categorise(String raw, String masked,
      {required bool isCredit,
      int amountPaise = 0,
      String payeeCode = '',
      Set<String> paidMe = const {}}) {
    for (final key in _keys(masked, isCredit, payeeCode)) {
      final learned = _learned[key];
      if (learned != null) return CategoryResult(learned);
    }

    final text = _normalise(raw);
    final name = payee(masked);
    if (_own.hasMatch(text) || _atom.hasMatch(text)) {
      return const CategoryResult(selfTransfer);
    }
    // One word is too little to tell the user from someone with the same name.
    if (_ownName.length > 1 && _sameWords(_ownName, _nameWords(name))) {
      return const CategoryResult(selfTransfer);
    }
    final id = upiId(raw);
    if (isCredit) {
      final reason = _match(_credits, text);
      if (reason != null) return CategoryResult(reason);
      // Shops send money back; they do not pay customers.
      if ((_match(_brands, text) ?? _brandInId(id)) != null) {
        return const CategoryResult('Refund');
      }
    } else {
      final kind = _match(_brands, text) ??
          _brandInId(id) ??
          _match(_shops, text) ??
          _shopWordInId(id) ??
          _cutShort(name);
      if (kind != null) return CategoryResult(kind);
    }

    final owner = upiOwner(id);
    final knownPerson = paidMe.contains(name) || paidMe.contains(payeeCode);
    final isPerson =
        knownPerson || _isPerson(name, isCredit) || owner == UpiOwner.person;
    if (!isCredit && !knownPerson && amountPaise > 0) {
      final isShop = owner == UpiOwner.shop || _business.hasMatch(name);
      final isStranger = (isPerson || name.isNotEmpty) && !_family.hasMatch(name);
      if (isShop && amountPaise <= likelyFoodPaise ||
          isStranger && amountPaise <= smallStallPaise) {
        return const CategoryResult('Food', needsReview: true);
      }
    }
    if (isPerson) return const CategoryResult(people);
    return const CategoryResult(uncategorised, needsReview: true);
  }

  /// Sorts saved payments again. Only returns ones that change. A category the
  /// user chose stays, because it is remembered as a correction. Others that are
  /// already set stay too, except when better rules show that the money only moved
  /// between the user's own places, or that a small payment was not to a friend.
  List<Txn> sortAgain(Iterable<Txn> txns) {
    final paidMe = {
      for (final t in txns)
        if (t.isCredit && t.category != 'Refund') ...[
          if (_isPerson(payee(t.description), true)) payee(t.description),
          // Not every sender: a shop can send money back.
          if (t.payeeCode.isNotEmpty && t.category == people) t.payeeCode,
        ],
    };
    final sameId = _agreed(txns);
    final changed = <Txn>[];
    for (final t in txns) {
      final isAtom = _atom.hasMatch(_normalise(t.description));
      if (!t.needsReview && t.category != people && !isAtom) continue;
      var r = categorise(t.description, t.description,
          isCredit: t.isCredit,
          amountPaise: t.amountPaise,
          payeeCode: t.payeeCode,
          paidMe: paidMe);
      final known = sameId[(t.payeeCode, t.isCredit)];
      if (r.needsReview && known != null && t.needsReview) r = CategoryResult(known);
      if (r.category == uncategorised) continue;
      if (r.needsReview) {
        if (!t.isLikely && !isAtom) changed.add(t.withLikely(r.category));
        continue;
      }
      // While reading, the UPI ID showed that this went to a shop. Only money
      // coming back from the same payee is stronger than that.
      if (t.isLikely &&
          r.category == people &&
          !paidMe.contains(t.payeeCode) &&
          !paidMe.contains(payee(t.description))) {
        continue;
      }
      if (t.needsReview || r.category == selfTransfer && t.category != selfTransfer) {
        changed.add(t.withCategory(r.category));
      }
    }
    return changed;
  }

  /// The category of each hidden UPI ID whose sorted payments all agree. A note
  /// such as "Curd" on one payment then helps with the others to that shop.
  static Map<(String, bool), String> _agreed(Iterable<Txn> txns) {
    final found = <(String, bool), Set<String>>{};
    for (final t in txns) {
      if (t.payeeCode.isEmpty || t.needsReview || t.category == selfTransfer) continue;
      found.putIfAbsent((t.payeeCode, t.isCredit), () => {}).add(t.category);
    }
    return {
      for (final MapEntry(:key, :value) in found.entries)
        if (value.length == 1) key: value.first,
    };
  }

  /// The payee as plain capital words, or '' if the bank hides it.
  static String payee(String masked) {
    final name = payeeName(masked);
    return hasNoName(name) ? '' : _normalise(name);
  }

  /// A brand at the start of a UPI ID, such as 'zeptonow@...'.
  static String? _brandInId(String id) {
    final name = _idName(id);
    for (final MapEntry(:key, :value) in _joinedBrands.entries) {
      if (name.startsWith(key)) return value;
    }
    return null;
  }

  /// A shop word anywhere in a UPI ID, such as 'demotiffins@...'.
  static String? _shopWordInId(String id) {
    final name = _idName(id);
    for (final MapEntry(:key, :value) in shopWords.entries) {
      for (final word in value.split('|')) {
        if (word.length > 4 && !word.contains(' ') && name.contains(word)) return key;
      }
    }
    return null;
  }

  static String _idName(String id) => _normalise(id.split('@').first).replaceAll(' ', '');

  /// Brands without spaces. Short ones could be the start of a person's name.
  static final _joinedBrands = {
    for (final MapEntry(key: category, value: words) in brands.entries)
      for (final word in words.split('|'))
        if (word.replaceAll(' ', '').length > 4) word.replaceAll(' ', ''): category,
  };

  static bool _sameWords(Set<String> a, Set<String> b) =>
      a.length == b.length && a.containsAll(b);

  static String? _match(Map<String, RegExp> rules, String text) {
    for (final MapEntry(:key, :value) in rules.entries) {
      if (value.hasMatch(text)) return key;
    }
    return null;
  }

  /// Banks cut long names, as in 'DEMO TIFFI' or 'DEMO RESTAURAN'. Only the last
  /// word can be cut, and it must fit one category.
  static String? _cutShort(String name) {
    final last = name.split(' ').last;
    if (last.length < 4 || _person.hasMatch(last)) return null;
    final fits = {
      for (final MapEntry(:key, :value) in _whole.entries)
        if (key.startsWith(last)) value,
    };
    return fits.length == 1 ? fits.first : null;
  }

  /// Someone who sends the user money is a person unless the name says otherwise.
  static bool _isPerson(String name, bool isCredit) =>
      name.isNotEmpty &&
      !_business.hasMatch(name) &&
      _match(_brands, name) == null &&
      _match(_shops, name) == null &&
      (isCredit || _person.hasMatch(name));
}
