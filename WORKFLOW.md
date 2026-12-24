# Workflow and change log

Every code change is recorded here, newest first.

## How we make a change

1. Pick a feature from the [PRD](docs/PRD.md) and create a branch.
2. Change the code and add or update tests, using made-up data only.
3. Run `flutter analyze` and `flutter test`.
4. Try it on the phone if it changes what the user sees or how data is saved.
5. Add an entry below. Update the PRD status and the TRD if they are affected.
6. Commit the code and the entry together, then push.

## Entry template

```
### YYYY-MM-DD: Short title
**Why:** the reason, with the feature ID
**Changed:** what is different, and the main files
**Checked:** tests and phone checks, and anything not tested
**Commit:** the branch, and the commit if known
```

## Log

### 2026-12-25: Read two official sites that phones refused (F28)
**Why:** on a phone, "Check now" could not read the savings rates or the insurance and
pension pages.
**Cause:** nsiindia.gov.in and financialservices.gov.in do not send the certificate that links
them to a trusted issuer. Computers often fetch it by themselves; Android does not.
**Changed:** the missing public certificates are in `rules/site_certificates.pem` and are
used by `fetchPage`. Site identity checks stay on. "Government rules" now names the site that
could not be read.
**Checked:** 138 tests. With the trusted issuers copied from a phone, both sites failed
without the file and passed with it. The user confirmed that all five checks work on a phone. Not
tested yet: the background check, which Android has scheduled.
**Commit:** branch `fix/site-certificates`

### 2026-12-25: "Can I afford it?" answers the purchase first (F10)
**Why:** the user had enough money for a small item, but the app said to save for years. It
had added the 3-month emergency fund to the price, without making that clear.
**Changed:** the answer now shows money, less the price, and what is left or missing for the
item alone. There are four answers: yes, uses emergency money, leaves very little (under one
month of spending), and not enough yet. The emergency fund is a separate goal with its own
time. Loan advice is shown only if there is not enough money. The old combined calculation
was removed (`lib/core/spending_plan.dart`, `lib/ui/advisor_page.dart`). The rules file is
now version 2, because one text described the old way.
**Checked:** 137 tests, and the new answers viewed with made-up data. Not tested yet: on a
phone.
**Commit:** branch `feat/clearer-purchase-answer`

### 2026-12-25: The app checks official policy pages itself (F28)
**Why:** the rules were part of the code, and the user wants the app, not a cloud job, to
keep them current.
**Changed:** the app reads the repo rate (RBI) and savings rates (National Savings
Institute) about once a week and puts them in the rules. It checks that five current pages
(NCFE, DICGC, PMJJBY, PMSBY, Atal Pension) still say what a rule needs, and marks the rule
if one does not, twice in a row. About once a day it lists titles of new RBI documents that
can matter to people. Checks run in the background and when the app opens
(`lib/data/policy_updates.dart`, `lib/core/policy_readers.dart`, `policy_state.dart`).
"Government rules" shows each check and has "Check now"; Profile has a switch. The rules
moved to `rules/gov_rules.json`, and a newer copy is read from this repository. New: internet
permission, and the packages `workmanager` and `path_provider`.
**Does not do:** read or explain new documents, or notice changes to rules that come from a
dated press release or circular (GST, income tax, UPI, loans). Those need a person.
**Fixed while checking:** "All sorted" did not fit on a small phone with large text.
**Checked:** 134 tests with made-up pages. The real RBI, savings, insurance, pension and
advice pages were read once from a computer, and all gave the right figures. Not tested
yet: the background check on a phone, and the rules file, which must be on `main` first.
**Commit:** branch `feat/rule-updates`

### 2026-12-25: Dashboard design, explained plan and government rules (F10, F27, F28)
**Why:** the user gave a design to follow, and asked for the reasons behind "how much can
I spend" and for current government rules.
**Changed:** green design with Dashboard, Advisor, Activity and Import; the profile opens
from the top right. Dashboard has a three-month chart, a three-month view, questions and
an alert for a high payment that can be hidden. Advisor replaces Plan. It shows a
monthly limit for wants, what must not be spent, why, and how to get there. The balance is
filled in from statements when it is clear. The app has 16 rules with their sources
(`lib/core/gov_rules.dart`), found by a search on the phone (`rule_search.dart`). New
icon. New package: `url_launcher`, from the Flutter team, to open a source in the browser.
**Differs from the design:** rupees; Android's own fonts; "All sorted" replaces "Verified",
because the app cannot verify a month; extra cards for transfers and likely food.
**Fixed while checking:** chip labels were white on a light colour, and "MacBook Air" found
the tax rule for air conditioners.
**Checked:** 115 tests, and Dashboard, Advisor and Activity viewed with made-up data. 15
rules were compared with official web pages or official search extracts; the UPI fee
delay comes from a news report (ANI, 23 December 2026). Installed but not opened on a
phone. Not tested yet: the new screens on a phone, and opening a source.
**Commit:** branch `feat/app-lock`

