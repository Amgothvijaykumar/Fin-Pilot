# FinPilot AI: Technical Requirements (TRD)

Last updated: 2026-12-25 · What the product should do is in [PRD.md](PRD.md).

## 1. Technology

| Part | Choice | Why |
|---|---|---|
| App | Flutter 3.50.1, Dart 3.14 | One codebase, fast to change |
| Phones | Android 7.0 (API 24) or newer; targets API 36 | Flutter's default |
| PDF text | `pdfrx` (PDFium) | Runs on the phone, gives the position of each letter, MIT licence |
| Database | `sqflite_sqlcipher` | SQLite with AES-256 encryption |
| Key storage | `flutter_secure_storage` | Protects the key with the Android Keystore |
| Payee codes | `crypto` | HMAC-SHA256, from the Dart team |
| App lock | `local_auth` | Uses the phone's own fingerprint, face or PIN; from the Flutter team |
| Opening a source | `url_launcher` | Uses the phone's browser, so the app needs no internet permission; from the Flutter team |
| File picker | `file_selector` | Uses Android's own picker; needs no storage permission |

## 2. Structure

```
lib/
  main.dart                      Starts the app; welcome screen or the tabs
  app_state.dart                 What the screens show and every change they make
  ui/                            Screens, shared widgets and the theme
  core/                          Rules only: no screens, files or database
    csv_statement_parser.dart    CSV reading, heading detection, row checks
    pdf_table.dart               Rebuilds a table from word positions
    money.dart                   Amounts as whole paise
    pii_masker.dart              Hides UPI IDs and long numbers
    categorizer.dart             Corrections first, then keyword rules
    analytics.dart               Totals, unusual spending, EMI, affordability
    txn.dart                     One transaction
    banks.dart                   Bank names, recognised by table headings
    transfers.dart               Finds possible own transfers
    app_copies.dart              Hides PhonePe copies of bank payments
    upi_id.dart                  Tells shop UPI IDs from personal ones
    payee_code.dart              Private codes that link payments to one UPI ID
    category_words.dart          Brands, shop words and names used for sorting
    payee.dart                   Readable payment names, for display only
    spending_plan.dart           Usual month, purchase check, latest balance
    gov_rules.dart               Government rules with their sources and dates
    rule_search.dart             Finds the rules that match a question
    ask.dart                     Answers known kinds of question
  data/
    pdf_statement.dart           Opens a PDF and gets its words
    phone_lock.dart              Asks for the phone's fingerprint or PIN
    transaction_store.dart       Encrypted database, and a test version
    database_key.dart            Creates and loads the key
```

`core/` must not use anything from `data/` or any screen, so it can be tested
without a phone.

## 3. Import flow

```mermaid
flowchart LR
  A[Chosen file] --> B{Starts as a PDF?}
  B -- yes --> C[Read words and positions]
  C --> D[Rebuild table]
  B -- no --> E[Read CSV rows]
  D --> F[Find columns by heading]
  E --> F
  F --> G[Check dates, amounts, balances]
  G --> H[Hide IDs and numbers]
  H --> I[Choose category]
  I --> J[(Encrypted database)]
```

PDF and CSV share every step from "Find columns", so a fix there helps both.

### Reading PDF tables

- **Headings** may take up to three lines ("TRANSACTION" above "DATE").
- **Dates** may contain spaces ("1 Nov 2026") or wrap onto a second line (SBI).
- **Amounts** go to the column whose right edge or middle they line up with.
  Other text and long reference numbers are kept out of amount columns.
- **Wrapped descriptions** are matched to dates by position. Text centred on the
  date (BOB) and text starting level with it (Jio) are both tried, and the
  better fit is used.
- **Text cut at a fixed length** (Jio) is joined without a space.

- **Money in or out**, when a statement does not say (slice), is worked out from
  the balance: it must rise or fall by exactly the amount. The first row uses the
  opening balance above the table. If nothing fits, the row is reported.
