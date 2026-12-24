# FinPilot AI

Android app that analyses bank statements on the phone.

Documents: [Product requirements](docs/PRD.md) ·
[Technical requirements](docs/TRD.md) · [Workflow and change log](WORKFLOW.md)

## Set up (Mac)

1. Install the tools: `brew install --cask flutter android-studio`
2. Open Android Studio once and finish its setup wizard. In
   Settings > Languages & Frameworks > Android SDK > SDK Tools, tick
   "Android SDK Command-line Tools".
3. Run `flutter doctor --android-licenses`, then `flutter doctor`.
   The Xcode and Chrome warnings can be ignored.
4. In this folder run `bash setup.sh`.
5. Turn on USB debugging on the phone, connect it, and run `flutter run`.

To try it, copy `sample_data/sample_statement.csv` (fake data) to the phone
and import it.

## Status

- [x] CSV import, ID masking, duplicate protection, balance check
- [x] Keyword categories, corrections that are remembered
- [x] Monthly totals, unusual spending, EMI formula, affordability check
- [x] PDF import: Bank of Baroda (text PDFs)
- [x] PDF import: Jio Payments Bank (text PDFs)
- [x] PDF import: State Bank of India (text PDFs)
- [x] PDF import: PhonePe, slice and other banks with a headed table
- [x] Password-protected PDFs
- [x] Encrypted database, with the key held by the Android Keystore
- [x] Bank filter, and transfers between own accounts
- [x] Welcome screen, profile, guided upload, payment search
- [x] App lock with the phone's fingerprint or PIN
- [x] Advisor: monthly plan, purchase check, government rules with sources
- [ ] Embedding and local LLM categorisation
- [ ] Chat with the four agents, using a local LLM
- [ ] Product price API

## Known limits

- Jio cuts long names at a fixed length, so two words are sometimes joined.
- Importing the same month as both PDF and CSV can add payments twice.
- People's names in descriptions are not masked.
- If the phone loses the database key, the saved data cannot be opened;
  import the statements again.
- All credits except self transfers count as income, including refunds.

Never commit real statements. Keep them in `private_statements/`, which Git ignores.
