import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:workmanager/workmanager.dart';

import '../core/gov_rules.dart';
import '../core/policy_readers.dart';
import '../core/policy_state.dart';

/// Every address the app asks for by itself, apart from the watched pages in the rules
/// file. Nothing about the user is sent to any of them.
final rulesAddress = Uri.https('raw.githubusercontent.com',
    '/Amgothvijaykumar/Fin-Pilot/main/rules/gov_rules.json');
final repoAddress = Uri.https('www.rbi.org.in', '/');
final savingsAddress =
    Uri.https('www.nsiindia.gov.in', '/InternalPage.aspx', {'Id_Pk': '132'});
final feedAddresses = [
  Uri.https('www.rbi.org.in', '/notifications_rss.xml'),
  Uri.https('www.rbi.org.in', '/pressreleases_rss.xml'),
];

/// Where the public information is kept: outside the encrypted database, so that a check
/// in the background never opens the user's payments.
abstract class PolicyStore {
  Future<String?> read();
  Future<void> write(String? text);
}

/// Forgets everything when the app closes. For tests.
class MemoryPolicyStore implements PolicyStore {
  String? text;
  @override
  Future<String?> read() async => text;
  @override
  Future<void> write(String? value) async => text = value;
}

class FilePolicyStore implements PolicyStore {
  Future<File> get _file async =>
      File(p.join((await getApplicationSupportDirectory()).path, 'policies.json'));

  @override
  Future<String?> read() async {
    final file = await _file;
    return await file.exists() ? file.readAsString() : null;
  }

  @override
  Future<void> write(String? text) async {
    final file = await _file;
    if (text == null) {
      if (await file.exists()) await file.delete();
      return;
    }
    // Renaming at the end means that a half-written file is never read.
    final part = File('${file.path}.$pid.part');
    await part.writeAsString(text, flush: true);
    await part.rename(file.path);
  }
}

class PolicyChecker {
  PolicyChecker(
      {PolicyStore? store,
      this.fetch = fetchPage,
      this.readBundled = _bundled,
      this.now = DateTime.now})
      : store = store ?? MemoryPolicyStore();

  final PolicyStore store;
  final Future<String> Function(Uri address) fetch;
  final Future<String> Function() readBundled;
  final DateTime Function() now;

  static Future<String> _bundled() =>
      rootBundle.loadString('rules/gov_rules.json', cache: false);

  Future<PolicyState> load() async {
    try {
      return PolicyState.parse(await store.read());
    } catch (_) {
      return PolicyState();
    }
  }

  /// The newest rules on the phone, with what the app has read put in.
  Future<RuleBook> rules(PolicyState state) async => state.apply(await _book(state));

  Future<RuleBook> _book(PolicyState state) async {
    final own = RuleBook.parse(await readBundled());
    try {
      final saved = RuleBook.parse(state.bookFile!);
      return saved.version > own.version ? saved : own;
    } catch (_) {
      return own;
    }
  }

  /// Does the checks that are due, or all of them.
  Future<PolicyState> run({bool all = false}) async {
    final state = await load();
    var book = await _book(state);
    Future<void> check(PolicyCheck c, String site, Future<void> Function() work) async {
      if (!all && !_isDue(state, c, book)) return;
      try {
        await work();
        state.tried[c] = state.worked[c] = now();
        state.unread.remove(c);
      } on SocketException {
        // Probably offline, so it is tried again the next time.
      } catch (e) {
        state.tried[c] = now();
        state.unread[c] = e is _Unread ? e.sites.join(', ') : site;
      }
    }

    await Future.wait([
      check(PolicyCheck.book, rulesAddress.host, () async {
        final file = await fetch(rulesAddress);
        if (RuleBook.parse(file).version > book.version) state.bookFile = file;
      }),
      check(PolicyCheck.savings, savingsAddress.host, () async {
        final read = readSavingsRates(await fetch(savingsAddress), now());
        final last = state.savings;
        if (last != null && read.until.isBefore(last.until)) {
          throw const FormatException('Older than the rates already read');
        }
        state.savings = read;
      }),
      () async {
        // One after the other, because both are on the same site.
        await check(PolicyCheck.repo, repoAddress.host, () async {
          final rate = readRepoRate(await fetch(repoAddress));
          final last = state.repo ?? book.rules.where((r) => r.live == 'repo').firstOrNull?.value;
          if (last != null && (rate - last).abs() > 2) {
            throw const FormatException('Too large a change to believe');
          }
          state.repo = rate;
        });
        await check(PolicyCheck.news, repoAddress.host, () async {
          final found = {for (final n in state.news) n.url: n};
          for (final a in feedAddresses) {
            for (final n in readRbiFeed(await fetch(a))) {
              found[n.url] = n;
            }
          }
          final oldest = now().subtract(const Duration(days: 60));
          state.news = (found.values.where((n) => n.date.isAfter(oldest)).toList()
                ..sort((a, b) => b.date.compareTo(a.date)))
              .take(30)
              .toList();
        });
      }(),
    ]);
    // After a new rules file, so that its pages are the ones that are read.
    book = await _book(state);
    await check(PolicyCheck.pages, '', () => _readPages(state, book));
    await store.write(state.toJson());
    return state;
  }

