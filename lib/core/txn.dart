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
  final bool needsReview;

  Txn withCategory(String value, {bool needsReview = false}) => Txn(
        key: key,
        date: date,
        description: description,
        amountPaise: amountPaise,
        isCredit: isCredit,
        balancePaise: balancePaise,
        category: value,
        needsReview: needsReview,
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
      );
}

String isoDate(DateTime d) => '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

String monthKey(DateTime d) => isoDate(d).substring(0, 7);
