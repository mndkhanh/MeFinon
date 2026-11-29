import '../data/models.dart';
import 'strings.dart';

class SVi extends S {
  @override String get ok => 'OK';
  @override String get cancel => 'Hủy';
  @override String get save => 'Lưu';
  @override String get delete => 'Xóa';
  @override String get deleted => 'Đã xóa';
  @override String get edit => 'Sửa';
  @override String get close => 'Đóng';
  @override String get apply => 'Áp dụng';
  @override String get retry => 'Thử lại';
  @override String get view => 'Xem';
  @override String get none => 'Không';
  @override String get all => 'Tất cả';
  @override String get other => 'Khác';
  @override String get name => 'Tên';
  @override String get type => 'Loại';
  @override String get total => 'Tổng';
  @override String get date => 'Ngày';
  @override String get send => 'Gửi';
  @override String get history => 'Lịch sử';
  @override String get archive => 'Lưu trữ';
  @override String get unarchive => 'Bỏ lưu trữ';
  @override String get archived => 'Đã lưu trữ';
  @override String get areYouSure => 'Bạn chắc chắn chứ? Không thể hoàn tác.';
  @override String get errorGeneric => 'Đã có lỗi xảy ra.';
  @override String get invalidAmount => 'Nhập số tiền hợp lệ.';
  @override String get invalidDate => 'Ngày không hợp lệ';
  @override String get nameRequired => 'Cần nhập tên.';
  @override String get today => 'Hôm nay';
  @override String get yesterday => 'Hôm qua';
  @override String get previousMonth => 'Tháng trước';
  @override String get nextMonth => 'Tháng sau';
  @override String get noData => 'Không có dữ liệu trong khoảng này';

  @override String get home => 'Tổng quan';
  @override String get transactions => 'Giao dịch';
  @override String get add => 'Thêm';
  @override String get insights => 'Phân tích';
  @override String get plan => 'Kế hoạch';
  @override String get more => 'Thêm nữa';

  @override String get tagline => 'Quản lý tiền bạc chỉ bằng một tấm ảnh hóa đơn.';
  @override String get signInWithGoogle => 'Tiếp tục với Google';
  @override String get signInWithApple => 'Tiếp tục với Apple';
  @override String get signInDev => 'Đăng nhập dev (emulator)';
  @override String get privacyNote => 'Dữ liệu chỉ thuộc về tài khoản của bạn. Ảnh hóa đơn chỉ được AI dùng để đọc thông tin.';
  @override String get onboardingTitle => 'Chào mừng đến MeFinon';
  @override String get onboardingIntro => 'Vài thiết lập nhanh là bạn có thể bắt đầu.';
  @override String get onboardingAccounts => 'Tài khoản của bạn';
  @override String get onboardingAccountsHint => 'Chọn nơi bạn giữ tiền và nhập số dư hiện tại. Có thể đổi sau.';
  @override String get onboardingNeedAccount => 'Chọn ít nhất một tài khoản.';
  @override String get defaultCashName => 'Tiền mặt';
  @override String get defaultBankName => 'Tài khoản ngân hàng';
  @override String get defaultCardName => 'Thẻ tín dụng';
  @override String get getStarted => 'Bắt đầu';
  @override String get language => 'Ngôn ngữ';
  @override String get baseCurrency => 'Tiền tệ chính';
  @override String get currentBalance => 'Số dư hiện tại';
  @override String get amountOwed => 'Dư nợ';
  @override
  String accountTypeLabel(AccountType t) => switch (t) {
        AccountType.cash => 'Tiền mặt',
        AccountType.bank => 'Ngân hàng',
        AccountType.creditCard => 'Thẻ tín dụng',
        AccountType.ewallet => 'Ví điện tử',
        AccountType.savings => 'Tiết kiệm',
        AccountType.investment => 'Đầu tư',
      };

  @override String get netWorth => 'Tài sản ròng';
  @override String get income => 'Thu nhập';
  @override String get spending => 'Chi tiêu';
  @override String get net => 'Chênh lệch';
  @override String get budgets => 'Ngân sách';
  @override String get spendingByCategory => 'Chi tiêu theo danh mục';
  @override String get sixMonthTrend => '6 tháng gần nhất';
  @override String get recentTransactions => 'Giao dịch gần đây';
  @override String get seeAll => 'Xem tất cả';
  @override String get noSpendingYet => 'Tháng này chưa có chi tiêu';
  @override String get noTransactionsYet => 'Chưa có giao dịch';
  @override String get noTransactionsHint => 'Nhấn + để quét hóa đơn hoặc thêm nhanh một khoản chi.';
  @override String get showAmounts => 'Hiện số tiền';
  @override String get hideAmounts => 'Ẩn số tiền';
  @override String get uncategorized => 'Chưa phân loại';
  @override String get unknownCategory => 'Danh mục không rõ';