### 2026-12-25: App lock (F14)
**Why:** anyone holding the unlocked phone could open FinPilot and see the payments.
**Changed:** Profile has an "App lock" switch, off at first. When it is on, FinPilot asks
for the phone's fingerprint, face or PIN when it opens and after 30 seconds away. The
lock covers every screen and dialog and leaves them as they were. Android's list of
recent apps no longer shows the contents; before Android 13 this also blocks
screenshots. Turning the switch on or off needs the phone's lock too. Main files:
`lib/data/phone_lock.dart`, `lib/ui/lock_page.dart`, `lib/app_state.dart` and
`MainActivity.kt`. New package: `local_auth`, from the Flutter team.
**Checked:** 97 tests, with a stand-in for the phone's prompt. The user confirmed that
the lock works on a phone. Not tested yet: Android 12 or older.
**Commit:** branch `feat/app-lock`

### 2026-12-25: Likely food and UPI ID rules (F26)
**Why:** many small food payments were under "People" or "Uncategorised", because the
bank shows only a UPI ID or the seller's own name.
**Changed:** the new `lib/core/upi_id.dart` tells shop IDs from personal IDs. Brands and
shop words inside a UPI ID are used. A payment with no other clue is marked "Likely
Food" if it is up to Rs 200 to a shop, or up to Rs 50 to a stranger. It counts as Food,
is shown as likely, and Home has a card to check these. The limits are based on NPCI's
merchant figures for November 2026. Saved payments are sorted again after the update,
which can move small ones from "People" to "Likely Food".
**Checked:** 89 tests. Three real statements, 431 payments: 295 sorted, 107 likely food,
29 left to sort. Likely food is a guess and the user has not confirmed it. In the PhonePe
statement, 34 of 53 payments up to Rs 200 to shops with a clear name were food, so expect
some to be wrong. Installed on a phone but not opened there, so the upgrade of saved
payments and the new card are only checked by automated tests.
**Commit:** branch `feat/locked-pdfs`

### 2026-12-25: Open locked PDFs (F15)
**Why:** most banks lock their statements, and making an unlocked copy is slow and
leaves a readable file on the phone.
**Changed:** the upload page asks for the password when a PDF is locked, and asks again
if it is wrong. The password is used once and never saved (`lib/data/pdf_statement.dart`,
`lib/ui/upload_page.dart`).
**Checked:** 82 tests, some with a really locked PDF. One-off checks: PDFs locked by
macOS, and with AES-128 and AES-256. Not tested yet: a real locked bank statement.
**Commit:** branch `feat/locked-pdfs`

### 2026-12-25: Recognise repeat payees (F22)
**Why:** Bank of Baroda shows UPI IDs instead of names, so each payment to the same
shop had to be sorted separately.
**Changed:** each UPI ID becomes a private code (`lib/core/payee_code.dart`), and the ID
is still never saved. One choice applies to every payment with that code, including in
later statements. A payment's details show how many others will change. The database is
now version 4, with a `payee_code` column. New direct package: `crypto`.
**Fixed:** payments marked only "gpay" were treated as one payee.
**Checked:** 78 tests. A real Bank of Baroda statement: 54 of 122 payments left to sort
(was 63), needing 42 choices. The upgrade was opened on a phone. Not tested yet: a
second month of the same bank.
**Commit:** branch `feat/repeat-payees`

### 2026-12-25: Better categories (F26)
**Why:** most payments were left "Uncategorised". Real statements showed missing local
shop words, names cut short by the bank, no category for people, and slice atoms
counted as spending.
**Changed:** new rules in `lib/core/categorizer.dart`, with the words in
`lib/core/category_words.dart`. New "People" category. slice atoms and payments to the
user's own full name are self transfers. Saved payments are sorted again after an
update, a name change or an import.
**Fixed:** one category choice could apply to every unnamed slice bank transfer.
**Checked:** 71 tests. Payments left to sort in real statements: PhonePe 180 to 24 of
191, slice 92 to 20 of 118, Bank of Baroda 120 to 63 of 122. Names were read over, but
not every category was confirmed by the user.
**Commit:** branch `feat/better-categories`

### 2026-12-25: New design with a profile and guided upload (F25)
**Why:** the app should be easy for a new user to understand.
**Changed:** a welcome screen, a profile (name, saved statements, light or dark), an
upload page that shows the result, and Home, Payments, Plan and Profile tabs. Payments
have readable names, search and filters. One bank's payments can be removed. New app
name, icon and launch screen. Screens are in `lib/ui/`, and their data in
`lib/app_state.dart`. The database is now version 3, with a `settings` table.
**Checked:** 60 tests, and each main screen viewed with made-up data. The upgrade was
opened on a phone. Not tested yet: a real import through the new upload page.
**Commit:** branch `feat/new-design`

