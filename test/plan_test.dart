import 'dart:io';

import 'package:finpilot_ai/core/ask.dart';
import 'package:finpilot_ai/core/categorizer.dart';
import 'package:finpilot_ai/core/gov_rules.dart';
import 'package:finpilot_ai/core/spending_plan.dart';
import 'package:finpilot_ai/core/txn.dart';
import 'package:flutter_test/flutter_test.dart';

/// The file inside the app, which phones also download.
final book = RuleBook.parse(File('rules/gov_rules.json').readAsStringSync());

var _n = 0;
Txn _t(int month, int day, int rupees, String category,
        {bool credit = false, int? balance, String bank = 'A', String text = 'x'}) =>
    Txn(
        key: '${_n++}',
        date: DateTime(2026, month, day),
        description: text,
        amountPaise: rupees * 100,
        isCredit: credit,
        balancePaise: balance == null ? null : balance * 100,
        category: category,
        needsReview: false,
        bank: bank);

/// Two whole months: 40,000 in, 20,000 needs, 8,000 wants, 2,000 to people.
List<Txn> _months() => [
      for (final m in [10, 11]) ...[
        _t(m, 1, 40000, 'Salary', credit: true),
        _t(m, 2, 15000, 'Rent'),
        _t(m, 9, 5000, 'Groceries'),
        _t(m, 12, 6000, 'Food', text: 'Paid to Demo Cafe'),
        _t(m, 20, 2000, 'Shopping'),
        _t(m, 29, 2000, people),
      ],
    ];

