# FinPilot AI

Android app that analyses bank statements on the phone.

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
- [x] PDF import: Bank of Baroda (text PDFs, unlocked)
- [ ] PDF import: Jio Payments Bank
- [ ] Embedding and local LLM categorisation
- [ ] Chat with the four agents, and RAG
- [ ] Product price API

## Known limits

- Importing the same month as both PDF and CSV can add payments twice.
- People's names in descriptions are not masked.
- The database is private to the app but not yet encrypted.
- All credits except self transfers count as income, including refunds.

Never commit real statements. Keep them in `private_statements/`, which Git ignores.