  @override String get expense => 'Chi';
  @override String get incomeType => 'Thu';
  @override String get transfer => 'Chuyển khoản';
  @override String get amount => 'Số tiền';
  @override String get amountHelper => 'Viết tắt được: 45k, 1tr2, 2 triệu';
  @override String get account => 'Tài khoản';
  @override String get fromAccount => 'Từ tài khoản';
  @override String get toAccount => 'Đến tài khoản';
  @override String get category => 'Danh mục';
  @override String get chooseCategory => 'Chọn danh mục';
  @override String get merchant => 'Nơi chi tiêu';
  @override String get dateTime => 'Ngày giờ';
  @override String get note => 'Ghi chú';
  @override String get tag => 'Thẻ';
  @override String get tags => 'Thẻ';
  @override String get tagsHelper => 'Cách nhau bằng dấu cách, ví dụ #dulich #congviec';
  @override String get tax => 'Thuế / VAT';
  @override String get tip => 'Phí dịch vụ / tip';
  @override String get receipt => 'Hóa đơn';
  @override String get checkThis => 'AI chưa chắc chắn — vui lòng kiểm tra';
  @override String get search => 'Tìm kiếm';
  @override String get searchHint => 'Nơi chi, ghi chú, danh mục, món…';
  @override String get filters => 'Bộ lọc';
  @override String get minAmount => 'Từ số tiền';
  @override String get maxAmount => 'Đến số tiền';
  @override String get clearAll => 'Xóa lọc';
  @override String get noMatches => 'Không có giao dịch phù hợp';
  @override String get noTransactionsThisMonth => 'Tháng này chưa có giao dịch';
  @override String get newTransaction => 'Giao dịch mới';
  @override String get editTransaction => 'Sửa giao dịch';
  @override String get transactionNotFound => 'Giao dịch này không còn tồn tại';
  @override String get duplicate => 'Nhân bản';
  @override String get duplicated => 'Đã sao chép thành giao dịch mới vào thời điểm hiện tại';
  @override String get split => 'Chia';
  @override String get splitTitle => 'Chia cho nhiều danh mục';
  @override String get addPart => 'Thêm phần';
  @override String get cannotSplitTransfer => 'Không thể chia giao dịch chuyển khoản.';
  @override String get aiDetails => 'Thông tin AI';
  @override String get lineItemsMismatch => 'Tổng các món không khớp tổng tiền — hãy kiểm tra số tiền.';
  @override String get errorAmountRequired => 'Nhập số tiền lớn hơn 0.';
  @override String get errorAccountRequired => 'Chọn tài khoản.';
  @override String get errorToAccount => 'Chọn tài khoản đích khác.';
  @override String get errorFxRate => 'Nhập tỷ giá.';
  @override String transferTo(String account) => 'Chuyển sang $account';
  @override String countTransactions(int n) => '$n giao dịch';
  @override String selectedCount(int n) => 'Đã chọn $n';
  @override String deleteTransactionsTitle(int n) => n == 1 ? 'Xóa giao dịch này?' : 'Xóa $n giao dịch?';
  @override String fxRateLabel(String currency, String base) => '1 $currency = ? $base';
  @override String lineItemsCount(int n) => '$n món';
  @override String splitRemaining(String amount) => 'Còn lại: $amount';
  @override String splitParts(String total) => 'Chia từ $total';
  @override String confidencePct(int pct) => 'Độ tin cậy $pct%';
  @override String correctedFields(String fields) => 'Bạn đã sửa: $fields';
  @override
  String sourceLabel(String source) => 'Thêm bằng ${switch (source) {
        'receipt' => 'quét hóa đơn',
        'quick_add' => 'thêm nhanh',
        'screenshot' => 'ảnh chụp màn hình',
        'import' => 'nhập CSV',
        'recurring' => 'giao dịch định kỳ',
        _ => 'nhập tay',
      }}';

  @override String get scanReceipt => 'Quét hóa đơn';
  @override String get quickAdd => 'Thêm nhanh';
  @override String get takePhoto => 'Chụp ảnh';
  @override String get receiptFromGallery => 'Hóa đơn từ thư viện ảnh';
  @override String get importScreenshot => 'Nhập ảnh chụp app ngân hàng';
  @override String get importScreenshotHint => 'Lịch sử MoMo, ZaloPay, app ngân hàng…';
  @override String get manualEntry => 'Nhập tay';
  @override String get savedOffline => 'Đã lưu. Sẽ xử lý khi có mạng trở lại.';
  @override String get stillOffline => 'Vẫn chưa có mạng. Ứng dụng sẽ tự thử lại.';
  @override String get reviewTitle => 'Kiểm tra';
  @override String get receiptNotFound => 'Không tìm thấy hóa đơn';
  @override String get alreadySaved => 'Đã lưu rồi';
  @override String get readingReceipt => 'Đang đọc hóa đơn…';
  @override String get readingReceiptHint => 'Thường mất vài giây.';
  @override String get enterManually => 'Nhập thông tin bên dưới.';
  @override String get enterManuallyInstead => 'Nhập tay thay thế';
  @override String get extractionFailed => 'AI không đọc được ảnh này. Hãy nhập thông tin bên dưới.';
  @override String get lowConfidenceHint => 'Các ô được đánh dấu cần kiểm tra nhanh.';
  @override String get possibleDuplicate => 'Có thể bị trùng — nhấn để xem';
  @override String get categoryFromRule => 'Danh mục theo lựa chọn trước đây của bạn cho nơi này';
  @override String get nothingSelected => 'Chọn ít nhất một giao dịch.';
  @override String get discard => 'Bỏ';
  @override String get discardReceiptTitle => 'Bỏ ảnh đã chụp này?';
  @override String get quickAddHint => 'Ví dụ: "cà phê 45k sáng nay"';
  @override String get voice => 'Giọng nói';
  @override String get voiceUnavailable => 'Thiết bị không hỗ trợ nhận dạng giọng nói.';
  @override String get listening => 'Đang nghe…';
  @override String get parse => 'Phân tích';
  @override List<String> get quickAddExamples => const ['cà phê 45k', 'grab 32k đi làm', 'lương 25tr', 'đi chợ 350k hôm qua'];
  @override String pendingCaptures(int n) => '$n ảnh đang chờ tải lên';
  @override String pendingReviews(int n) => '$n ảnh đang chờ bạn kiểm tra';
  @override String savedCount(int n) => 'Đã lưu $n giao dịch';
  @override String saveSelected(int n) => 'Lưu $n';
  @override String transactionN(int n) => 'Giao dịch $n';

  @override String get accounts => 'Tài khoản';
  @override String get addAccount => 'Thêm tài khoản';
  @override String get editAccount => 'Sửa tài khoản';
  @override String get accountNotFound => 'Không tìm thấy tài khoản';
  @override String get liquidMoney => 'Tiền mặt, ngân hàng & ví';
  @override String get cardDebt => 'Dư nợ thẻ tín dụng';
  @override String get openingBalance => 'Số dư ban đầu';
  @override String get openingBalanceHelper => 'Số dư trước giao dịch đầu tiên được ghi. Số âm nếu là nợ.';
  @override String get archiveOrDelete => 'Lưu trữ / xóa';
  @override String get archivedHint => 'Đã lưu trữ: ẩn khỏi danh sách chọn, vẫn giữ lịch sử.';
  @override String get unarchived => 'Đã khôi phục tài khoản';
  @override String get categories => 'Danh mục';
  @override String get addCategory => 'Thêm danh mục';
  @override String get editCategory => 'Sửa danh mục';
  @override String get parentCategory => 'Danh mục cha';
  @override String deleteAccountTitle(String name) => 'Xóa "$name"?';

  @override String get goals => 'Mục tiêu';
  @override String get totalBudget => 'Tổng ngân sách';
  @override String get noBudgets => 'Chưa có ngân sách';
  @override String get noBudgetsHint => 'Đặt hạn mức hằng tháng cho từng danh mục. Bạn sẽ được nhắc khi đạt 80% và 100%.';
  @override String get addBudget => 'Thêm ngân sách';
  @override String get editBudget => 'Sửa ngân sách';
  @override String get monthlyLimit => 'Hạn mức mỗi tháng';
  @override String get budgetAlertsInfo => 'Bạn sẽ nhận thông báo khi ngân sách đạt 80% và 100%.';
  @override String get noGoals => 'Chưa có mục tiêu';
  @override String get noGoalsHint => 'Tiết kiệm cho quỹ khẩn cấp, chuyến du lịch hay chiếc laptop mới.';
  @override String get addGoal => 'Thêm mục tiêu';
  @override String get editGoal => 'Sửa mục tiêu';
  @override String get targetAmount => 'Số tiền mục tiêu';
  @override String get savedSoFar => 'Đã tiết kiệm';
  @override String get linkAccount => 'Theo dõi bằng tài khoản';
  @override String get linkAccountHelper => 'Tiến độ theo số dư của tài khoản đó';
  @override String get targetDateOptional => 'Ngày đạt mục tiêu (tùy chọn)';
  @override String get askWhatIf => 'Hỏi "nếu… thì…"';
  @override String get whatIfPrompt => 'Nếu mỗi tháng tôi tiết kiệm 3tr thì khi nào đạt 50tr?';
  @override String perDayLeft(String amount, int days) => 'Bạn có thể chi khoảng $amount mỗi ngày trong $days ngày tới.';
  @override String suggestedBudget(String amount) => 'Dùng trung bình 3 tháng: $amount';
  @override String goalBy(String date) => 'Hạn: $date';
  @override String goalPerMonth(String amount) => 'Cần tiết kiệm $amount mỗi tháng';
  @override String goalLinked(String account) => 'Theo dõi: $account';

  @override String get askMeFinon => 'Hỏi MeFinon';
  @override String get askMeFinonHint => 'Hỏi đáp và lập kế hoạch tài chính';
  @override String get askIntro => 'Hỏi bất cứ điều gì về chi tiêu, số dư hay kế hoạch. Câu trả lời dùng số liệu thật của bạn.';
  @override String get askHint => 'Hỏi về tài chính của bạn…';
  @override String get newChat => 'Cuộc trò chuyện mới';
  @override String get notFinancialAdvice => 'MeFinon không phải chuyên gia tư vấn tài chính được cấp phép.';
  @override
  List<String> get askSuggestions => const [
        'Tháng này tôi chi cho ăn uống bao nhiêu so với tháng trước?',
        '3 tháng qua tôi chi nhiều nhất vào đâu?',
        'Nếu mỗi tháng tiết kiệm 3tr thì khi nào đạt 50tr?',
        'Tôi có đủ tiền mua laptop 15tr vào tháng 3 không?',
        'Tháng này tôi có vượt ngân sách không?',
      ];
  @override String get noInsights => 'Chưa có phân tích';
  @override String get noInsightsHint => 'Bản tóm tắt tuần đến vào mỗi sáng thứ Hai. Cảnh báo ngân sách và chi tiêu bất thường cũng hiện ở đây.';
  @override String get generateDigest => 'Tạo bản tóm tắt ngay';
  @override String get digestReady => 'Bản tóm tắt đã sẵn sàng';
  @override String get useful => 'Hữu ích';
  @override String get notUseful => 'Không hữu ích';

  @override String get reports => 'Báo cáo';
  @override String get vsPreviousPeriod => 'so với kỳ trước';
  @override String get newThisPeriod => 'mới';
  @override String get noTag => 'Không có thẻ';
  @override String get noMerchant => 'Không rõ nơi chi';
  @override String get tagReportNote => 'Giao dịch có nhiều thẻ được tính cho từng thẻ.';
  @override String lastMonths(int n) => n == 1 ? 'Tháng này' : '$n tháng gần nhất';

  @override String get recurring => 'Định kỳ';
  @override String get addRecurring => 'Thêm khoản định kỳ';
  @override String get editRecurring => 'Sửa khoản định kỳ';
  @override String get noRecurring => 'Chưa có khoản định kỳ';
  @override String get noRecurringHint => 'Thêm tiền nhà, gói đăng ký hay lương. Các gói đăng ký cũng được tự phát hiện.';
  @override String get recurringMonthlyTotal => 'Chi định kỳ mỗi tháng';
  @override String get detectedSubscriptions => 'Phát hiện được — nhấn + để theo dõi';
  @override String get track => 'Theo dõi';
  @override String get repeats => 'Lặp lại';
  @override String get active => 'Đang bật';
  @override String get autoPost => 'Tự động thêm';
  @override String get autoPostHint => 'Tự tạo giao dịch vào ngày đến hạn';
  @override String get merchantRules => 'Danh mục đã học';
  @override String get noRules => 'Chưa học được gì';
  @override String get noRulesHint => 'Khi bạn chọn danh mục cho một nơi chi tiêu, MeFinon sẽ ghi nhớ.';
  @override String get rulesExplainer => 'Các lựa chọn này được ưu tiên hơn dự đoán của AI. Xóa để AI tự quyết lại.';
  @override
  String cadenceLabel(Cadence c) => switch (c) {
        Cadence.weekly => 'Hằng tuần',
        Cadence.monthly => 'Hằng tháng',
        Cadence.yearly => 'Hằng năm',
      };
  @override String nextOn(String date) => 'Lần tới: $date';
  @override String usedTimes(int n) => 'dùng $n lần';

  @override String get importCsv => 'Nhập CSV';
  @override String get importCsvHint => 'Nhập sao kê ngân hàng, dữ liệu từ app khác, bảng tính hoặc file xuất từ MeFinon (bỏ qua chuyển khoản).';
  @override String get chooseFile => 'Chọn file CSV';
  @override String get csvEmpty => 'File không có dòng nào.';
  @override String get csvInvalid => 'Không đọc được file';
  @override String get columnMapping => 'Cột dữ liệu';
  @override String get amountSigned => 'Số tiền (âm = chi)';
  @override String get moneyOut => 'Tiền ra (ghi nợ)';
  @override String get moneyIn => 'Tiền vào (ghi có)';
  @override String get importIntoAccount => 'Tài khoản mặc định';
  @override String get skipDuplicates => 'Bỏ qua giao dịch đã có';
  @override String importPreview(int ok, int bad) => '$ok dòng hợp lệ${bad > 0 ? ', $bad dòng lỗi (bỏ qua)' : ''}';
  @override String importN(int n) => 'Nhập $n giao dịch';
  @override String importDone(int n, int skipped) => 'Đã nhập $n giao dịch${skipped > 0 ? ', bỏ qua $skipped trùng lặp' : ''}';
  @override String get money => 'Tiền bạc';
  @override String get preferences => 'Tùy chọn';
  @override String get systemDefault => 'Theo hệ thống';
  @override String get theme => 'Giao diện';
  @override String get light => 'Sáng';
  @override String get dark => 'Tối';
  @override String get security => 'Riêng tư & bảo mật';
  @override String get appLock => 'Khóa ứng dụng';
  @override String get appLockHint => 'Yêu cầu vân tay, khuôn mặt hoặc mã PIN khi mở';
  @override String get hideAmountsHint => 'Che số tiền trên màn hình';
  @override String get lockReason => 'Mở khóa MeFinon';
  @override String get lockUnsupported => 'Thiết bị chưa cài khóa màn hình.';
  @override String get locked => 'MeFinon đang khóa';
  @override String get unlock => 'Mở khóa';
  @override String get baseCurrencyLocked => 'Mọi báo cáo dùng tiền tệ này';
  @override String get yourData => 'Dữ liệu của bạn';
  @override String get exportAll => 'Xuất toàn bộ dữ liệu';
  @override String get exportAllHint => 'CSV + JSON + ảnh hóa đơn (zip)';
  @override String get exporting => 'Đang chuẩn bị file xuất…';
  @override String get recalculate => 'Tính lại số dư';
  @override String get recalculateHint => 'Tính lại số dư và tổng hằng tháng từ mọi giao dịch';
  @override String get recalculating => 'Đang tính lại…';
  @override String get recalculated => 'Đã tính lại số dư và tổng';
  @override String get signOut => 'Đăng xuất';
  @override String get signOutConfirm => 'Đăng xuất khỏi MeFinon?';
  @override String get deleteAll => 'Xóa tài khoản & toàn bộ dữ liệu';
  @override String get deleteAllTitle => 'Xóa tất cả?';
  @override String get deleteAllMessage => 'Toàn bộ giao dịch, tài khoản, hóa đơn và phân tích sẽ bị xóa vĩnh viễn. Hãy xuất dữ liệu trước nếu muốn giữ bản sao.';
  @override String get deleting => 'Đang xóa…';
  @override String get about => 'Giới thiệu';
  @override String get aboutText => 'Ứng dụng quản lý tài chính cá nhân với AI đọc hóa đơn. Mọi gợi ý của AI đều được bạn kiểm tra trước khi lưu.';
}