### 2026-12-25: Invented values in tests
**Why:** some amounts, balances and a reference number in the tests had been copied
from screenshots of real statements.
**Changed:** replaced them with invented values, and made the rule in `CLAUDE.md`
clearer. No app code changed.
**Checked:** 52 tests.
**Commit:** branch `feat/own-transfers`

### 2026-12-25: Read most banks' PDFs by structure (F23, F24)
**Why:** PhonePe and slice statements failed on their dates, and adding banks one by
one does not scale.
**Changed:** more date and heading styles, combined Dr/Cr columns, and details over
several lines. When a statement does not say if money came in or out, it is worked
out from the balance (`lib/core/csv_statement_parser.dart`,
`lib/core/pdf_table.dart`). The new `lib/core/app_copies.dart` stops a payment being
counted twice when PhonePe and the bank both list it. More banks to choose from.
**Fixed:** a signed or wide amount could be taken as part of the description.
**Checked:** 52 tests, and PhonePe-style and slice-style PDFs through the PDF engine.
A real slice statement matches the bank's totals exactly. A real PhonePe statement
(191 payments) matches a separate count of the PDF's text. Not tested yet: PhonePe
together with the statement of the bank account it pays from.
**Commit:** branch `feat/own-transfers`

### 2026-12-25: State Bank of India PDF import (F21)
**Why:** an SBI statement failed with "No transactions were found".
**Changed:** `lib/core/pdf_table.dart` now reads dates with spaces ("1 Nov 2026")
and dates that wrap onto a second line. Reference text can no longer be taken for
an amount. If dates still cannot be read, the message lists the table headings.
**Fixed:** a dash at the end of a wrapped line was lost. Descriptions containing
one now get a different key, so clear the app before importing old PDFs again.
**Checked:** 38 tests, including the original failure with a fake SBI PDF. A real
BOB statement was also confirmed on the phone (August closing balance matched).
Not tested yet: a real SBI statement.
**Commit:** branch `feat/own-transfers`

### 2026-12-24: Banks and own transfers (F12, F13)
**Why:** moving money between two of the user's banks counted as both income and
spending.
**Changed:** each payment records its bank, recognised from the statement headings
or chosen by the user (`lib/core/banks.dart`). `lib/core/transfers.dart` suggests
transfers, and `lib/transfers_page.dart` lets the user confirm or reject them. The
dashboard has a bank filter. The database is now version 2.
**Checked:** 35 tests. On the phone: the database upgraded, stayed encrypted and
kept the same figures (sample data). Not tested yet: real statements, and
finding transfers in them.
**Commit:** branch `feat/own-transfers`

### 2026-12-24: Project documents
**Why:** to agree what we are building and keep a record of changes.
**Changed:** added `docs/PRD.md`, `docs/TRD.md`, this file, and `CLAUDE.md`, which
tells Claude to keep this log updated. No app code changed.
**Checked:** documents compared with the code.
**Commit:** on `feat/pdf-import`, together with this entry

### 2026-12-24: Jio Payments Bank PDF import (F3)
**Why:** second bank for PDF import.
**Changed:** `lib/core/pdf_table.dart` now reads headings on several lines, centred
amounts, and text cut in the middle of a word.
**Checked:** test with a fake Jio PDF. Not yet imported on the phone, and no real
statement tested.
**Commit:** `3947050` on `feat/pdf-import`

### 2026-12-24: Encrypted database (F11)
**Why:** real statements should not be stored in a readable file.
**Changed:** replaced `sqflite` with `sqflite_sqlcipher`. The new
`lib/data/database_key.dart` keeps the key in secure storage.
`lib/data/transaction_store.dart` moves old data across, and deletes the old file
only after every row is confirmed.
**Checked:** key tests. On the phone: the file is unreadable, all three months were
kept, and the app reopens after a restart.
**Commit:** `873b667` on `feat/pdf-import`

### 2026-12-24: Bank of Baroda PDF import (F2)
**Why:** banks give statements as PDFs, not CSVs.
**Changed:** added `lib/core/pdf_table.dart` and `lib/data/pdf_statement.dart`. The
import button now accepts PDF or CSV.
**Fixed:** a wrong balance was missed when a statement had an opening balance and
only one payment. A shortened "Paym" is no longer remembered as a payee.
**Checked:** tests with fake PDFs, and a fake PDF on the phone. No real statement
tested.
**Commit:** `287a1da` on `feat/pdf-import`

### 2026-12-24: First version
**Why:** start of the project (F1, F4 to F10).
**Changed:** CSV import, masking, categories, dashboard, unusual spending and
affordability check. Ran `setup.sh` to add the Android project.
**Checked:** 13 tests. On the phone, November 2026 shows ₹22,070.75 saved.
**Commit:** `5fa4d34` on `main`
