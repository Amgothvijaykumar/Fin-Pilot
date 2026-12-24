const bankOfBaroda = 'Bank of Baroda';
const jioPaymentsBank = 'Jio Payments Bank';
const stateBankOfIndia = 'State Bank of India';
const slice = 'slice';
const phonePe = 'PhonePe';

/// Apps that pay from a bank account instead of holding the money.
const paymentApps = {phonePe};

/// Choices when a statement is not recognised. Any of them can be read.
const banks = [
  bankOfBaroda, jioPaymentsBank, stateBankOfIndia, slice, phonePe,
  'Axis Bank', 'Canara Bank', 'HDFC Bank', 'ICICI Bank', 'Kotak Mahindra Bank',
  'Punjab National Bank', 'Union Bank of India', 'Other bank',
];

/// Recognises a bank by its table headings and, where other banks could use the
/// same ones, by the text [above] the table. Payment text is not used, because
/// it often names other banks. Returns null if unsure, and the user is asked.
String? bankFromHeadings(List<String> headings, [String above = '']) {
  String letters(String s) => s.toUpperCase().replaceAll(RegExp('[^A-Z]'), '');
  final before = letters(above);
  return switch (headings.map(letters).join('|')) {
    'DATE|NARRATION|CHQNO|WITHDRAWALDR|DEPOSITCR|BALANCE' => bankOfBaroda,
    'TRANSACTIONDATE|VALUEDATE|NARRATION|WITHDRAWALS|DEPOSITS|CLOSINGBALANCE' =>
      jioPaymentsBank,
    'TXNDATE|VALUEDATE|DESCRIPTION|REFNOCHEQUENO|DEBIT|CREDIT|BALANCE' =>
      stateBankOfIndia,
    'DATE|TRANSACTIONDETAILS|TYPE|AMOUNT'
        when before.contains('TRANSACTIONSTATEMENTFOR') =>
      phonePe,
    'DATE|DETAILS|REFNO|AMOUNT|BALANCE' when before.contains('INTERESTEARNED') =>
      slice,
    _ => null,
  };
}
