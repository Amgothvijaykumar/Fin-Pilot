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