  Future<void> _readPages(PolicyState state, RuleBook book) async {
    final needed = <String, Set<String>>{};
    for (final w in book.rules.expand((r) => r.watch)) {
      needed.putIfAbsent(w.url, () => {}).addAll(w.has);
    }
    final misses = <String, int>{};
    final unread = <String>{};
    for (final MapEntry(key: url, value: phrases) in needed.entries) {
      final before = state.misses[url] ?? 0;
      try {
        final text = pageText(await fetch(Uri.parse(url)));
        if (!phrases.every((phrase) => pageSays(text, phrase))) misses[url] = before + 1;
      } on SocketException {
        rethrow;
      } catch (_) {
        // A page that cannot be opened says nothing about the rule.
        if (before > 0) misses[url] = before;
        unread.add(Uri.parse(url).host);
      }
    }
    state.misses = misses;
    if (unread.isNotEmpty) throw _Unread(unread);
  }

  /// New documents once a day, because the feed is short. The rest once a week, or once a
  /// day while something is missing or past its date.
  bool _isDue(PolicyState state, PolicyCheck c, RuleBook book) {
    final last = state.tried[c];
    if (last == null) return true;
    final daily = switch (c) {
      PolicyCheck.book || PolicyCheck.news => true,
      PolicyCheck.pages => state.misses.isNotEmpty,
      PolicyCheck.repo || PolicyCheck.savings =>
        state.apply(book).rules.any((r) => r.live == c.name && r.isOld(now())),
    };
    final away = now().difference(last);
    return away.isNegative ||
        away >= (daily || state.failed(c) ? const Duration(hours: 20) : const Duration(days: 7));
  }
}

class _Unread implements Exception {
  const _Unread(this.sites);
  final Set<String> sites;
}

/// Trusts what the phone trusts. Two official sites do not send every certificate that
/// links them to a trusted issuer, so those public ones are added here. Every check of a
/// site's identity stays on.
Future<SecurityContext> _security() async {
  final context = SecurityContext(withTrustedRoots: true);
  try {
    final file = await rootBundle.load('rules/site_certificates.pem');
    context.setTrustedCertificatesBytes(Uint8List.sublistView(file));
  } catch (_) {
    // The other sites can still be read.
  }
  return context;
}

/// Reads one public page. Only secure addresses, and only redirects on the same site.
Future<String> fetchPage(Uri address) async {
  final client = HttpClient(context: await _security())
    ..connectionTimeout = const Duration(seconds: 10)
    ..userAgent = 'FinPilot';
  try {
    return await _read(client, address).timeout(const Duration(seconds: 30));
  } finally {
    client.close(force: true);
  }
}

const maxPageBytes = 3000000;

Future<String> _read(HttpClient client, Uri address) async {
  var next = address;
  for (var i = 0; i < 4; i++) {
    final request = await client.getUrl(next);
    request.followRedirects = false;
    final response = await request.close();
    final to = response.headers.value(HttpHeaders.locationHeader);
    if (response.isRedirect && to != null) {
      next = next.resolve(to);
      if (next.scheme != address.scheme || next.authority != address.authority) {
        throw const HttpException('Sent to another site');
      }
      continue;
    }
    if (response.statusCode != HttpStatus.ok) {
      throw HttpException('Status ${response.statusCode}');
    }
    final bytes = BytesBuilder(copy: false);
    await for (final part in response) {
      bytes.add(part);
      if (bytes.length > maxPageBytes) throw const HttpException('Too large');
    }
    return utf8.decode(bytes.takeBytes(), allowMalformed: true);
  }
  throw const HttpException('Too many redirects');
}

const _task = 'policy-check';

/// Turns the background check on or off. Android chooses the exact time.
Future<void> schedulePolicyCheck(bool on) async {
  final work = Workmanager();
  await work.initialize(policyCheckInBackground);
  if (!on) return work.cancelByUniqueName(_task);
  await work.registerPeriodicTask(_task, _task,
      frequency: const Duration(days: 1),
      initialDelay: const Duration(hours: 12),
      constraints:
          Constraints(networkType: NetworkType.connected, requiresBatteryNotLow: true),
      existingWorkPolicy: ExistingPeriodicWorkPolicy.keep);
}

/// Started by Android without the app's screens. It only reads public pages.
@pragma('vm:entry-point')
void policyCheckInBackground() {
  Workmanager().executeTask((task, data) async {
    try {
      await PolicyChecker(store: FilePolicyStore()).run();
    } catch (_) {
      // The next check tries again.
    }
    return true;
  });
}
