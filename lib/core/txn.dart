import 'category_words.dart';

class Txn {
  const Txn({
    required this.key,
    required this.date,
    required this.description,
    required this.amountPaise,
    required this.isCredit,
    required this.category,
    this.balancePaise,
    this.needsReview = false,
    this.bank = '',
    this.payeeCode = '',
  });

  /// Stable identity, so importing the same statement twice adds nothing.
  final String key;
  final DateTime date;

  /// Already masked; raw descriptions are never stored.
  final String description;

  /// Always positive; [isCredit] gives the direction.
  final int amountPaise;
  final bool isCredit;
  final int? balancePaise;
  final String category;
  /// The user should check this one: it has no category, or only a likely one.
  final bool needsReview;

  /// The category is a good guess, not known. It counts, and is shown as likely.
  bool get isLikely => needsReview && category != uncategorised;

  /// Empty for payments imported before banks were recorded.
  final String bank;

  /// The same for every payment to one UPI ID, which itself is never stored.
  /// Empty if the statement shows no ID.
  final String payeeCode;

  Txn withCategory(String value) => _copy(category: value, needsReview: false);

  Txn withLikely(String value) => _copy(category: value, needsReview: true);

  Txn withBank(String value) => _copy(bank: value);

  Txn withPayeeCode(String value) => _copy(payeeCode: value);

  Txn _copy(
          {String? category, bool? needsReview, String? bank, String? payeeCode}) =>
      Txn(
        key: key,
        date: date,
        description: description,
        amountPaise: amountPaise,
        isCredit: isCredit,
        balancePaise: balancePaise,
        category: category ?? this.category,
        needsReview: needsReview ?? this.needsReview,
        bank: bank ?? this.bank,
        payeeCode: payeeCode ?? this.payeeCode,
      );

  Map<String, Object?> toRow() => {
        'txn_key': key,
        'date': isoDate(date),
        'description': description,
        'amount_paise': amountPaise,
        'is_credit': isCredit ? 1 : 0,
        'balance_paise': balancePaise,
        'category': category,
        'needs_review': needsReview ? 1 : 0,
        'bank': bank,
        'payee_code': payeeCode,
      };

  factory Txn.fromRow(Map<String, Object?> row) => Txn(
        key: row['txn_key']! as String,
        date: DateTime.parse(row['date']! as String),
        description: row['description']! as String,
        amountPaise: row['amount_paise']! as int,
        isCredit: row['is_credit'] == 1,
        balancePaise: row['balance_paise'] as int?,
        category: row['category']! as String,
        needsReview: row['needs_review'] == 1,
        bank: row['bank']! as String,
        payeeCode: row['payee_code']! as String,
      );
}

String isoDate(DateTime d) => '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

String monthKey(DateTime d) => isoDate(d).substring(0, 7);
