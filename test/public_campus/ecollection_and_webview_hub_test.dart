import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/features/public_campus/campus_webview_hub_page.dart';
import 'package:thudo/features/public_campus/ecollection_page.dart';
import 'package:thukit/public_campus.dart';
import 'package:thukit/webview.dart';

class _FakeEcollectionDataSource implements EcollectionDataSource {
  _FakeEcollectionDataSource({
    this.failJournals = false,
    this.failJournalSubjects = false,
    this.failDatabaseTypes = false,
  });

  final bool failJournals;
  bool failJournalSubjects;
  bool failDatabaseTypes;

  String? lastJournalKeyword;
  String? lastJournalSubjectId;
  String? lastJournalLetter;

  String? lastDatabaseLetter;
  String? lastDatabaseKeyword;
  String? lastDatabaseTypeId;
  String? lastViewedMmsid;

  @override
  Future<List<EcollectionSubject>> journalSubjects() async {
    if (failJournalSubjects) {
      throw StateError('simulated subjects error');
    }
    return const [
      EcollectionSubject(id: 'sub-cs', name: '计算机科学', count: 42),
      EcollectionSubject(id: 'sub-phy', name: '物理学', count: 18),
    ];
  }

  @override
  Future<EcollectionJournalPage> listJournals({
    String? keyword,
    String? subjectId,
    String? letter,
    int pageNum = 1,
    int pageSize = 20,
  }) async {
    lastJournalKeyword = keyword;
    lastJournalSubjectId = subjectId;
    lastJournalLetter = letter;
    if (failJournals) {
      throw StateError('simulated journal error');
    }
    const all = <EcollectionJournalItem>[
      EcollectionJournalItem(
        id: 'j-1',
        title: 'Nature',
        issn: '0028-0836',
        publisher: 'Springer Nature',
        subject: '物理学',
        language: '外文',
        url: 'https://www.nature.com/',
        coverage: '1869-至今',
        openAccess: false,
      ),
      EcollectionJournalItem(
        id: 'j-2',
        title: 'ACM Transactions on Computer Systems',
        issn: '0734-2071',
        publisher: 'ACM',
        subject: '计算机科学',
        language: '外文',
        url: 'https://dl.acm.org/journal/tocs',
        openAccess: true,
      ),
    ];
    final filtered = all
        .where((item) {
          if (keyword != null &&
              !item.title.toLowerCase().contains(keyword.toLowerCase())) {
            return false;
          }
          if (subjectId == 'sub-cs' && item.subject != '计算机科学') {
            return false;
          }
          if (letter != null && !item.title.toUpperCase().startsWith(letter)) {
            return false;
          }
          return true;
        })
        .toList(growable: false);
    return EcollectionJournalPage(
      pageNum: pageNum,
      pageSize: pageSize,
      total: filtered.length,
      items: filtered,
    );
  }

  @override
  Future<List<EcollectionDatabaseType>> databaseTypes() async {
    if (failDatabaseTypes) {
      throw StateError('simulated database types error');
    }
    return const [
      EcollectionDatabaseType(id: 'type-ft', name: '全文数据库', count: 120),
      EcollectionDatabaseType(id: 'type-abs', name: '文摘索引', count: 35),
    ];
  }

  @override
  Future<EcollectionDatabasePage> selectDatabasesByLetter({
    String? letter,
    String? keyword,
    String? subjectId,
    String? databaseTypeId,
    int pageNum = 1,
    int pageSize = 20,
  }) async {
    lastDatabaseLetter = letter;
    lastDatabaseKeyword = keyword;
    lastDatabaseTypeId = databaseTypeId;
    const all = <EcollectionDatabaseSummary>[
      EcollectionDatabaseSummary(
        mmsid: 'mms-ieee',
        title: 'IEEE Xplore',
        titleEn: 'IEEE/IET Electronic Library',
        databaseType: '全文数据库',
        subject: '计算机科学',
        language: '外文',
        accessUrl: 'https://ieeexplore.ieee.org/',
        brief: '提供 IEEE 与 IET 出版的期刊、会议录及标准全文。',
        letter: 'I',
      ),
      EcollectionDatabaseSummary(
        mmsid: 'mms-cnki',
        title: 'CNKI 中国知网',
        titleEn: 'China National Knowledge Infrastructure',
        databaseType: '全文数据库',
        subject: '综合',
        language: '中文',
        accessUrl: 'https://www.cnki.net/',
        brief: '中文学术期刊、博硕士学位论文与会议论文全文库。',
        letter: 'C',
      ),
    ];
    final filtered = all
        .where((db) {
          if (letter != null && db.letter != letter) {
            return false;
          }
          if (keyword != null &&
              !db.title.toLowerCase().contains(keyword.toLowerCase())) {
            return false;
          }
          return true;
        })
        .toList(growable: false);
    return EcollectionDatabasePage(
      pageNum: pageNum,
      pageSize: pageSize,
      total: filtered.length,
      items: filtered,
    );
  }

