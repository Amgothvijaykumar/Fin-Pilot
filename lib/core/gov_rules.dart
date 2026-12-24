/// One official rule or fact, in our own words, with where it came from.
class GovRule {
  const GovRule(this.title, this.text, this.words, this.source, this.url,
      {this.until});
  final String title, text, source, url;

  /// Other words people use when asking about this.
  final String words;

  /// The last day this is known to hold, such as the end of a rate period.
  final String? until;

  /// True if the rule should be checked again at its source.
  bool isOld(DateTime now) {
    final end = until == null
        ? DateTime.parse(rulesChecked).add(const Duration(days: 120))
        : DateTime.parse(until!).add(const Duration(days: 1));
    return !now.isBefore(end);
  }
}

/// When every rule below was last compared with its source.
const rulesChecked = '2026-12-25';

const _rbi = 'Reserve Bank of India';
const _pib = 'Press Information Bureau';
const _gst = 'https://www.pib.gov.in/PressReleasePage.aspx?PRID=2163560&reg=3&lang=2';
const _dfs = 'https://financialservices.gov.in/sites/default/files/2026-05/'
    'DFS-ANNUAL-REPORT-ENGLISH-2025-26.pdf';

/// The library the app searches. It is part of the app, so a question never leaves
/// the phone. To change a rule: read its source, edit it here, update [rulesChecked].
const govRules = [
  GovRule(
      'Keep 3 to 6 months of expenses for emergencies',
      'The National Centre for Financial Education advises an emergency fund of 3 to '
          '6 months of living expenses. FinPilot keeps 3 months aside in its answers.',
      'reserve save saving safety cushion job loss hospital rainy day',
      'National Centre for Financial Education',
      'https://ncfe.org.in/financial-wellbeing/'),
  GovRule(
      'Pay for essentials first, and costly debt early',
      'The same guidance is to budget for essential expenses and savings first, and to '
          'repay the debt with the highest interest before others.',
      'budget needs wants spend spending limit plan credit card overspend reduce cut',
      'National Centre for Financial Education',
      'https://ncfe.org.in/financial-wellbeing/'),
  GovRule(
      'RBI raised its main rate to 6%',
      'On 4 December 2026 the repo rate went up by 0.5 points to 6%. Floating-rate loans '
          'can become costlier, so ask for the current rate before borrowing. The next '
          'decision is due on 5 February 2027.',
      'repo interest loan emi borrow home car personal monetary policy increase hike',
      _rbi,
      'https://www.rbi.org.in/scripts/BS_PressReleaseDisplay.aspx?prid=64116',
      until: '2027-02-05'),
  GovRule(
      'A lender must show the full cost of a loan',
      'Before you sign, you must get a Key Facts Statement with the yearly cost (APR), '
          'including fees. A fee that is not in it cannot be charged without your consent. '
          'Credit card dues are not covered.',
      'kfs emi borrow personal hidden charges processing fee apr interest compare finance',
      _rbi,
      'https://www.rbi.org.in/Scripts/NotificationUser.aspx?Id=12663'),
  GovRule(
      'No fee for repaying a floating-rate loan early',
      'For floating-rate loans to individuals that are not for business, given or renewed '
          'from 1 January 2026, lenders cannot charge for early repayment. Fixed-rate '
          'loans can still have a charge.',
      'prepay prepayment foreclosure close emi home penalty part payment',
      _rbi,
      'https://www.rbi.org.in/Scripts/NotificationUser.aspx?Id=12878'),
  GovRule(
      'You can back out of a digital loan',
      'Loan apps must give at least one day to return the money and pay only the cost for '
          'those days, without a penalty. A processing fee can be kept if it was shown '
          'to you first.',
      'cooling off app instant online cancel exit pay later bnpl borrow',
      _rbi,
      'https://www.rbi.org.in/Scripts/NotificationUser.aspx?Id=12848'),
  GovRule(
      'Bank deposits are insured up to ₹5 lakh',
      'The cover is for each person in each bank, and counts savings, fixed and recurring '
          'deposits and interest together.',
      'dicgc fd safe bank fails money insurance limit deposit',
      'Deposit Insurance and Credit Guarantee Corporation',
      'https://www.dicgc.org.in/guide-to-deposit-insurance'),
  GovRule(
      'Government savings rates until December 2026',
      'PPF 7.1%, Sukanya Samriddhi 8.2%, National Savings Certificate 7.7%, Senior '
          'Citizens Savings Scheme 8.2%, 5-year recurring deposit 6.7% and savings account '
          '4%, for each year. Rates are set every three months.',
      'interest post office ppf ssy nsc scss rd invest save saving scheme return',
      'National Savings Institute',
      'https://www.nsiindia.gov.in/InternalPage.aspx?Id_Pk=132',
      until: '2026-12-31'),
  GovRule(
      'No income tax up to ₹12 lakh in the new regime',
      'A rebate removes the tax for residents with total income up to ₹12 lakh a year, or '
          '₹12.75 lakh of salary after the ₹75,000 standard deduction. Income taxed at '
          'special rates, such as capital gains, is treated differently.',
      'salary slab taxes rebate deduction itr 87a earn earning',
      _pib,
      'https://www.pib.gov.in/PressReleasePage.aspx?PRID=2098406&reg=48&lang=2',
      until: '2027-03-31'),
  GovRule(
      'GST on ACs, TVs and dishwashers is 18%',
      'Air conditioners, dishwashers and TVs over 32 inches came down from 28% on 22 '
          'September 2025. The price you see in a shop normally includes GST.',
      'ac air conditioner television monitor appliance electronics tax price buy',
      _pib, _gst),
  GovRule(
      'GST on motorcycles is 18% up to 350cc',
      'Larger motorcycles have 40% GST. The on-road price also has registration and '
          'insurance.',
      'bike motorcycle scooter two wheeler vehicle tax price buy',
      _pib, _gst),
  GovRule(
      'GST on small cars is 18%',
      'Small means up to 4 metres long, with an engine up to 1200cc for petrol, CNG or LPG, '
          'or 1500cc for diesel. It was 28% before 22 September 2025.',
      'car vehicle hatchback tax price buy',
      _pib, _gst),
  GovRule(
      'No GST on your own life and health insurance',
      'Individual life and health policies have had no GST since 22 September 2025. This '
          'includes term, ULIP and endowment plans.',
      'policy premium medical term cover tax',
      _pib, _gst),
  GovRule(
      'UPI is free for you',
      'Sending money to a person is free for any amount. A 0.4% fee for some shops on '
          'payments above ₹2,000 is on hold, with no new date as of 23 December 2026. '
          'Shops are not allowed to pass it on to customers.',
      'mdr charge charges fee phonepe gpay google pay paytm merchant transfer 2000',
      _pib,
      'https://www.pib.gov.in/PressReleasePage.aspx?PRID=2310586&reg=48&lang=1'),
  GovRule(
      'Low-cost government life and accident cover',
      'PMJJBY gives ₹2 lakh life cover for ₹436 a year, if you join between 18 and 50. '
          'PMSBY gives ₹2 lakh accident cover for ₹20 a year, between 18 and 70. Both are '
          'paid from a bank or post office account.',
      'pmjjby pmsby insurance premium scheme bima suraksha jeevan jyoti death family',
      _pib,
      'https://www.pib.gov.in/PressReleasePage.aspx?PRID=2298306&reg=48&lang=2'),
  GovRule(
      'Atal Pension Yojana pays ₹1,000 to ₹5,000 a month from 60',
      'You can join from 18 until you turn 40. People who pay income tax cannot join.',
      'apy retirement retire old age scheme monthly',
      'Department of Financial Services', _dfs),
];