void main() {
  group('usual month', () {
    test('splits needs, wants and the rest', () {
      final u = usualMonth(_months())!;
      expect((u.incomePaise, u.needsPaise, u.wantsPaise, u.otherPaise, u.leftPaise),
          (4000000, 2000000, 800000, 200000, 1000000));
      expect(u.wantsLimitPaise(20), 1000000);
      expect(u.wantsLimitPaise(50), -200000);
    });

    test('leaves out a month the statement only partly covers', () {
      final u = usualMonth([..._months(), _t(12, 3, 9000, 'Food')])!;
      expect(u.months, ['2026-11', '2026-10']);
      expect(u.isPartial, isFalse);
      expect(usualMonth([_t(12, 3, 9000, 'Food')])!.isPartial, isTrue);
      expect(usualMonth([]), isNull);
    });
  });

  group('a purchase', () {
    final u = usualMonth(_months())!; // spends 30,000, keeps 10,000
    PurchaseCheck check(int price, int balance) =>
        PurchaseCheck(u, pricePaise: price * 100, balancePaise: balance * 100);

    test('is answered by what is left after paying', () {
      for (final (price, balance, answer) in [
        (10000, 120000, PurchaseAnswer.yes),
        (30000, 120000, PurchaseAnswer.yes), // exactly three months are left
        (30001, 120000, PurchaseAnswer.usesReserve),
        (90000, 120000, PurchaseAnswer.usesReserve), // exactly one month
        (90001, 120000, PurchaseAnswer.leavesLittle),
        (500, 500, PurchaseAnswer.leavesLittle),
        (501, 500, PurchaseAnswer.notEnough),
      ]) {
        expect(check(price, balance).answer, answer, reason: '$price of $balance');
      }
    });

    test('a small price is not mixed up with the emergency fund', () {
      final small = check(1500, 1600);
      expect((small.leftPaise, small.shortPaise, small.daysLeft), (10000, 0, 0));
      expect((small.reservePaise, small.reserveShortPaise), (9000000, 8840000));
      expect(small.monthsFor(small.reserveShortPaise), 9);
      expect(small.canSpendPaise, 0);
      expect(check(1500, 16500).daysLeft, 15);
    });

    test('the wait is for the item only', () {
      final wait = check(50000, 15000);
      expect((wait.leftPaise, wait.shortPaise), (-3500000, 3500000));
      expect(wait.monthsFor(wait.shortPaise), 4);
      expect(wait.cut, ('Food', 150000));
      expect(wait.monthsFor(wait.shortPaise, withCut: true), 4); // 35,000 at 11,500
    });

    test('nothing can be saved when all income is spent', () {
      const none = PurchaseCheck(
          UsualMonth(
              months: ['2026-11'], isPartial: false, incomePaise: 100, byCategory: {'Rent': 200}),
          pricePaise: 500,
          balancePaise: 100);
      expect((none.answer, none.monthsFor(400)), (PurchaseAnswer.notEnough, null));
    });
  });

  group('latest balance', () {
    test('finds the last payment of the day and adds up the banks', () {
      expect(
          latestBalance([
            _t(11, 9, 100, 'Food', balance: 900),
            _t(11, 9, 300, 'Food', balance: 600), // after the one above
            _t(11, 5, 50, 'Food', balance: 1000),
            _t(11, 8, 10, 'Food', balance: 40, bank: 'B'),
          ]),
          (64000, DateTime(2026, 11, 8)));
    });
    test('is not guessed', () {
      expect(latestBalance([_t(11, 9, 100, 'Food')]), isNull);
      expect(
          latestBalance([
            _t(11, 9, 100, 'Food', balance: 900),
            _t(11, 9, 100, 'Food', balance: 5000),
          ]),
          isNull);
    });
  });

  group('rule search', () {
    test('finds the right rule for ordinary questions', () {
      const cases = {
        'can the bank charge me for closing my loan early?': 'repaying a floating',
        'what is the GST on an AC': 'GST on ACs',
        'gst on a bike': 'GST on motorcycles',
        'is my money in the bank safe if it fails': 'deposits are insured',
        'income tax on my salary': 'No income tax',
        'ppf interest rate': 'Government savings rates',
        'hidden charges in a personal loan': 'full cost of a loan',
        'how big should my emergency fund be': 'Keep 3 to 6 months',
        'repo rate': 'RBI raised',
        'is there a fee on UPI above 2000': 'UPI is free',
        'cancel an instant loan app': 'back out of a digital loan',
        'pension': 'Atal Pension',
        'cheap life insurance scheme': 'Low-cost government life',
      };
      cases.forEach((q, title) =>
          expect(book.find(q).first.title, contains(title), reason: q));
    });
    test('finds nothing for other questions', () {
      for (final q in ['', 'cricket score', 'how are you', 'MacBook Air']) {
        expect(book.find(q), isEmpty, reason: q);
      }
    });
    test('old rules say so', () {
      final rates = book.rules.firstWhere((r) => r.until == DateTime(2026, 12, 31));
      expect(rates.isOld(DateTime(2026, 12, 31, 23)), isFalse);
      expect(rates.isOld(DateTime(2027)), isTrue);
      expect(book.rules.first.isOld(DateTime(2027, 1, 15)), isFalse);
      expect(book.rules.first.isOld(DateTime(2027, 6)), isTrue);
    });
  });

  group('questions', () {
    final txns = _months();
    final nov = [for (final t in txns) if (t.date.month == 11) t];
    Answer ask(String q) =>
        answer(q, shown: nov, all: txns, period: 'November 2026', book: book);

    test('about spending use the payments shown', () {
      expect(ask('Top spending category').text, contains('Rent: ₹15,000.00, or 50%'));
      expect(ask('How much did I spend on food?').text, contains('₹6,000.00'));
      expect(ask('how much did i spend at demo cafe').text, contains('1 payment'));
      expect(ask('How much did I save?').text, contains('kept ₹10,000.00'));
      expect(ask('what did I spend').text, contains('₹30,000.00'));
      expect(ask('anything unusual?').text, contains('Nothing looks'));
      expect(ask('how much can I spend').text, contains('₹10,000 a month'));
    });
    test('about a price fill in the check', () {
      final mac = ask('Can I afford a MacBook Air?');
      expect((mac.wantsPrice, mac.item, mac.pricePaise), (true, 'MacBook Air', null));
      final phone = ask('can i buy a phone for 25k');
      expect((phone.item, phone.pricePaise), ('phone', 2500000));
      expect(ask('Can I afford a bike of ₹1.2 lakh?').pricePaise, 12000000);
      expect(ask('can I afford it?').item, '');
    });
    test('about rules show sources, and others are not guessed', () {
      expect(ask('what is the gst on a TV').rules, isNotEmpty);
      final none = ask('who won the match');
      expect(none.rules, isEmpty);
      expect(none.text, contains('cannot answer'));
    });
  });
}
