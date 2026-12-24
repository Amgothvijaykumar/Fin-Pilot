# FinPilot AI: Technical Requirements (TRD)

Last updated: 2026-12-24 · What the product should do is in [PRD.md](PRD.md).

## 1. Technology

| Part | Choice | Why |
|---|---|---|
| App | Flutter 3.50.1, Dart 3.14 | One codebase, fast to change |
| Phones | Android 7.0 (API 24) or newer; targets API 36 | Flutter's default |
| PDF text | `pdfrx` (PDFium) | Runs on the phone, gives the position of each letter, MIT licence |
| Database | `sqflite_sqlcipher` | SQLite with AES-256 encryption |
| Key storage | `flutter_secure_storage` | Protects the key with the Android Keystore |
| File picker | `file_selector` | Uses Android's own picker; needs no storage permission |

## 2. Structure

```
lib/
  main.dart                      Screens and import flow
  core/                          Rules only: no screens, files or database
    csv_statement_parser.dart    CSV reading, heading detection, row checks
    pdf_table.dart               Rebuilds a table from word positions
    money.dart                   Amounts as whole paise
    pii_masker.dart              Hides UPI IDs and long numbers
    categorizer.dart             Corrections first, then keyword rules
    analytics.dart               Totals, unusual spending, EMI, affordability
    txn.dart                     One transaction
  data/
    pdf_statement.dart           Opens a PDF and gets its words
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
- **Amounts** go to the column whose right edge or middle they line up with.
- **Wrapped descriptions** are matched to dates by position. Text centred on the
  date (BOB) and text starting level with it (Jio) are both tried, and the
  better fit is used.
- **Text cut at a fixed length** (Jio) is joined without a space.

### Rules that must stay true

1. Money is a whole number of paise, never a decimal type.
2. A row must have exactly one of debit or credit, or it is reported, not guessed.
3. Dates are day-first. Impossible dates are rejected.
4. Each balance must equal the one before it plus or minus the amount.
   Differences are reported.
5. Masking happens before saving.

## 4. Data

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
| `needs_review` | INTEGER | 1 = no category found |

**corrections:** `merchant` (TEXT, primary key), `category` (TEXT)

Any change to these tables must raise the database `version` and add an
`onUpgrade` step, so saved data is kept. F13 will need this for a bank column.

## 5. Security

| Risk | Protection | Status |
|---|---|---|
| Database file is copied | SQLCipher with a random 256-bit key | Done |
| Key is stolen from storage | Protected by the Android Keystore | Done |
| Key is lost by accident | Automatic erase is turned off; an existing database never gets a new key | Done |
| Cloud backup copies the data | `allowBackup="false"` | Done |
| Someone uses the unlocked phone | App lock | F14 |
| Statement PDFs left in Downloads | Reading locked PDFs directly | F15 |
| Release signed with the public debug key | Private signing key, kept out of Git | F20 |

If the key is lost, the data cannot be recovered. The user must import again.

The test build has internet permission because Flutter's tools need it. The app's
own manifest does not ask for it. Check this again on the release build.

## 6. Testing

Run `flutter analyze` and `flutter test`. There are 26 tests, covering:

- amounts, dates, masking, categories and calculations
- CSV layouts, wrong balances and repeated imports
- fake BOB and Jio PDFs, created during the test and read by the real PDF engine
- a 700-payment PDF (about 75 ms on the development Mac)
- key creation, reuse and loss

**Checked by hand on a Nothing A142 (Android 16):** sample CSV, fake BOB PDF, the
move to the encrypted database, and reopening after a restart.

**Not tested yet:** real statements, Jio PDF on the phone, and the encrypted
database in an automated test (it needs a phone).

## 7. Plans for later features

These are starting points, not final decisions.

- **Own transfers (F12):** match a debit in one bank with an equal credit in
  another within a day or two, then ask the user to confirm. Needs F13 first or
  together.
- **On-device AI (F17):** use it only when corrections and keywords find nothing.
  Try text matching (embeddings) before a language model, as it is smaller.
- **Chat (F18):** code calculates every figure; the model only explains it.