  @override
  Future<EcollectionDatabaseDetail> viewDatabaseDesc(String mmsid) async {
    lastViewedMmsid = mmsid;
    return EcollectionDatabaseDetail(
      mmsid: mmsid,
      title: 'IEEE Xplore',
      titleEn: 'IEEE/IET Electronic Library',
      description: '清华大学图书馆订购的 IEEE 电子全文数据库，收录电气电子与计算机领域核心文献。',
      accessUrl: 'https://ieeexplore.ieee.org/',
      offCampusUrl: 'https://webvpn.tsinghua.edu.cn/ieee',
      databaseType: '全文数据库',
      subjects: const ['计算机科学', '电子工程'],
      coverage: '1988-至今',
      language: '外文',
      provider: 'IEEE',
      usageGuide: '校园网内可直接访问，校外请通过 WebVPN 登录。',
    );
  }
}

List<CampusWebViewEntry> _fakeCanonicalEntries() => const [
  CampusWebViewEntry(
    key: 'electricity_recharge',
    displayName: '宿舍电费充值',
    displayNameKey: 'webview.electricity.recharge',
    category: 'campus',
    url: 'https://usereg.tsinghua.edu.cn/electricity',
  ),
  CampusWebViewEntry(
    key: 'campus_card_qr_topup',
    displayName: '校园卡扫码充值',
    displayNameKey: 'webview.campus_card.qr_topup',
    category: 'campus_card',
    url: 'https://card.tsinghua.edu.cn/qr',
  ),
  CampusWebViewEntry(
    key: 'sports_online_payment',
    displayName: '体育场馆在线支付',
    displayNameKey: 'webview.sports.online_payment',
    category: 'campus',
    url: 'https://50.tsinghua.edu.cn/',
  ),
  CampusWebViewEntry(
    key: 'hospital_registration',
    displayName: '校医院挂号',
    displayNameKey: 'webview.hospital.registration',
    category: 'campus',
    url: 'https://hospital.tsinghua.edu.cn/',
  ),
  CampusWebViewEntry(
    key: 'hospital_reimbursement',
    displayName: '校医院公费医疗报销',
    displayNameKey: 'webview.hospital.reimbursement',
    category: 'campus',
    url: 'https://hospital.tsinghua.edu.cn/',
  ),
  CampusWebViewEntry(
    key: 'logistics_repair',
    displayName: '后勤93001报修',
    displayNameKey: 'webview.logistics_93001.repair',
    category: 'campus',
    url: 'https://93001.tsinghua.edu.cn/',
  ),
  CampusWebViewEntry(
    key: 'logistics_dining',
    displayName: '后勤93001餐饮服务',
    displayNameKey: 'webview.logistics_93001.dining',
    category: 'campus',
    url: 'https://93001.tsinghua.edu.cn/',
  ),
  CampusWebViewEntry(
    key: 'logistics_hotel_booking',
    displayName: '后勤93001接待住宿预订',
    displayNameKey: 'webview.logistics_93001.hotel_booking',
    category: 'campus',
    url: 'https://93001.tsinghua.edu.cn/',
  ),
  CampusWebViewEntry(
    key: 'tuition_and_dorm_payment',
    displayName: '学费与住宿费缴纳',
    displayNameKey: 'webview.finance.tuition_and_dorm_payment',
    category: 'campus',
    url: 'https://xfzsf.tsinghua.edu.cn/',
  ),
  CampusWebViewEntry(
    key: 'account_password_change',
    displayName: '统一身份认证密码修改',
    displayNameKey: 'webview.identity.password_change',
    category: 'identity',
    url: 'https://id.tsinghua.edu.cn/',
  ),
];

Widget _wrapApp(Widget home) {
  return ProviderScope(
    child: MaterialApp(
      theme: ThudoTheme.light(),
      builder: (context, child) => FTheme(
        data: FTheme.neutral.light.desktop,
        child: FToaster(child: child!),
      ),
      home: home,
    ),
  );
}

