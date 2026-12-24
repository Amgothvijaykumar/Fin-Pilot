import 'dart:convert';
import 'dart:io';

import 'package:finpilot_ai/core/gov_rules.dart';
import 'package:finpilot_ai/core/policy_readers.dart';
import 'package:finpilot_ai/core/policy_state.dart';
import 'package:finpilot_ai/core/txn.dart';
import 'package:finpilot_ai/data/policy_updates.dart';
import 'package:finpilot_ai/data/transaction_store.dart';
import 'package:finpilot_ai/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _page = 'https://www.pib.gov.in/demo';

/// A made-up rules file. [rule] and [change] replace parts of it.
String _file(
        {int version = 1,
        Map<String, Object?> rule = const {},
        Map<String, Object?> change = const {}}) =>
    jsonEncode({
      'format': 1,
      'version': version,
      'checked': '2027-01-05',
      'rules': [
        {
          'title': 'Demo rule $version',
          'text': 'A made-up rule.',
          'words': 'demo',
          'source': 'Demo office',
          'url': _page,
          'watch': [
            {'url': _page, 'has': ['777', 'demo cover']},
          ],
          ...rule,
        },
        {
          'title': 'The main rate went up to 5%', 'text': 'Made up.', 'words': 'repo', //
          'source': 'Demo', 'url': _page, 'until': '2027-02-05', 'live': 'repo', 'value': 5,
        },
        {
          'title': 'Savings rates', 'text': 'Made up.', 'words': 'ppf', //
          'source': 'Demo', 'url': _page, 'until': '2027-03-31', 'live': 'savings',
        },
      ],
      ...change,
    });

String _repo(String rate) => '<table><tr><th>\n Policy Repo&nbsp;Rate </th><td> : $rate% '
    '</td></tr><tr><th>Fixed Reverse Repo Rate</th><td>: 3.21%</td></tr></table>';

/// A table laid out like the official one. Each value is the rate for one quarter.
String _savings(List<String> quarters,
    {String years = '<td colspan="4"><b>2026- 2027</b></td><td colspan="4">2027 - 2028</td>',
    String cell = '<td>',
    int header = 8}) {
  const names = ['April-June', 'July-Sep', 'Oct-Dec', 'Jan-Mar'];
  return '<table border="1"><tr><td></td>$years</tr><tr><td></td>'
      '${[for (var i = 0; i < header; i++) '<td><b>${names[i % 4]}</b></td>'].join()}</tr>'
      '${[
    for (final name in [
      'Savings Account', '5 Year Recurring Deposit', '5 Year Senior Citizens Savings Scheme', //
      '5 Year National Savings Certificate', 'Public Provident Fund',
      'Sukanya Samriddhi Account Scheme', 'Kisan Vikas Patra',
    ])
      '<tr><td><b>$name</b></td>${quarters.map((q) => '$cell$q </td>').join()}</tr>',
  ].join()}</table>';
}

String _feed(List<(String, String, String)> items) => '<rss><channel><title>RBI</title>${[
      for (final (title, link, date) in items)
        '<item><title><![CDATA[$title]]></title><description><![CDATA[<table><tr><td>x</td>'
            '</tr></table>]]></description><link>$link</link><pubDate>$date</pubDate></item>',
    ].join()}</channel></rss>';

String _doc(int id) => 'https://www.rbi.org.in/scripts/NotificationUser.aspx?Id=$id&amp;Mode=0';

/// Made-up sites. A missing page gives an error, as a blocked one would.
class _Sites {
  final memory = MemoryPolicyStore();
  DateTime time = DateTime(2027, 1, 6, 9);
  bool offline = false;
  List<Uri> asked = [];
  late Map<Uri, String?> pages = {
    rulesAddress: _file(),
    repoAddress: _repo('5.00'),
    savingsAddress: _savings(['7.1', '7.2', '7.3', '7.4']),
    feedAddresses[0]: _feed([
      ('Digital Payments &amp; You Directions', _doc(1), 'Tue, 05 Jan 2027 16:50:00'),
      ('Treasury Bills Auction', _doc(2), 'Tue, 05 Jan 2027 16:50:00'),
    ]),
    feedAddresses[1]: _feed([]).replaceFirst('</channel>',
        '<item><title>Other</title><link>${_doc(3)}</link></item></channel>'),
    Uri.parse(_page): '<p>Pay Rs.777/- for the Demo&nbsp;Cover</p>',
  };

