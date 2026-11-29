import '../data/models.dart';
import 'strings.dart';

class SEn extends S {
  String _pl(int n, String one, String many) => '$n ${n == 1 ? one : many}';

  @override String get ok => 'OK';
  @override String get cancel => 'Cancel';
  @override String get save => 'Save';
  @override String get delete => 'Delete';
  @override String get deleted => 'Deleted';
  @override String get edit => 'Edit';
  @override String get close => 'Close';
  @override String get apply => 'Apply';
  @override String get retry => 'Retry';
  @override String get view => 'View';
  @override String get none => 'None';
  @override String get all => 'All';
  @override String get other => 'Other';
  @override String get name => 'Name';
  @override String get type => 'Type';
  @override String get total => 'Total';
  @override String get date => 'Date';
  @override String get send => 'Send';
  @override String get history => 'History';
  @override String get archive => 'Archive';
  @override String get unarchive => 'Unarchive';
  @override String get archived => 'Archived';
  @override String get areYouSure => 'Are you absolutely sure? This cannot be undone.';
  @override String get errorGeneric => 'Something went wrong.';
  @override String get invalidAmount => 'Enter a valid amount.';
  @override String get invalidDate => 'Invalid date';
  @override String get nameRequired => 'Name is required.';
  @override String get today => 'Today';
  @override String get yesterday => 'Yesterday';
  @override String get previousMonth => 'Previous month';
  @override String get nextMonth => 'Next month';
  @override String get noData => 'No data for this period';

  @override String get home => 'Home';
  @override String get transactions => 'Transactions';
  @override String get add => 'Add';
  @override String get insights => 'Insights';
  @override String get plan => 'Plan';
  @override String get more => 'More';

  @override String get tagline => 'Your money, tracked by snapping a photo.';
  @override String get signInWithGoogle => 'Continue with Google';
  @override String get signInWithApple => 'Continue with Apple';
  @override String get signInDev => 'Dev sign-in (emulator)';
  @override String get privacyNote => 'Your data is private to your account. Receipt images are processed by AI only to extract the details.';
  @override String get onboardingTitle => 'Welcome to MeFinon';
  @override String get onboardingIntro => 'A few quick settings and you are ready to track.';
  @override String get onboardingAccounts => 'Your accounts';
  @override String get onboardingAccountsHint => 'Pick where your money lives and enter today\'s balance. You can change this later.';
  @override String get onboardingNeedAccount => 'Choose at least one account.';
  @override String get defaultCashName => 'Cash';
  @override String get defaultBankName => 'Bank account';
  @override String get defaultCardName => 'Credit card';
  @override String get getStarted => 'Get started';
  @override String get language => 'Language';
  @override String get baseCurrency => 'Base currency';
  @override String get currentBalance => 'Current balance';
  @override String get amountOwed => 'Amount owed';
  @override
  String accountTypeLabel(AccountType t) => switch (t) {
        AccountType.cash => 'Cash',
        AccountType.bank => 'Bank',
        AccountType.creditCard => 'Credit card',
        AccountType.ewallet => 'E-wallet',
        AccountType.savings => 'Savings',
        AccountType.investment => 'Investment',
        AccountType.person => 'Person',
      };

  @override String get netWorth => 'Net worth';
  @override String get income => 'Income';
  @override String get spending => 'Spending';
  @override String get net => 'Net';
  @override String get budgets => 'Budgets';
  @override String get spendingByCategory => 'Spending by category';
  @override String get sixMonthTrend => 'Last 6 months';
  @override String get recentTransactions => 'Recent transactions';
  @override String get seeAll => 'See all';
  @override String get noSpendingYet => 'No spending this month yet';
  @override String get noTransactionsYet => 'No transactions yet';
  @override String get noTransactionsHint => 'Tap + to scan a receipt or quick-add an expense.';
  @override String get showAmounts => 'Show amounts';
  @override String get hideAmounts => 'Hide amounts';
  @override String get uncategorized => 'Uncategorized';
  @override String get unknownCategory => 'Unknown category';

