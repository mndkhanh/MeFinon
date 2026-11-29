import 'package:flutter/widgets.dart';

import '../data/models.dart';
import 'strings_en.dart';
import 'strings_vi.dart';

/// UI strings. Every language must implement every member, so a missing translation is a
/// compile error rather than a runtime surprise.
abstract class S {
  static S of(BuildContext context) => Localizations.of<S>(context, S) ?? SEn();

  static const supportedLocales = [Locale('vi'), Locale('en')];
  static const LocalizationsDelegate<S> delegate = _Delegate();

  // General
  String get ok;
  String get cancel;
  String get save;
  String get delete;
  String get deleted;
  String get edit;
  String get close;
  String get apply;
  String get retry;
  String get view;
  String get none;
  String get all;
  String get other;
  String get name;
  String get type;
  String get total;
  String get date;
  String get send;
  String get history;
  String get archive;
  String get unarchive;
  String get archived;
  String get areYouSure;
  String get errorGeneric;
  String get invalidAmount;
  String get invalidDate;
  String get nameRequired;
  String get today;
  String get yesterday;
  String get previousMonth;
  String get nextMonth;
  String get noData;

  // Navigation
  String get home;
  String get transactions;
  String get add;
  String get insights;
  String get plan;
  String get more;

  // Auth & onboarding
  String get tagline;
  String get signInWithGoogle;
  String get signInWithApple;
  String get signInDev;
  String get privacyNote;
  String get onboardingTitle;
  String get onboardingIntro;
  String get onboardingAccounts;
  String get onboardingAccountsHint;
  String get onboardingNeedAccount;
  String get defaultCashName;
  String get defaultBankName;
  String get defaultCardName;
  String get getStarted;
  String get language;
  String get baseCurrency;
  String get currentBalance;
  String get amountOwed;
  String accountTypeLabel(AccountType t);

  // Dashboard
  String get netWorth;
  String get income;
  String get spending;
  String get net;
  String get budgets;
  String get spendingByCategory;
  String get sixMonthTrend;
  String get recentTransactions;
  String get seeAll;
  String get noSpendingYet;
  String get noTransactionsYet;
  String get noTransactionsHint;
  String get showAmounts;
  String get hideAmounts;
  String get uncategorized;
  String get unknownCategory;

  // Transactions
  String get expense;
  String get incomeType;
  String get transfer;
  String get amount;
  String get amountHelper;
  String get account;
  String get fromAccount;
  String get toAccount;
  String get category;
  String get chooseCategory;
  String get merchant;
  String get dateTime;
  String get note;
  String get tag;
  String get tags;
  String get tagsHelper;
  String get tax;
  String get tip;
  String get receipt;
  String get checkThis;
  String get search;
  String get searchHint;
  String get filters;
  String get minAmount;
  String get maxAmount;
  String get clearAll;
  String get noMatches;
  String get noTransactionsThisMonth;
  String get newTransaction;
  String get editTransaction;
  String get transactionNotFound;
  String get duplicate;
  String get duplicated;
  String get split;
  String get splitTitle;
  String get addPart;
  String get cannotSplitTransfer;
  String get aiDetails;
  String get lineItemsMismatch;
  String get errorAmountRequired;
  String get errorAccountRequired;
  String get errorToAccount;
  String get errorFxRate;
  String transferTo(String account);
  String countTransactions(int n);
  String selectedCount(int n);
  String deleteTransactionsTitle(int n);
  String fxRateLabel(String currency, String base);
  String lineItemsCount(int n);
  String splitRemaining(String amount);
  String splitParts(String total);
  String confidencePct(int pct);
  String correctedFields(String fields);
  String sourceLabel(String source);

  // Capture & review
  String get scanReceipt;
  String get quickAdd;
  String get takePhoto;
  String get receiptFromGallery;
  String get importScreenshot;
  String get importScreenshotHint;
  String get manualEntry;
  String get savedOffline;
  String get stillOffline;
  String get reviewTitle;
  String get receiptNotFound;
  String get alreadySaved;
  String get readingReceipt;
  String get readingReceiptHint;
  String get enterManually;
  String get enterManuallyInstead;
  String get extractionFailed;
  String get lowConfidenceHint;
  String get possibleDuplicate;
  String get categoryFromRule;
  String get nothingSelected;
  String get discard;
  String get discardReceiptTitle;
  String get quickAddHint;
  String get voice;
  String get voiceUnavailable;
  String get listening;
  String get parse;
  List<String> get quickAddExamples;
  String pendingCaptures(int n);
  String pendingReviews(int n);
  String savedCount(int n);
  String saveSelected(int n);
  String transactionN(int n);