- **Dates** can be day-first numbers, ISO, "1 Nov 2026", "01 Dec '26" or
  "Dec 24, 2026". Times in the date column are ignored.
- **Currency symbols** are ignored, as some PDF fonts report them wrongly.

No step depends on the bank's name. A new bank needs code only if its layout breaks
one of these rules, or to be named without asking the user.

### Rules that must stay true

1. Money is a whole number of paise, never a decimal type.
2. A row must have exactly one of debit or credit, or it is reported, not guessed.
3. Dates are day-first. Impossible dates are rejected.
4. Each balance must equal the one before it plus or minus the amount.
   Differences are reported.
5. Masking happens before saving.

### Finding own transfers

- A debit and a credit are paired when they have the same amount, are in
  different banks, and are at most two days apart.
- Pairs where both banks show a number with the same last four digits (such as
  the UPI reference) come first. Each payment is used once.
- Nothing changes until the user confirms. Confirming sets both payments to
  "Self transfer", but does not teach the app that payee.

### Choosing a category

`Categorizer` uses the first of these that fits. The words are in
`lib/core/category_words.dart`, so a new shop needs one word there and no other code.

1. The category the user chose for this payee, found by its payee code, then its name
2. The user's own money: slice atoms, or a payee equal to the user's full name
3. A known brand, including its legal name, in the text or at the start of the UPI ID
   (a credit from a brand is a refund)
4. A word that describes the shop, such as "tiffin" or "kiranam", in the text or the ID
5. The last word of a name the bank cut short, if it fits only one category
6. Likely food: up to Rs 200 to a shop of unknown kind, or up to Rs 50 to a stranger.
   Not for family words or anyone who has paid the user
7. A person: a common name or family word, someone who has paid the user, or a UPI ID
   made from a phone number or a name