  PolicyChecker checker() => PolicyChecker(
      store: memory,
      now: () => time,
      readBundled: () async => _file(),
      fetch: (address) async {
        asked.add(address);
        if (offline) throw const SocketException('offline');
        return pages[address] ?? (throw const HttpException('Status 418'));
      });

  Future<RuleBook> rules({bool all = false}) async {
    asked = [];
    final c = checker();
    return c.rules(await c.run(all: all));
  }
}

void main() {
  group('the rules file', () {
    test('in the app is read, and its watched pages are official', () {
      final book = RuleBook.parse(File('rules/gov_rules.json').readAsStringSync());
      expect(book.rules.where((r) => r.live != null).map((r) => r.live), ['repo', 'savings']);
      expect(book.rules.where((r) => r.live == 'repo').single.value, isNotNull);
      expect(book.rules.expand((r) => r.watch), isNotEmpty);
    });

    test('is refused as a whole if any part is wrong', () {
      final bad = {
        'not json': '<html>',
        'a list': '[]',
        'too long': _file() + ' ' * 200000,
        'newer format': _file(change: {'format': 2}),
        'no version': _file(change: {'version': null}),
        'no rules': _file(change: {'rules': <Object>[]}),
        'bad rule': _file(change: {'rules': ['x']}),
        'bad date': _file(change: {'checked': 'soon'}),
        'bad until': _file(rule: {'until': 5}),
        'bad value': _file(rule: {'value': '5'}),
        'empty title': _file(rule: {'title': ' '}),
        'long text': _file(rule: {'text': 'x' * 601}),
        'bad watch': _file(rule: {'watch': ['x']}),
        'watch elsewhere': _file(rule: {
          'watch': [
            {'url': 'https://example.com', 'has': ['x']},
          ],
        }),
        for (final url in [
          'http://www.pib.gov.in/x', 'https://example.com', 'https://fakegov.in', //
          'https://pib.gov.in.example.com', 'https://rbi.org.in@example.com',
          'https://notrbi.org.in', 'https://demo.org.in', 'javascript:alert(1)',
        ])
          url: _file(rule: {'url': url}),
      };
      bad.forEach((why, file) =>
          expect(() => RuleBook.parse(file), throwsFormatException, reason: why));
    });
  });

  group('reading a page', () {
    test('finds whole phrases only', () {
      final text = pageText('<script>var a = 999;</script><p>Rs.436/- a&nbsp;year, up to '
          '&#8377; 5,00,000 for 18 to\n 50 years</p>');
      for (final yes in ['436', '5,00,000', '18 to 50 years', '₹ 5,00,000']) {
        expect(pageSays(text, yes), isTrue, reason: yes);
      }
      for (final no in ['999', '43', '36', '00,000', '5,00']) {
        expect(pageSays(text, no), isFalse, reason: no);
      }
      expect(pageSays('rs 4,436 and 1436 and 436.5', '436.5'), isTrue);
      expect(pageSays('rs 4,436 and 1436', '436'), isFalse);
    });

    test('repo rate', () {
      expect(readRepoRate(_repo('5.25')), 5.25);
      for (final bad in [
        _repo('60'), _repo('0.5'), _repo('abc'), '<html>Not authorised</html>', //
        _repo('5.25') + _repo('5.50'),
      ]) {
        expect(() => readRepoRate(bad), throwsFormatException, reason: bad);
      }
    });

    test('savings rates of the current quarter', () {
      final now = DateTime(2027, 1, 6);
      final all = readSavingsRates(_savings(['7.1', '7.2', '7.3', '7.4', '7.5']), now);
      expect(all.until, DateTime(2027, 3, 31)); // not April to June, which has not begun
      expect(all.rates['PPF'], 7.4);
      expect(all.rates.keys, savingsSchemes.keys);
      // January to March is not published yet.
      expect(readSavingsRates(_savings(['7.1', '7.2', '7.3']), now).until,
          DateTime(2026, 12, 31));
      // An older table on the same page is not used.
      final older = _savings(['5.1', '5.1', '5.1', '5.1'],
          years: '<td colspan="4">2022 - 2023</td>', header: 4);
      expect(readSavingsRates(older + _savings(['7.1']), now).rates['PPF'], 7.1);
    });

    test('a savings table that looks different is refused', () {
      final now = DateTime(2027, 1, 6);
      for (final bad in [
        '<html></html>',
        _savings(['7.1', '7.2'], cell: '<td colspan="2">'),
        _savings(['7.1'], header: 7),
        _savings(['71', '72']),
        _savings(['7.1']).replaceFirst('July-Sep', 'Oct-Dec'),
        _savings(['7.1']).replaceFirst('Public Provident Fund', 'Other'),
        _savings(['7.1']).replaceFirst('<td>7.1 </td>', '<td>-</td>'),
      ]) {
        expect(() => readSavingsRates(bad, now), throwsFormatException, reason: bad);
      }
    });

    test('RBI titles that matter to people, with safe links only', () {
      final news = readRbiFeed(_feed([
        ('Digital Lending &amp; Loans', _doc(1), 'Tue, 05 Jan 2027 16:50:00'),
        ('Interest Rate on Deposits Directions', _doc(2), 'Mon, 04 Jan 2027 10:00:00'),
        ('Payments Banks – Governance Directions', _doc(3), 'Mon, 04 Jan 2027 10:00:00'),
        ('Money Market Operations', _doc(4), 'Mon, 04 Jan 2027 10:00:00'),
        ('UPI news', 'https://example.com/x', 'Mon, 04 Jan 2027 10:00:00'),
        ('UPI news', 'http://www.rbi.org.in/x', 'Mon, 04 Jan 2027 10:00:00'),
        ('UPI news', _doc(5), 'someday'),
      ]));
      expect(news.map((n) => n.title),
          ['Digital Lending & Loans', 'Interest Rate on Deposits Directions']);
      expect(news.first.url, contains('Id=1&Mode=0'));
      expect(news.first.date, DateTime(2027, 1, 5));
      expect(() => readRbiFeed('<html>blocked</html>'), throwsFormatException);
    });
  });

  group('checking', () {
    test('new figures replace old ones, with their date', () async {
      final sites = _Sites()..pages[repoAddress] = _repo('5.25');
      final rules = (await sites.rules()).rules;
      expect(rules[1].title, "RBI's main rate is 5.25%");
      expect(rules[1].text, contains('was 5% and is now 5.25%'));
      expect(rules[1].text, contains('costlier'));
      expect((rules[1].readByApp, rules[1].checked), (true, sites.time));
      expect(rules[2].title, 'Government savings rates until March 2027');
      expect(rules[2].text, contains('PPF 7.4%, Sukanya'));
      expect(rules[0].mayHaveChanged, isFalse);
    });

    test('an unchanged rate keeps the text until its period is over', () async {
      final sites = _Sites();
      expect((await sites.rules()).rules[1].title, 'The main rate went up to 5%');
      sites.time = DateTime(2027, 2, 10);
      final later = (await sites.rules()).rules[1];
      expect(later.title, "RBI's main rate is 5%");
      expect(later.text, contains('has not changed'));
      expect(later.isOld(sites.time), isFalse);
    });

    test('news is daily and the rest weekly', () async {
      final sites = _Sites();
      await sites.rules();
      expect(sites.asked.length, 6);
      await sites.rules();
      expect(sites.asked, isEmpty);
      sites.time = sites.time.add(const Duration(days: 1));
      await sites.rules();
      expect(sites.asked.toSet(), {rulesAddress, ...feedAddresses});
      sites.time = sites.time.add(const Duration(days: 6));
      await sites.rules();
      expect(sites.asked.length, 6);
      await sites.rules(all: true);
      expect(sites.asked.length, 6);
    });

    test('blocked and strange pages change nothing, and are reported', () async {
      final sites = _Sites();
      final good = (await sites.rules()).rules.map((r) => r.text).toList();
      sites
        ..time = sites.time.add(const Duration(days: 7))
        ..pages = {repoAddress: _repo('9.00'), savingsAddress: 'Under maintenance'};
      expect((await sites.rules()).rules.map((r) => r.text), good);
      final state = await sites.checker().load();
      for (final c in PolicyCheck.values) {
        expect(state.failed(c), isTrue, reason: c.name);
      }
      expect(state.unread[PolicyCheck.pages], 'www.pib.gov.in');
      expect(state.unread[PolicyCheck.savings], 'www.nsiindia.gov.in');
      expect(state.news, hasLength(1));
      // Blocked sites are not asked again on the same day.
      await sites.rules();
      expect(sites.asked, isEmpty);
    });

    test('being offline is not a failed check', () async {
      final sites = _Sites()..offline = true;
      expect((await sites.rules()).rules, hasLength(3));
      expect((await sites.checker().load()).failed(PolicyCheck.repo), isFalse);
      sites.offline = false;
      await sites.rules();
      expect(sites.asked.length, 6);
    });

    test('a rule is doubted only after its page is wrong twice', () async {
      final sites = _Sites();
      Future<bool> doubted() async => (await sites.rules()).rules[0].mayHaveChanged;
      sites.pages[Uri.parse(_page)] = 'Pay Rs.888/- for the demo cover';
      expect(await doubted(), isFalse);
      sites.time = sites.time.add(const Duration(days: 1));
      expect(await doubted(), isTrue);
      sites.pages.remove(Uri.parse(_page)); // cannot be opened: still in doubt
      sites.time = sites.time.add(const Duration(days: 1));
      expect(await doubted(), isTrue);
      sites.pages[Uri.parse(_page)] = 'Pay Rs.777/- for the demo cover';
      sites.time = sites.time.add(const Duration(days: 1));
      expect(await doubted(), isFalse);
    });

    test('a newer rules file is used, an older or bad one is not', () async {
      final sites = _Sites()..pages[rulesAddress] = _file(version: 3);
      expect((await sites.rules()).version, 3);
      for (final file in [_file(version: 2), '<html>']) {
        sites.pages[rulesAddress] = file;
        expect((await sites.rules(all: true)).version, 3);
      }
    });

    test('damaged saved data is started again', () async {
      final sites = _Sites()..memory.text = '{"misses": 3';
      expect((await sites.rules()).rules, hasLength(3));
    });
  });

  group('fetching', () {
    late HttpServer server;
    late Uri address;
    HttpHeaders? sent;
    setUp(() async {
      // Flutter's tests answer every request with an error; this server is local.
      HttpOverrides.global = null;
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      address = Uri.parse('http://127.0.0.1:${server.port}/');
      server.listen((request) async {
        sent = request.headers;
        final reply = request.response;
        void move(String to) => reply
          ..statusCode = 302
          ..headers.set('location', to);
        switch (request.uri.path) {
          case '/missing':
            reply.statusCode = 404;
          case '/same':
            move('/');
          case '/loop':
            move('/loop');
          case '/away':
            move('http://localhost:${server.port}/');
          case '/huge':
            reply.write('x' * (maxPageBytes + 1));
          default:
            reply.add(utf8.encode('₹ ok'));
        }
        try {
          await reply.close();
        } catch (_) {
          // The app stopped reading.
        }
      });
    });
    tearDown(() => server.close(force: true));

    test('sends nothing about the user, and stays on the site', () async {
      expect(await fetchPage(address), '₹ ok');
      expect(sent!.value('user-agent'), 'FinPilot');
      expect(sent!.value('cookie'), isNull);
      expect(await fetchPage(address.resolve('same')), '₹ ok');
      for (final path in ['missing', 'loop', 'away', 'huge']) {
        await expectLater(fetchPage(address.resolve(path)), throwsA(isA<HttpException>()),
            reason: path);
      }
    });

    test('the added certificates can be read', () {
      final file = File('rules/site_certificates.pem').readAsBytesSync();
      expect(() => SecurityContext().setTrustedCertificatesBytes(file), returnsNormally);
    });

    test('only secure official addresses are built in', () {
      for (final a in [repoAddress, savingsAddress, ...feedAddresses]) {
        expect(RuleBook.isOfficialUrl('$a'), isTrue, reason: '$a');
      }
      expect(rulesAddress.scheme, 'https');
    });
  });

  group('in the app', () {
    Future<MemoryStore> filled() async {
      final store = MemoryStore();
      await store.saveSetting('welcomed', 'yes');
      await store.addAll([
        Txn(
            key: 'a',
            date: DateTime(2026, 11, 2),
            description: 'Paid to Demo Cafe',
            amountPaise: 9000,
            isCredit: false,
            category: 'Food',
            needsReview: false),
      ]);
      return store;
    }

    Future<List<bool>> open(WidgetTester tester, _Sites sites, MemoryStore store,
        {double scale = 1, Size size = const Size(400, 3000)}) async {
      tester.view
        ..physicalSize = size
        ..devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      final scheduled = <bool>[];
      await tester.pumpWidget(FinPilotApp(
          store: store,
          policies: sites.checker(),
          schedule: (on) async => scheduled.add(on),
          now: () => sites.time));
      await tester.pumpAndSettle();
      return scheduled;
    }

    Future<void> tap(WidgetTester tester, Finder what) async {
      await tester.scrollUntilVisible(what, 200, scrollable: find.byType(Scrollable).first);
      await tester.tap(what);
      await tester.pumpAndSettle();
    }

    testWidgets('it checks when opened, and shows what it found', (tester) async {
      final sites = _Sites();
      expect(await open(tester, sites, await filled()), [true]);
      expect(sites.asked.length, 6);
      await tester.tap(find.text('Advisor'));
      await tester.pumpAndSettle();
      await tap(tester, find.text('See all rules'));
      expect(find.text('Digital Payments & You Directions'), findsOneWidget);
      expect(find.textContaining('read by the app 6 Jan 2027'), findsNWidgets(2));

      sites.pages.remove(repoAddress);
      sites.time = sites.time.add(const Duration(minutes: 1));
      await tap(tester, find.text('Check now'));
      expect(find.text('Checked, but not every site could be read'), findsOneWidget);
      expect(find.textContaining('Could not read www.rbi.org.in on the last try'), findsOneWidget);
    });

    testWidgets('nothing is read when turned off or before the welcome', (tester) async {
      final sites = _Sites();
      expect(await open(tester, sites, MemoryStore()), isEmpty);
      await tester.pumpWidget(const SizedBox());
      final store = await filled();
      await store.saveSetting('auto_rules', 'no');
      final scheduled = await open(tester, sites, store);
      expect(scheduled, isEmpty);
      expect(sites.asked, isEmpty);

      await tester.tap(find.byTooltip('Profile and settings'));
      await tester.pumpAndSettle();
      await tap(tester, find.text('Check government rules'));
      await tap(tester, find.text('Check government rules'));
      expect(scheduled, [true, false]);
      expect((await store.settings())['auto_rules'], 'no');
    });

    testWidgets('the checks fit a small phone with large text', (tester) async {
      final sites = _Sites()..pages.remove(repoAddress);
      await open(tester, sites, await filled(), scale: 1.6, size: const Size(320, 640));
      expect(tester.takeException(), isNull, reason: 'dashboard');
      await tester.tap(find.text('Advisor'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'advisor');
      await tap(tester, find.text('See all rules'));
      expect(tester.takeException(), isNull, reason: 'rules');
      expect(find.text('Checks of official sites'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('All rules'), 200,
          scrollable: find.byType(Scrollable).first);
      expect(tester.takeException(), isNull);
    });
  });
}
