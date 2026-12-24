const selfTransfer = 'Self transfer';
const uncategorised = 'Uncategorised';

const categories = <String>[
  'Food', 'Groceries', 'Shopping', 'Transport', 'Bills', 'Rent',
  'Healthcare', 'Education', 'Entertainment', 'Loans & EMI', 'Cash',
  'Salary', 'Interest', 'Refund', selfTransfer, 'Other', uncategorised,
];

class CategoryResult {
  const CategoryResult(this.category, {this.needsReview = false});
  final String category;
  final bool needsReview;
}

/// Stage 1 of the hybrid categoriser: user corrections, then keyword rules.
/// Anything left is flagged for review; embeddings and the LLM plug in later.
class Categorizer {
  Categorizer([Map<String, String> learned = const {}]) : _learned = {...learned};

  final Map<String, String> _learned;

  static final _creditRules = <String, RegExp>{
    selfTransfer: _words('SELF|OWN ACCOUNT'),
    'Refund': _words('REFUND|REVERSAL|CASHBACK'),
    'Salary': _words('SALARY|PAYROLL|STIPEND'),
    'Interest': _words('INTEREST|INT PD|INT CREDIT'),
  };

  // Order matters: more specific merchants come first.
  static final _debitRules = <String, RegExp>{
    selfTransfer: _words('SELF|OWN ACCOUNT'),
    'Cash': _words('ATM|ATW|NWD|CASH WDL|CASH WITHDRAWAL'),
    'Loans & EMI': _words('EMI|LOAN|BAJAJ FINANCE'),
    'Rent': _words('RENT|HOSTEL'),
    'Groceries':
        _words('BIGBASKET|BLINKIT|ZEPTO|INSTAMART|DMART|JIOMART|GROCERY|KIRANA|SUPERMARKET'),
    'Food': _words('SWIGGY|ZOMATO|DOMINOS|KFC|MCDONALDS|RESTAURANT|CAFE|BAKERY|HOTEL'),
    'Transport': _words(
        'UBER|OLA|RAPIDO|IRCTC|METRO|REDBUS|PETROL|FUEL|HPCL|BPCL|FASTAG'),
    'Healthcare':
        _words('APOLLO|PHARMEASY|NETMEDS|MEDPLUS|PHARMACY|HOSPITAL|CLINIC|MEDICAL'),
    'Education': _words('COLLEGE|SCHOOL|UNIVERSITY|TUITION|UDEMY|COURSERA'),
    'Entertainment':
        _words('NETFLIX|SPOTIFY|HOTSTAR|BOOKMYSHOW|PVR|INOX|YOUTUBE|PRIME VIDEO'),
    'Bills': _words(
        'AIRTEL|JIO|VODAFONE|BSNL|ELECTRICITY|TGSPDCL|TSSPDCL|BROADBAND|RECHARGE|INSURANCE|LIC'),
    'Shopping':
        _words('AMAZON|FLIPKART|MYNTRA|AJIO|MEESHO|NYKAA|CROMA|RELIANCE DIGITAL'),
  };

  static RegExp _words(String alternatives) => RegExp('\\b(?:$alternatives)\\b');

  static String _normalise(String s) =>
      s.toUpperCase().replaceAll(RegExp('[^A-Z]+'), ' ').trim();

  /// Key used to remember a correction for the same payee.
  static String merchantKey(String description, bool isCredit) {
    const noise = {
      'UPI', 'POS', 'NEFT', 'IMPS', 'RTGS', 'ACH', 'DR', 'CR', 'REF', 'NO',
      'TO', 'BY', 'FROM', 'TRANSFER', 'ID', 'XXXX',
      // Banks cut "Payment from ..." short; it does not name a payee.
      'PAID', 'RECEIVED', 'UTR', 'PAY', 'PAYM', 'PAYME', 'PAYMEN', 'PAYMENT',
    };
    final words = _normalise(description)
        .split(' ')
        .where((w) => w.length > 1 && !noise.contains(w))
        .take(3)
        .join(' ');
    return words.isEmpty ? '' : '${isCredit ? 'C' : 'D'}:$words';
  }

  /// Remembers a correction. Returns the key, or '' if there is no usable name.
  String learn(String maskedDescription, bool isCredit, String category) {
    final key = merchantKey(maskedDescription, isCredit);
    if (key.isNotEmpty) _learned[key] = category;
    return key;
  }

  CategoryResult categorise(String raw, String masked, {required bool isCredit}) {
    final learned = _learned[merchantKey(masked, isCredit)];
    if (learned != null) return CategoryResult(learned);
    final text = _normalise(raw);
    for (final rule in (isCredit ? _creditRules : _debitRules).entries) {
      if (rule.value.hasMatch(text)) return CategoryResult(rule.key);
    }
    return const CategoryResult(uncategorised, needsReview: true);
  }
}