Step 6 is a guess, so it is saved with `needs_review` = 1 and shown as "Likely Food". It
counts as Food in the totals until the user changes it. A UPI ID shows whether the payee
is a shop, but not what it sells. The limits come from
[NPCI's merchant figures](https://www.npci.org.in/product/ecosystem-statistics/upi) for
November 2026: fast food, restaurants, bakeries, pan shops and sweet shops together had
about as many payments as groceries, but smaller ones. The ID patterns in `upi_id.dart`
come from real statements; no official list of them was found.

Payments with one payee code share a category if the sorted ones all agree.

Anything else stays "Uncategorised". UPI IDs are hidden before
saving, so these steps can use them only while a statement is being read. Adding a statement
again fills in missing categories.

Raise `Categorizer.rulesVersion` when the rules change: saved payments that still need
a category are then sorted again. Categories already set are kept, except that own money
(step 2) is corrected, and small payments under "People" can become likely food (step 6)
unless the user chose "People".

### The plan and the rules

- **Usual month:** the average of whole months. A first or last month that the statement
  only partly covers is left out, unless there is nothing else.
- **Limit for wants:** income, less needs, other payments (people, cash, no category) and
  the savings goal. The goal starts at 20% and the user can change it.
- **Purchase:** three months of usual spending are kept aside. The lower end of the 3 to 6
  months advised by the National Centre for Financial Education is used.
- **Balance:** taken from the last payment of each bank. It is left empty if the last
  payment of the day is not clear.
- **Rules (retrieval):** `rule_search.dart` ranks the rules with BM25. The matching rule is
  shown as written, with its source. No language model is used, so nothing is made up, but
  unusual questions may not be understood.

**To update a rule:** read its source, edit `gov_rules.dart`, and change `rulesChecked` once
all rules were checked. `until` is the end of a known period; after it, the app says the
rule may have changed. The savings rates end on 31 December 2026.

### Payment apps

PhonePe lists payments made from a bank account, so the bank lists them too.
`withoutAppCopies` hides the PhonePe copy when the amount, direction and last four
digits of the UPI reference match, and the dates are at most a day apart. It runs
when data is loaded, so import order does not matter and nothing is deleted.

## 4. Data

Database version: 4

**transactions**

| Column | Type | Notes |
|---|---|---|
| `txn_key` | TEXT, primary key | Date, amount, balance, masked text and a repeat number |
| `date` | TEXT | `YYYY-MM-DD` |
| `description` | TEXT | Masked |
| `amount_paise` | INTEGER | Always positive |
| `is_credit` | INTEGER | 1 = money in |
| `balance_paise` | INTEGER | May be empty |
| `category` | TEXT | |
| `needs_review` | INTEGER | 1 = no category, or only a likely one |
| `bank` | TEXT | Added in version 2; empty for older payments until imported again |
| `payee_code` | TEXT | Added in version 4; the same for every payment to one UPI ID. Empty if there is no ID, or until imported again |

**corrections:** `merchant` (TEXT, primary key), `category` (TEXT)

**rejected_transfers** (version 2): `pair` (TEXT, primary key)

**settings** (version 3): `name` (TEXT, primary key), `value` (TEXT). Holds the
user's name, the theme, the app lock, hidden alerts, and whether the welcome screen is done. It is encrypted with
the rest and cleared by "Delete everything".

Any change to these tables must raise the database `version` and add an
`onUpgrade` step, so saved data is kept.

## 5. Security

| Risk | Protection | Status |
|---|---|---|
| Database file is copied | SQLCipher with a random 256-bit key | Done |
| Key is stolen from storage | Protected by the Android Keystore | Done |
| A hidden UPI ID is worked out from its payee code | HMAC-SHA256 with a secret made from the database key, which is not in the database. A plain hash would let phone numbers be guessed | Done |
| Key is lost by accident | Automatic erase is turned off; an existing database never gets a new key | Done |
| Cloud backup copies the data | `allowBackup="false"` | Done |
| Someone uses the unlocked phone | Optional app lock: at opening and after 30 seconds away. It stays closed if the phone cannot check. It hides the app's contents in recent apps. It guards the screens only; the database key does not depend on it | Done |
| Statement PDFs left in Downloads unlocked | Locked PDFs are read directly, so no unlocked copy is needed. The password is only passed to the PDF engine: never saved or logged | Done |
| Release signed with the public debug key | Private signing key, kept out of Git | F20 |

If the key is lost, the data cannot be recovered. The user must import again.

The test build has internet permission because Flutter's tools need it. The app's
own manifest does not ask for it. Check this again on the release build.

## 6. Testing

Run `flutter analyze` and `flutter test`. There are 115 tests, covering:

- amounts, dates, masking, categories and calculations
- CSV layouts, wrong balances and repeated imports
- fake BOB, Jio and SBI PDFs, created during the test and read by the real PDF engine
- a 700-payment PDF (about 75 ms on the development Mac)
- key creation, reuse and loss
- PhonePe, slice and six other layouts, placed on a page word by word
- PhonePe copies of bank payments
- the welcome, upload, search, category and delete steps, and every main screen on a
  small phone with large text
- PDFs locked with a password: right, wrong and cancelled
- the monthly plan, purchase check, questions and rule search
- the app lock: opening, time away, Back, open dialogs, and the setting
- transfer matching, the bank filter, and confirming or rejecting on screen

**Checked by hand on a Nothing A142 (Android 16):** sample CSV, fake BOB and
Jio PDFs, real BOB and slice statements (all rows read, no balance
mismatches, slice totals equal the bank's own), a real PhonePe
statement (191 payments, equal to a separate count of the PDF's text),
the move to the encrypted database, the upgrade to database version 2 (figures
unchanged), and reopening after a restart.

**Not tested yet:** real Jio and SBI statements, finding
transfers in real statements, and the encrypted database in an automated test (it
needs a phone).

## 7. Plans for later features

These are starting points, not final decisions.

- **On-device AI (F17):** use it only when corrections and keywords find nothing.
  Try text matching (embeddings) before a language model, as it is smaller.
- **Chat (F18):** code calculates every figure; the model only explains it.