  // Accounts & categories
  String get accounts;
  String get addAccount;
  String get editAccount;
  String get accountNotFound;
  String get liquidMoney;
  String get cardDebt;
  String get openingBalance;
  String get openingBalanceHelper;
  String get archiveOrDelete;
  String get archivedHint;
  String get unarchived;
  String get categories;
  String get addCategory;
  String get editCategory;
  String get parentCategory;
  String deleteAccountTitle(String name);

  // Plan
  String get goals;
  String get totalBudget;
  String get noBudgets;
  String get noBudgetsHint;
  String get addBudget;
  String get editBudget;
  String get monthlyLimit;
  String get budgetAlertsInfo;
  String get noGoals;
  String get noGoalsHint;
  String get addGoal;
  String get editGoal;
  String get targetAmount;
  String get savedSoFar;
  String get linkAccount;
  String get linkAccountHelper;
  String get targetDateOptional;
  String get askWhatIf;
  String get whatIfPrompt;
  String perDayLeft(String amount, int days);
  String suggestedBudget(String amount);
  String goalBy(String date);
  String goalPerMonth(String amount);
  String goalLinked(String account);

  // Insights & Ask
  String get askMeFinon;
  String get askMeFinonHint;
  String get askIntro;
  String get askHint;
  String get newChat;
  String get notFinancialAdvice;
  List<String> get askSuggestions;
  String get noInsights;
  String get noInsightsHint;
  String get generateDigest;
  String get digestReady;
  String get useful;
  String get notUseful;

  // Reports
  String get reports;
  String get vsPreviousPeriod;
  String get newThisPeriod;
  String get noTag;
  String get noMerchant;
  String get tagReportNote;
  String lastMonths(int n);

  // Recurring & rules
  String get recurring;
  String get addRecurring;
  String get editRecurring;
  String get noRecurring;
  String get noRecurringHint;
  String get recurringMonthlyTotal;
  String get detectedSubscriptions;
  String get track;
  String get repeats;
  String get active;
  String get autoPost;
  String get autoPostHint;
  String get merchantRules;
  String get noRules;
  String get noRulesHint;
  String get rulesExplainer;
  String cadenceLabel(Cadence c);
  String nextOn(String date);
  String usedTimes(int n);

  // Import / export / settings
  String get importCsv;
  String get importCsvHint;
  String get chooseFile;
  String get csvEmpty;
  String get csvInvalid;
  String get columnMapping;
  String get amountSigned;
  String get moneyOut;
  String get moneyIn;
  String get importIntoAccount;
  String get skipDuplicates;
  String importPreview(int ok, int bad);
  String importN(int n);
  String importDone(int n, int skipped);
  String get money;
  String get preferences;
  String get systemDefault;
  String get theme;
  String get light;
  String get dark;
  String get security;
  String get appLock;
  String get appLockHint;
  String get hideAmountsHint;
  String get lockReason;
  String get lockUnsupported;
  String get locked;
  String get unlock;
  String get baseCurrencyLocked;
  String get yourData;
  String get exportAll;
  String get exportAllHint;
  String get exporting;
  String get recalculate;
  String get recalculateHint;
  String get recalculating;
  String get recalculated;
  String get signOut;
  String get signOutConfirm;
  String get deleteAll;
  String get deleteAllTitle;
  String get deleteAllMessage;
  String get deleting;
  String get about;
  String get aboutText;

  // Debts
  String get debts;
  String get debtsHint;
  String get owedToMe;
  String get iOwe;
  String get addPerson;
  String get editPerson;
  String get owesYou;
  String get youOwe;
  String get settled;
  String get iGave;
  String get iGaveHint;
  String get iReceived;
  String get iReceivedHint;
  String get settleUp;
  String get dueDate;
  String get noDueDate;
  String get overdue;
  String dueOn(String date);
  String get existingDebt;
  String get theyOweMe;
  String get iOweThem;
  String get myAccount;
  String get noDebts;
  String get noDebtsHint;
  String newPersonWillBeAdded(String name);
  String get debtsNet;
  String get debtHistory;
  String get settledPeople;
}

class _Delegate extends LocalizationsDelegate<S> {
  const _Delegate();

  @override
  bool isSupported(Locale locale) => ['vi', 'en'].contains(locale.languageCode);

  @override
  Future<S> load(Locale locale) async => locale.languageCode == 'vi' ? SVi() : SEn();

  @override
  bool shouldReload(_Delegate old) => false;
}
