import 'package:finpilot_ai/core/categorizer.dart';
import 'package:finpilot_ai/core/category_words.dart';
import 'package:finpilot_ai/core/txn.dart';
import 'package:finpilot_ai/data/transaction_store.dart';
import 'package:finpilot_ai/app_state.dart';
import 'package:flutter_test/flutter_test.dart';

String _sort(String raw, {bool credit = false, String own = ''}) =>
    Categorizer(const {}, own).categorise(raw, raw, isCredit: credit).category;

Txn _txn(String text,
        {bool credit = false,
        String category = uncategorised,
        bool? review,
        int paise = 100000,
        String code = ''}) =>
    Txn(
        key: text,
        date: DateTime(2026, 11),
        description: text,
        amountPaise: paise,
        payeeCode: code,
        isCredit: credit,
        category: category,
        needsReview: review ?? category == uncategorised,
        bank: 'slice');

void main() {
  test('shops are sorted by brand, then by what they sell', () {
    const cases = {
      'Paid to Swiggy': 'Food',
      'Paid to SWIGGY INSTAMART': 'Groceries',
      'Paid to VISHAL MEGA MART': 'Shopping',
      'Paid to VISHAL MART': 'Shopping',
      'Paid to DEMO MART': 'Groceries',
      'Paid to INNOVATIVE RETAIL CONCEPTS PRIVATE LIMITED': 'Groceries',
      'Paid to Demo Rasoi': 'Food',
      'Paid to Ramesh Tiffin Centre': 'Food',
      'Paid to Demo Kiranam': 'Groceries',
      'Paid to Demo Service Station': 'Transport',
      'Paid to Demo Cinemas': 'Entertainment',
      'Paid to BookMyShow': 'Entertainment',
      'Paid to DEMO MEDICAL COLLEGE HOSPITAL': 'Healthcare',
      'Paid to Demo Institute of Technology': 'Education',
      'UPI/XXXX1111/09:00:00/UPI/[ID]/Curd': 'Groceries',
      'SMS Charges for NOV 26': 'Bills',
    };
    cases.forEach((text, category) => expect(_sort(text), category, reason: text));
  });

  test('names cut short by the bank are still sorted', () {
    expect(_sort('UPI-Debit-XXXX1111-DEMO SRI TIFFI-SBIN'), 'Food');
    expect(_sort('Paid to Demo Grand Restauran'), 'Food');
    expect(_sort('UPI/XXXX1111/09:00:00/UPI/[ID]/Amaz'), 'Shopping');
    // A short piece that could be a name is not used.
    expect(_sort('Paid to Demo Kiran'), people);
  });

  test('people are recognised, and unclear names are left for the user', () {
    expect(_sort('Paid to Mr DEMO KUMAR'), people);
    expect(_sort('Paid to Demo Uncle'), people);
    expect(_sort('Received from Demo Person', credit: true), people);
    expect(_sort('Paid to Demo Person'), uncategorised);
    expect(_sort('Paid to Ramesh Enterprises'), uncategorised);
    expect(_sort('Received from Demo Enterprises', credit: true), uncategorised);
    expect(_sort('UPI/XXXX1111/09:00:00/UPI/[ID]/Paym'), uncategorised);
  });

  test('a UPI ID shows if it belongs to a person', () {
    String id(String upi) => Categorizer()
        .categorise('UPI/111122223333/09:00:00/UPI/$upi/Paym',
            'UPI/XXXX3333/09:00:00/UPI/[ID]/Paym', isCredit: false)
        .category;
    expect(id('9000000001@axl'), people);
    expect(id('demo.person-1@oksbi'), people);
    for (final shop in [
      'paytmqr1abc@ptys', 'gpay-11100000000@okbizaxis', 'q100000000@ybl',
      'demoshop@ybl', 'demo.rzp@axl',
    ]) {
      expect(id(shop), uncategorised, reason: shop);
    }
    expect(id('swiggy@axl'), 'Food');
  });

  group('likely food', () {
    CategoryResult sort(String id, int paise, {String name = '[ID]'}) =>
        Categorizer().categorise('UPI/111122223333/09:00:00/UPI/$id/Paym',
            'UPI/XXXX3333/09:00:00/UPI/$name/Paym',
            isCredit: false, amountPaise: paise);

    test('is a small payment to a shop that the bank does not name', () {
      for (final id in ['paytmqr1abc@ptys', 'q100000000@ybl', 'gpay-111000@okbizaxis']) {
        final r = sort(id, 4000);
        expect((r.category, r.needsReview), ('Food', true), reason: id);
      }
      expect(sort('q100000000@ybl', 20000).category, 'Food');
      expect(sort('q100000000@ybl', 20001).category, uncategorised);
    });

    test('is a very small payment to a stranger, but not to family', () {
      expect(sort('9000000001@axl', 5000).category, 'Food');
      expect(sort('9000000001@axl', 5001).category, people);
      String named(String name) => Categorizer()
          .categorise('Paid to $name', 'Paid to $name', isCredit: false, amountPaise: 3000)
          .category;
      expect(named('Demo Kumar'), 'Food');
      expect(named('Demo Uncle'), people);
    });

    test('gives way to a friend, a choice, or a clearer payment to that shop', () {
      List<Txn> again(List<Txn> txns, [Map<String, String> chosen = const {}]) =>
          Categorizer(chosen).sortAgain(txns);
      final small = _txn('Paid to Demo Kumar', category: 'Food', review: true, paise: 3000);
      expect(again([small]), isEmpty);
      expect(
          again([small, _txn('Received from Demo Kumar', credit: true, category: people)])
              .single
              .category,
          people);
      expect(again([small], {'D:DEMO KUMAR': 'Transport'}).single.category, 'Transport');

      Txn hidden(int n, {String category = 'Food', bool review = true, bool credit = false}) =>
          _txn('UPI/XXXX000$n/09:00:00/UPI/[ID]/Paym',
              category: category, review: review, paise: 3000, code: 'abc', credit: credit);
      expect(
          again([hidden(1), hidden(2, category: 'Groceries', review: false)]).single.category,
          'Groceries');
      // A refund does not make a shop a person.
      expect(again([hidden(1), hidden(3, category: uncategorised, credit: true)]), isEmpty);
    });

    test('changes small payments that were filed under People, unless chosen', () {
      final old = _txn('Paid to Demo Kumar', category: people, paise: 3000);
      expect(Categorizer().sortAgain([old]).single.isLikely, isTrue);
      expect(Categorizer({'D:DEMO KUMAR': people}).sortAgain([old]), isEmpty);
    });
  });

  test('a UPI ID can name the shop', () {
    String id(String upi) => Categorizer()
        .categorise('UPI/111122223333/09:00:00/UPI/$upi/Paym',
            'UPI/XXXX3333/09:00:00/UPI/[ID]/Paym', isCredit: false, amountPaise: 90000)
        .category;
    expect(id('zeptonow123@hdfcbank'), 'Groceries');
    expect(id('bookmyshow.rzp@axisbank'), 'Entertainment');
    expect(id('sridemotiffins1@ybl'), 'Food');
    expect(id('demo.medicals@okaxis'), 'Healthcare');
    // Too short to trust: these could start a person's name.
    expect(id('olademo@ybl'), people);
  });

  test("the user's own money is a transfer, not spending", () {
    for (final text in [
      'Round ups', 'Add money to Loan atom', 'Transfer from Room rent atom',
    ]) {
      expect(_sort(text, credit: text.startsWith('Transfer')), selfTransfer);
    }
    expect(_sort('Paid to Mr DEMO TEST KUMAR', own: 'Demo Test Kumar'), selfTransfer);
    // Part of a name could be a relative or a stranger.
    expect(_sort('Paid to DEMO KUMAR', own: 'Demo Test Kumar'), people);
    expect(_sort('Paid to Rahul', own: 'Rahul'), people);
  });

  test('money back from a shop is a refund', () {
    expect(_sort('Received from Amazon', credit: true), 'Refund');
  });

  test('one choice does not apply to every unnamed bank transfer', () {
    expect(Categorizer.merchantKey('Account Transfer-Debit-REF XXXX1111-Bill', false), '');
    expect(Categorizer.merchantKey('UPI-Debit-XXXX1111-DEMO SHOP-SBIN', false),
        'D:DEMO SHOP SBIN');
  });

  test('sorting again fills gaps and keeps choices already made', () {
    final changed = Categorizer().sortAgain([
      _txn('Paid to Demo Person'),
      _txn('Received from Demo Person', credit: true),
      _txn('Paid to Demo Canteen'),
      _txn('Paid to Demo Tiffin', category: 'Entertainment'),
      _txn('Add money to Loan atom', category: 'Loans & EMI'),
      _txn('Paid to Unclear Name'),
    ]);
    expect({for (final t in changed) t.description: t.category}, {
      // This person has also sent money, so the name is a person's.
      'Paid to Demo Person': people,
      'Received from Demo Person': people,
      'Paid to Demo Canteen': 'Food',
      'Add money to Loan atom': selfTransfer,
    });
  });

  test('saved payments are sorted once after an update, and when a name is set', () async {
    final store = MemoryStore();
    await store.addAll([
      _txn('Paid to Demo Canteen'),
      _txn('Paid to Mr DEMO TEST KUMAR'),
    ]);
    final app = AppState(store);
    await app.load();
    expect({for (final t in app.txns) t.category}, {'Food', people});
    await app.saveName('Demo Test Kumar');
    expect({for (final t in app.txns) t.category}, {'Food', selfTransfer});
  });

  test('adding a statement again sorts payments left before', () async {
    final store = MemoryStore();
    await store.addAll([_txn('a'), _txn('b', category: 'Rent')]);
    await store.addAll([_txn('a', category: people), _txn('b', category: 'Food')]);
    expect({for (final t in await store.all()) t.key: t.category},
        {'a': people, 'b': 'Rent'});
  });

  test('every word can match, and every category is one the user can choose', () {
    for (final rules in [brands, shopWords, creditWords]) {
      for (final MapEntry(:key, :value) in rules.entries) {
        expect(categories, contains(key));
        for (final word in value.split('|')) {
          // Digits are removed from bank text before matching.
          expect(word, matches(RegExp(r'^[A-Z]+(?: [A-Z]+)*$')), reason: word);
        }
      }
    }
  });
}
