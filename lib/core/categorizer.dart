import 'category_words.dart';
import 'payee.dart';
import 'txn.dart';

export 'category_words.dart' show people;

const selfTransfer = 'Self transfer';
const uncategorised = 'Uncategorised';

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
/// describes a shop, then a person's name. Anything else is left for the user.
class Categorizer {
  Categorizer([Map<String, String> learned = const {}, String ownName = ''])
      : _learned = {...learned},
        _ownName = _nameWords(ownName);

  /// Raised when the rules improve, so that saved payments are sorted again.
  static const rulesVersion = '1';

  final Map<String, String> _learned;
  final Set<String> _ownName;

  static final _brands = _rules(brands), _shops = _rules(shopWords);
  static final _credits = _rules(creditWords);
  static final _own = _words(ownMoney), _business = _words(businessWords);
  static final _person = _words(personWords);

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

  /// [paidMe] holds names, from [payee], that have sent the user money.
  CategoryResult categorise(String raw, String masked,
      {required bool isCredit,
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
    if (isCredit) {
      final reason = _match(_credits, text);
      if (reason != null) return CategoryResult(reason);
      // Shops send money back; they do not pay customers.
      if (_match(_brands, text) != null) return const CategoryResult('Refund');
    } else {
      final kind =
          _match(_brands, text) ?? _match(_shops, text) ?? _cutShort(name);
      if (kind != null) return CategoryResult(kind);
    }
    if (_isPerson(name, isCredit) ||
        paidMe.contains(name) ||
        _hasPersonalId(raw)) {
      return const CategoryResult(people);
    }
    return const CategoryResult(uncategorised, needsReview: true);
  }

  /// Sorts saved payments again. Only returns ones that change. A category that
  /// is already set stays, except when the money only moved between the user's
  /// own places: a slice atom, or a payment to a person who is the user.
  List<Txn> sortAgain(Iterable<Txn> txns) {
    final paidMe = {
      for (final t in txns)
        if (t.isCredit && _isPerson(payee(t.description), true)) payee(t.description),
    };
    final sameId = _agreed(txns);
    final changed = <Txn>[];
    for (final t in txns) {
      if (!t.needsReview &&
          t.category != people &&
          !_atom.hasMatch(_normalise(t.description))) {
        continue;
      }
      var r = categorise(t.description, t.description,
          isCredit: t.isCredit, payeeCode: t.payeeCode, paidMe: paidMe);
      final known = sameId[(t.payeeCode, t.isCredit)];
      if (r.needsReview && known != null) r = CategoryResult(known);
      if (r.needsReview || r.category == t.category) continue;
      if (t.needsReview || r.category == selfTransfer) {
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

  /// A UPI ID made from a phone number or a person's name. Shops mostly have IDs
  /// made by a payment company, such as 'paytmqr...'. Only possible while a
  /// statement is being read, because IDs are hidden before saving.
  static bool _hasPersonalId(String raw) {
    for (final m in _upiId.allMatches(raw.toLowerCase())) {
      final id = m[1]!;
      if (RegExp(r'^[6-9]\d{9}(?:-\d+)?$').hasMatch(id)) return true;
      if (RegExp(r'^[a-z.]{3,}[\d.-]*$').hasMatch(id) &&
          !_shopId.hasMatch(id) &&
          RegExp(r'^(?:ok[a-z]+|ybl|axl|ibl)$').hasMatch(m[2]!)) {
        return true;
      }
    }
    return false;
  }

  static final _upiId = RegExp(r'([a-z0-9._-]+)@([a-z]+)');
  static final _shopId = RegExp('gpay|paytm|bharatpe|phonepe|razorpay|rzp|payu|'
      'vyapar|merchant|shop|store|mart|trader|enterprise|hotel|food|pvt|ltd');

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
