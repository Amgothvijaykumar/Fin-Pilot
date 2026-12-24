# FinPilot AI: Product Requirements (PRD)

Last updated: 2026-12-25 · App version: 0.1.0 (test build)

How it is built is in [TRD.md](TRD.md). What changed and when is in
[WORKFLOW.md](../WORKFLOW.md).

## 1. The problem

Bank statements list every payment but do not answer simple questions: Where did
my money go? How much did I save? Can I afford this? Many finance apps answer
them by sending bank data to a server.

## 2. The product

An Android app that reads bank statements and explains spending, with all
analysis done on the phone.

**Main user:** someone in India who uses UPI often, has one or more bank
accounts, and wants to understand their spending without sharing bank data.

## 3. Goals

1. Import a statement in a few taps, as PDF or CSV.
2. Show correct monthly income, spending and savings.
3. Keep financial data on the phone, encrypted.
4. Say so when something could not be read. Never guess an amount.

**Not goals for now:** making payments, connecting to bank accounts directly,
investment advice, an iPhone version.

## 4. Features

Status: ✅ done · 🟡 partly done · ⬜ not started

| ID | Feature | Status | Done when |
|---|---|---|---|
| F1 | Import CSV statements | ✅ | Sample file gives ₹22,070.75 saved for November 2026 |
| F2 | Import Bank of Baroda PDF | ✅ | Totals match a real statement (August 2026 closing balance matched) |
| F3 | Import Jio Payments Bank PDF | 🟡 | Totals match a real statement (so far: fake statements only) |
| F4 | Skip payments already imported | ✅ | Importing the same file twice adds nothing |
| F5 | Warn about unreadable rows and wrong balances | ✅ | The import message gives the number of problems |
| F6 | Hide UPI IDs and long numbers | ✅ | Only the last 4 digits of long numbers are saved |
| F7 | Categories by keyword, with remembered corrections | ✅ | A correction applies to other payments to the same payee |
| F8 | Monthly dashboard | ✅ | Shows income, spending, savings and categories |
| F9 | Flag unusually high spending | ✅ | Only the unusual food order in the sample is flagged |
| F10 | "Can I afford it?" check and monthly plan | ✅ | Shows what is left after paying, what that means, and how to get there. The 3-month emergency fund is a separate goal |
| F11 | Encrypted database | ✅ | The file on the phone cannot be read without the key |
| F12 | Transfers between own accounts | 🟡 | BOB to Jio is not counted as income or spending once confirmed (not tried on real transfers yet) |
| F13 | Record and filter by bank | 🟡 | Totals can be shown for one bank or all |
| F14 | App lock (fingerprint or PIN), turned on in Profile | ✅ | The app cannot be opened without it (confirmed on a phone) |
| F15 | Password-protected PDFs | 🟡 | The app asks for the password and does not save it (so far: made-up locked PDFs only) |
| F16 | EMI calculator screen | 🟡 | The formula is done and tested; it needs a screen |
| F17 | Smarter categories with on-device AI | ⬜ | Fewer payments are left "Uncategorised" |
| F18 | Chat with four agents, using the user's own data (RAG) | 🟡 | Answers use figures calculated by the app (so far: known kinds of question, without a language model) |
| F19 | Product price lookup | ⬜ | Fills in the price for "Can I afford it?" |
| F20 | Release version | ⬜ | Signed with a private key and tested on a phone |
| F21 | Import State Bank of India PDF | 🟡 | Totals match a real statement (so far: fake statements only) |
| F23 | Import other banks' PDFs by their structure | ✅ | PhonePe, slice and most text PDFs with a headed table import (real PhonePe and slice totals match) |
| F24 | Count a payment once when PhonePe and the bank both list it | 🟡 | Importing both does not change the totals (so far: automated tests only) |
| F25 | Welcome, profile and guided upload, with a profile page | 🟡 | A new user can add a statement without help (so far: automated tests only) |
| F26 | Sort payments by brand, shop words, UPI ID, people and own money, and mark small unclear ones as likely food | 🟡 | Real statements: 29 of 431 payments left to sort, down from 392. Another 107 are marked likely food (not yet confirmed by the user) |
| F22 | Recognise repeat payees | 🟡 | One correction applies to a payee whose UPI ID is hidden (works on a real statement in tests; not yet tried in the app) |
| F27 | Dashboard design: Dashboard, Advisor, Activity, Import | 🟡 | Matches the design given by the user (so far: viewed with made-up data only) |
| F28 | Government rules with sources, searched on the phone and kept current by the app | 🟡 | The repo rate and savings rates update by themselves, doubtful rules are marked, and new RBI titles are listed (all checks worked on a phone; the background run is not confirmed yet). Other rules need a person |

## 5. Order of work

1. **Correct totals:** test real statements (F3, F21, F24), then own transfers (F12) and
   banks (F13), which are built, and repeat payees (F22)
2. **Safer to use:** app lock (F14), locked PDFs (F15)
3. **AI features:** categories (F17), chat (F18), prices (F19)
4. **Release:** F20. F16 is small and can fit in at any point.

F12 comes first because totals are wrong when both of a user's banks are
imported, and every later feature relies on those totals.

## 6. Privacy rules

- Statements and transactions never leave the phone.
- The app reads public pages: RBI, National Savings Institute, NCFE, DICGC, the Department of
  Financial Services, and this repository. It sends no user data, and the user can turn the
  automatic checks off.
- Original descriptions are never saved, only the masked version.
- Tests, samples and screenshots in this public repository use made-up data only.
- F19 needs the internet. It may send a product name, never financial data.

## 7. How we measure success

| Measure | Target |
|---|---|
| Statement totals match the bank's own | 100% |
| Rows missed without a warning | 0 |
| Payments categorised automatically | 68% of payments in three real statements, and another 25% marked likely food (was 9%). Target still to be decided |
| Time to import a one-year statement on the phone | Under 5 seconds (not measured yet) |

## 8. Known limits

- People's names in descriptions are not hidden.
- Only the repo rate and savings rates update by themselves. Rules on tax, GST, UPI and loans
  are only as new as the rules file, which a person must update. Each shows when it was
  checked, and warns once its period is over.
- If an official site changes its layout or blocks the app, that check stops working until
  the app is updated. The last figure is kept, with its date.
- The RBI feed has only the latest 10 documents, so some can be missed.
- Payments imported before banks were recorded need their statement imported
  again before transfers can be found.
- All credits except self transfers count as income, including refunds.
- Importing the same month as both PDF and CSV can count payments twice.
- Scanned PDFs are refused.
- A PDF needs a table with headings for the date, description and amount. Not
  every bank's layout can be guaranteed.
- If a statement shows neither the direction nor a balance, its amounts are
  reported as unread.

## 9. Open questions

1. What does each of the four agents do?
2. Which phones must the on-device AI run on? This limits the model size.
3. Where will product prices come from, and does it cost money?
4. Will the app be on the Play Store or only for personal use?