  @override String get expense => 'Expense';
  @override String get incomeType => 'Income';
  @override String get transfer => 'Transfer';
  @override String get amount => 'Amount';
  @override String get amountHelper => 'Shorthand works: 45k, 1tr2, 2 triệu';
  @override String get account => 'Account';
  @override String get fromAccount => 'From account';
  @override String get toAccount => 'To account';
  @override String get category => 'Category';
  @override String get chooseCategory => 'Choose a category';
  @override String get merchant => 'Merchant';
  @override String get dateTime => 'Date & time';
  @override String get note => 'Note';
  @override String get tag => 'Tag';
  @override String get tags => 'Tags';
  @override String get tagsHelper => 'Separate with spaces, e.g. #trip #work';
  @override String get tax => 'Tax / VAT';
  @override String get tip => 'Tip / service';
  @override String get receipt => 'Receipt';
  @override String get checkThis => 'The AI was not sure — please check';
  @override String get search => 'Search';
  @override String get searchHint => 'Merchant, note, category, item…';
  @override String get filters => 'Filters';
  @override String get minAmount => 'Min amount';
  @override String get maxAmount => 'Max amount';
  @override String get clearAll => 'Clear all';
  @override String get noMatches => 'No matching transactions';
  @override String get noTransactionsThisMonth => 'No transactions this month';
  @override String get newTransaction => 'New transaction';
  @override String get editTransaction => 'Edit transaction';
  @override String get transactionNotFound => 'This transaction no longer exists';
  @override String get duplicate => 'Duplicate';
  @override String get duplicated => 'Copied as a new transaction dated now';
  @override String get split => 'Split';
  @override String get splitTitle => 'Split across categories';
  @override String get addPart => 'Add part';
  @override String get cannotSplitTransfer => 'Transfers cannot be split.';
  @override String get aiDetails => 'AI details';
  @override String get lineItemsMismatch => 'Items don\'t add up to the total — check the amount.';
  @override String get errorAmountRequired => 'Enter an amount greater than zero.';
  @override String get errorAccountRequired => 'Choose an account.';
  @override String get errorToAccount => 'Choose a different destination account.';
  @override String get errorFxRate => 'Enter the exchange rate.';
  @override String transferTo(String account) => 'Transfer to $account';
  @override String countTransactions(int n) => _pl(n, 'transaction', 'transactions');
  @override String selectedCount(int n) => '$n selected';
  @override String deleteTransactionsTitle(int n) => n == 1 ? 'Delete this transaction?' : 'Delete $n transactions?';
  @override String fxRateLabel(String currency, String base) => '1 $currency = ? $base';
  @override String lineItemsCount(int n) => _pl(n, 'item', 'items');
  @override String splitRemaining(String amount) => 'Remaining: $amount';
  @override String splitParts(String total) => 'Split of $total';
  @override String confidencePct(int pct) => 'Confidence $pct%';
  @override String correctedFields(String fields) => 'You corrected: $fields';
  @override
  String sourceLabel(String source) => 'Added via ${switch (source) {
        'receipt' => 'receipt scan',
        'quick_add' => 'quick add',
        'screenshot' => 'screenshot import',
        'import' => 'CSV import',
        'recurring' => 'recurring rule',
        _ => 'manual entry',
      }}';

  @override String get scanReceipt => 'Scan receipt';
  @override String get quickAdd => 'Quick add';
  @override String get takePhoto => 'Take a photo';
  @override String get receiptFromGallery => 'Receipt from gallery';
  @override String get importScreenshot => 'Import banking screenshot';
  @override String get importScreenshotHint => 'MoMo, ZaloPay, bank app history…';
  @override String get manualEntry => 'Enter manually';
  @override String get savedOffline => 'Saved. It will be processed when you\'re back online.';
  @override String get stillOffline => 'Still offline. We\'ll retry automatically.';
  @override String get reviewTitle => 'Review';
  @override String get receiptNotFound => 'Receipt not found';
  @override String get alreadySaved => 'Already saved';
  @override String get readingReceipt => 'Reading your receipt…';
  @override String get readingReceiptHint => 'Usually takes a few seconds.';
  @override String get enterManually => 'Enter the details below.';
  @override String get enterManuallyInstead => 'Enter manually instead';
  @override String get extractionFailed => 'The AI couldn\'t read this image. Enter the details below.';
  @override String get lowConfidenceHint => 'Highlighted fields need a quick check.';
  @override String get possibleDuplicate => 'Possible duplicate — tap to view';
  @override String get categoryFromRule => 'Category from your past choices for this merchant';
  @override String get nothingSelected => 'Select at least one transaction.';
  @override String get discard => 'Discard';
  @override String get discardReceiptTitle => 'Discard this capture?';
  @override String get quickAddHint => 'e.g. "cà phê 45k sáng nay"';
  @override String get voice => 'Voice';
  @override String get voiceUnavailable => 'Speech recognition is not available.';
  @override String get listening => 'Listening…';
  @override String get parse => 'Understand';
  @override List<String> get quickAddExamples => const ['coffee 45k', 'grab 32k to office', 'salary 25tr', 'groceries 350k yesterday', 'lent Nam 500k'];
  @override String pendingCaptures(int n) => '${_pl(n, 'capture', 'captures')} waiting to upload';
  @override String pendingReviews(int n) => n == 1 ? '1 capture waiting for your review' : '$n captures waiting for your review';
  @override String savedCount(int n) => 'Saved ${countTransactions(n)}';
  @override String saveSelected(int n) => 'Save $n';
  @override String transactionN(int n) => 'Transaction $n';

  @override String get accounts => 'Accounts';
  @override String get addAccount => 'Add account';
  @override String get editAccount => 'Edit account';
  @override String get accountNotFound => 'Account not found';
  @override String get liquidMoney => 'Cash, bank & wallets';
  @override String get cardDebt => 'Credit card balance';
  @override String get openingBalance => 'Opening balance';
  @override String get openingBalanceHelper => 'Balance before the first tracked transaction. Negative for debt.';
  @override String get archiveOrDelete => 'Archive / delete';
  @override String get archivedHint => 'Archived: hidden from pickers, history kept.';
  @override String get unarchived => 'Account restored';
  @override String get categories => 'Categories';
  @override String get addCategory => 'Add category';
  @override String get editCategory => 'Edit category';
  @override String get parentCategory => 'Parent category';
  @override String deleteAccountTitle(String name) => 'Delete "$name"?';

  @override String get goals => 'Goals';
  @override String get totalBudget => 'Total budgeted';
  @override String get noBudgets => 'No budgets yet';
  @override String get noBudgetsHint => 'Set a monthly limit per category. You\'ll get alerts at 80% and 100%.';
  @override String get addBudget => 'Add budget';
  @override String get editBudget => 'Edit budget';
  @override String get monthlyLimit => 'Monthly limit';
  @override String get budgetAlertsInfo => 'You\'ll get a notification when a budget reaches 80% and 100%.';
  @override String get noGoals => 'No goals yet';
  @override String get noGoalsHint => 'Save toward something: an emergency fund, a trip, a laptop.';
  @override String get addGoal => 'Add goal';
  @override String get editGoal => 'Edit goal';
  @override String get targetAmount => 'Target amount';
  @override String get savedSoFar => 'Saved so far';
  @override String get linkAccount => 'Track with an account';
  @override String get linkAccountHelper => 'Progress follows that account\'s balance';
  @override String get targetDateOptional => 'Target date (optional)';
  @override String get askWhatIf => 'Ask a what-if question';
  @override String get whatIfPrompt => 'If I save 3tr per month, when will I reach 50tr?';
  @override String perDayLeft(String amount, int days) => 'You can spend about $amount per day for the next $days days.';
  @override String suggestedBudget(String amount) => 'Use your 3-month average: $amount';
  @override String goalBy(String date) => 'Target: $date';
  @override String goalPerMonth(String amount) => 'Save $amount per month to get there';
  @override String goalLinked(String account) => 'Tracking: $account';

  @override String get askMeFinon => 'Ask MeFinon';
  @override String get askMeFinonHint => 'Questions and what-if plans about your money';
  @override String get askIntro => 'Ask anything about your spending, balances or plans. Answers use your real numbers.';
  @override String get askHint => 'Ask about your money…';
  @override String get newChat => 'New chat';
  @override String get notFinancialAdvice => 'MeFinon is not a licensed financial advisor.';
  @override
  List<String> get askSuggestions => const [
        'How much did I spend on food this month vs last month?',
        'What are my biggest expenses in the last 3 months?',
        'If I save 3tr per month, when will I reach 50tr?',
        'Can I afford a 15tr laptop by March?',
        'Will I go over budget this month?',
      ];
  @override String get noInsights => 'No insights yet';
  @override String get noInsightsHint => 'Your weekly digest arrives every Monday morning. Budget and unusual-spending alerts show up here too.';
  @override String get generateDigest => 'Generate digest now';
  @override String get digestReady => 'Your digest is ready';
  @override String get useful => 'Useful';
  @override String get notUseful => 'Not useful';

  @override String get reports => 'Reports';
  @override String get vsPreviousPeriod => 'vs previous period';
  @override String get newThisPeriod => 'new';
  @override String get noTag => 'No tag';
  @override String get noMerchant => 'No merchant';
  @override String get tagReportNote => 'A transaction with several tags counts toward each tag.';
  @override String lastMonths(int n) => n == 1 ? 'This month' : 'Last $n months';

  @override String get recurring => 'Recurring';
  @override String get addRecurring => 'Add recurring';
  @override String get editRecurring => 'Edit recurring';
  @override String get noRecurring => 'No recurring transactions';
  @override String get noRecurringHint => 'Add rent, subscriptions or salary. Subscriptions are also detected automatically.';
  @override String get recurringMonthlyTotal => 'Recurring spending per month';
  @override String get detectedSubscriptions => 'Detected — tap + to track';
  @override String get track => 'Track';
  @override String get repeats => 'Repeats';
  @override String get active => 'Active';
  @override String get autoPost => 'Auto-add';
  @override String get autoPostHint => 'Create the transaction automatically on the due date';
  @override String get merchantRules => 'Learned categories';
  @override String get noRules => 'Nothing learned yet';
  @override String get noRulesHint => 'When you pick a category for a merchant, MeFinon remembers it.';
  @override String get rulesExplainer => 'These choices override the AI\'s guess for each merchant. Delete one to let the AI decide again.';
  @override
  String cadenceLabel(Cadence c) => switch (c) {
        Cadence.weekly => 'Weekly',
        Cadence.monthly => 'Monthly',
        Cadence.yearly => 'Yearly',
      };
  @override String nextOn(String date) => 'Next: $date';
  @override String usedTimes(int n) => 'used $n×';

  @override String get importCsv => 'Import CSV';
  @override String get importCsvHint => 'Import a bank statement, another app\'s export, a spreadsheet or a MeFinon export (transfers are skipped).';
  @override String get chooseFile => 'Choose a CSV file';
  @override String get csvEmpty => 'The file has no rows.';
  @override String get csvInvalid => 'Could not read the file';
  @override String get columnMapping => 'Columns';
  @override String get amountSigned => 'Amount (negative = expense)';
  @override String get moneyOut => 'Money out (debit)';
  @override String get moneyIn => 'Money in (credit)';
  @override String get importIntoAccount => 'Default account';
  @override String get skipDuplicates => 'Skip transactions that already exist';
  @override String importPreview(int ok, int bad) => '$ok ready${bad > 0 ? ', $bad with problems (skipped)' : ''}';
  @override String importN(int n) => 'Import ${countTransactions(n)}';
  @override String importDone(int n, int skipped) => 'Imported ${countTransactions(n)}${skipped > 0 ? ', skipped $skipped duplicates' : ''}';
  @override String get money => 'Money';
  @override String get preferences => 'Preferences';
  @override String get systemDefault => 'System';
  @override String get theme => 'Theme';
  @override String get light => 'Light';
  @override String get dark => 'Dark';
  @override String get security => 'Privacy & security';
  @override String get appLock => 'App lock';
  @override String get appLockHint => 'Require fingerprint, face or PIN to open';
  @override String get hideAmountsHint => 'Mask amounts on screen';
  @override String get lockReason => 'Unlock MeFinon';
  @override String get lockUnsupported => 'This device has no screen lock set up.';
  @override String get locked => 'MeFinon is locked';
  @override String get unlock => 'Unlock';
  @override String get baseCurrencyLocked => 'All reports use this currency';
  @override String get yourData => 'Your data';
  @override String get exportAll => 'Export everything';
  @override String get exportAllHint => 'CSV + JSON + receipt images (zip)';
  @override String get exporting => 'Preparing export…';
  @override String get recalculate => 'Recalculate balances';
  @override String get recalculateHint => 'Rebuild balances and monthly totals from all transactions';
  @override String get recalculating => 'Recalculating…';
  @override String get recalculated => 'Balances and totals rebuilt';
  @override String get signOut => 'Sign out';
  @override String get signOutConfirm => 'Sign out of MeFinon?';
  @override String get deleteAll => 'Delete account & all data';
  @override String get deleteAllTitle => 'Delete everything?';
  @override String get deleteAllMessage => 'All transactions, accounts, receipts and insights will be permanently deleted. Export first if you want a copy.';
  @override String get deleting => 'Deleting…';
  @override String get about => 'About';
  @override String get aboutText => 'Personal finance tracker with AI receipt capture. AI suggestions are always reviewed by you before saving.';
  @override String get debts => 'Debts';
  @override String get debtsHint => 'Money you lent or borrowed';
  @override String get owedToMe => 'Owed to you';
  @override String get iOwe => 'You owe';
  @override String get addPerson => 'Add person';
  @override String get editPerson => 'Edit person';
  @override String get owesYou => 'owes you';
  @override String get youOwe => 'you owe';
  @override String get settled => 'Settled';
  @override String get iGave => 'I gave money';
  @override String get iGaveHint => 'Lend, or pay back what you owe';
  @override String get iReceived => 'I got money';
  @override String get iReceivedHint => 'Borrow, or get paid back';
  @override String get settleUp => 'Settle up';
  @override String get dueDate => 'Due date';
  @override String get noDueDate => 'No due date';
  @override String get overdue => 'Overdue';
  @override String dueOn(String date) => 'Due $date';
  @override String get existingDebt => 'Already owed (optional)';
  @override String get theyOweMe => 'They owe me';
  @override String get iOweThem => 'I owe them';
  @override String get myAccount => 'My account';
  @override String get noDebts => 'No debts yet';
  @override String get noDebtsHint => 'Track money you lend or borrow. Quick add understands "lent Nam 500k".';
  @override String newPersonWillBeAdded(String name) => '"$name" will be added to Debts.';
  @override String get debtsNet => 'Debts (net)';
  @override String get debtHistory => 'History';
  @override String get settledPeople => 'Settled';
}