void main() {
  group('EcollectionPage', () {
    testWidgets(
      'renders journals tab, filters by subject, and opens journal link',
      (tester) async {
        final fake = _FakeEcollectionDataSource();
        String? openedUrl;
        String? openedTitle;

        await tester.pumpWidget(
          _wrapApp(
            EcollectionPage(
              dataSource: fake,
              onOpenUrl:
                  (context, {required title, required url, subtitle}) async {
                    openedTitle = title;
                    openedUrl = url;
                  },
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('图书馆电子资源导航'), findsOneWidget);
        expect(find.text('期刊导航'), findsOneWidget);
        expect(find.text('数据库导航'), findsOneWidget);
        expect(find.text('Nature'), findsOneWidget);
        expect(
          find.text('ACM Transactions on Computer Systems'),
          findsOneWidget,
        );
        expect(find.text('OA 开放获取'), findsOneWidget);

        await tester.tap(find.text('计算机科学 (42)'));
        await tester.pumpAndSettle();
        expect(fake.lastJournalSubjectId, 'sub-cs');
        expect(find.text('Nature'), findsNothing);
        expect(
          find.text('ACM Transactions on Computer Systems'),
          findsOneWidget,
        );

        await tester.tap(find.text('直达').first);
        await tester.pumpAndSettle();
        expect(openedTitle, 'ACM Transactions on Computer Systems');
        expect(openedUrl, 'https://dl.acm.org/journal/tocs');
      },
    );

    testWidgets(
      'renders databases tab with A-Z filter and database detail modal',
      (tester) async {
        final fake = _FakeEcollectionDataSource();
        String? openedUrl;

        await tester.pumpWidget(
          _wrapApp(
            EcollectionPage(
              initialTabIndex: 1,
              dataSource: fake,
              onOpenUrl:
                  (context, {required title, required url, subtitle}) async {
                    openedUrl = url;
                  },
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('IEEE Xplore'), findsOneWidget);
        expect(find.text('CNKI 中国知网'), findsOneWidget);
        expect(find.text('全文数据库 (120)'), findsOneWidget);

        await tester.tap(find.byKey(const Key('db_letter_I')));
        await tester.pumpAndSettle();
        expect(fake.lastDatabaseLetter, 'I');
        expect(find.text('IEEE Xplore'), findsOneWidget);
        expect(find.text('CNKI 中国知网'), findsNothing);

        await tester.tap(find.byKey(const Key('db_detail_mms-ieee')));
        await tester.pumpAndSettle();
        expect(fake.lastViewedMmsid, 'mms-ieee');
        expect(find.text('资源简介'), findsOneWidget);
        expect(find.text('使用指南'), findsOneWidget);
        expect(find.text('校外访问'), findsOneWidget);

        await tester.tap(find.text('校外访问'));
        await tester.pumpAndSettle();
        expect(openedUrl, 'https://webvpn.tsinghua.edu.cn/ieee');
      },
    );

    testWidgets('shows error state and retries cleanly', (tester) async {
      final fake = _FakeEcollectionDataSource(failJournals: true);
      await tester.pumpWidget(
        _wrapApp(EcollectionPage(dataSource: fake)),
      );
      await tester.pumpAndSettle();

      expect(find.text('加载失败'), findsOneWidget);
      expect(find.text('重试'), findsOneWidget);
    });

    testWidgets(
      'surfaces filter metadata errors with retry instead of hiding filters',
      (tester) async {
        final fake = _FakeEcollectionDataSource(
          failJournalSubjects: true,
          failDatabaseTypes: true,
        );
        await tester.pumpWidget(
          _wrapApp(EcollectionPage(dataSource: fake)),
        );
        await tester.pumpAndSettle();

        expect(find.textContaining('学科分类加载失败：'), findsOneWidget);
        expect(
          find.byKey(const Key('ecollection_retry_journal_subjects')),
          findsOneWidget,
        );

        fake.failJournalSubjects = false;
        await tester.tap(
          find.byKey(const Key('ecollection_retry_journal_subjects')),
        );
        await tester.pumpAndSettle();
        expect(find.text('计算机科学 (42)'), findsOneWidget);

        await tester.tap(find.text('数据库导航'));
        await tester.pumpAndSettle();
        expect(find.textContaining('数据库类型加载失败：'), findsOneWidget);
        expect(
          find.byKey(const Key('ecollection_retry_database_types')),
          findsOneWidget,
        );

        fake.failDatabaseTypes = false;
        await tester.tap(
          find.byKey(const Key('ecollection_retry_database_types')),
        );
        await tester.pumpAndSettle();
        expect(find.text('全文数据库 (120)'), findsOneWidget);
      },
    );
  });

  group('CampusWebViewHubPage', () {
    testWidgets(
      'renders all 10 high-risk WebView entries and opens canonical URLs',
      (tester) async {
        String? openedUrl;
        String? openedTitle;

        await tester.pumpWidget(
          _wrapApp(
            CampusWebViewHubPage(
              webviewEntriesLoader: () async => _fakeCanonicalEntries(),
              onOpenUrl:
                  (context, {required title, required url, subtitle}) async {
                    openedTitle = title;
                    openedUrl = url;
                  },
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('高危业务 WebView 直达中心'), findsOneWidget);
        expect(find.text('共 10 项官方入口'), findsOneWidget);
        expect(find.text('宿舍电费充值'), findsOneWidget);
        expect(find.text('校园卡扫码充值'), findsOneWidget);
        expect(find.text('WebView 安全跳转'), findsWidgets);

        await tester.tap(
          find.byKey(const Key('webview_entry_electricity_recharge')),
        );
        await tester.pumpAndSettle();
        expect(openedTitle, '宿舍电费充值');
        expect(openedUrl, 'https://usereg.tsinghua.edu.cn/electricity');
      },
    );
  });
}
