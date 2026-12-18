import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/features/public_campus/hospital_medicine_page.dart';
import 'package:thudo/features/public_campus/phonebook_page.dart';
import 'package:thukit/public_campus.dart';

Widget _wrapPage(Widget child) {
  return ProviderScope(
    child: MaterialApp(
      theme: ThudoTheme.light(),
      home: Scaffold(
        body: FTheme(
          data: FTheme.neutral.light.desktop,
          platform: FPlatformVariant.macOS,
          child: child,
        ),
      ),
    ),
  );
}

void main() {
  group('PhonebookPage', () {
    testWidgets(
      'filters top units, drills down to phone entries, searches by alias, and copies phone with SnackBar',
      (tester) async {
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.binding.setSurfaceSize(const Size(1200, 900));

        String? copiedClipboardText;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, (call) async {
              if (call.method == 'Clipboard.setData') {
                final args = call.arguments as Map<Object?, Object?>?;
                copiedClipboardText = args?['text'] as String?;
              }
              return null;
            });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(SystemChannels.platform, null);
        });

        final searchedQueries = <String>[];

        await tester.pumpWidget(
          _wrapPage(
            PhonebookPage(
              loadTopUnits: () async => const <PhonebookTopUnit>[
                PhonebookTopUnit(
                  name: '教务处',
                  companyType: 'department',
                  companyTypeCode: '1',
                ),
                PhonebookTopUnit(
                  name: '计算机系',
                  companyType: 'school_or_faculty',
                  companyTypeCode: '2',
                ),
                PhonebookTopUnit(
                  name: '学生社区中心',
                  companyType: 'life_service',
                  companyTypeCode: '4',
                ),
              ],
              loadSubUnits: (oneCompanyName) async {
                if (oneCompanyName == '教务处') {
                  return const <PhonebookSubUnit>[
                    PhonebookSubUnit(name: '注册中心', parentUnit: '教务处'),
                    PhonebookSubUnit(name: '教务科', parentUnit: '教务处'),
                  ];
                }
                return const <PhonebookSubUnit>[];
              },
              loadEntriesByUnit: (oneCompanyName, {twoCompanyName}) async {
                if (oneCompanyName == '教务处' && twoCompanyName == '注册中心') {
                  return const <PhonebookEntry>[
                    PhonebookEntry(
                      oneCompanyName: '教务处',
                      twoCompanyName: '注册中心',
                      companyAlias: '本科生注册中心',
                      phone1: '010-62781111',
                      phone2: '010-62782222',
                      location: '李兆基科技大楼 B101',
                      address: '清华大学东门内',
                      handlingMatters: '学籍注册、成绩单与在学证明办理',
                    ),
                  ];
                }
                return const <PhonebookEntry>[];
              },
              searchByAlias: (query) async {
                searchedQueries.add(query);
                return const <PhonebookEntry>[
                  PhonebookEntry(
                    oneCompanyName: '校医院',
                    twoCompanyName: '急诊科',
                    companyAlias: '校医院急诊',
                    phone1: '010-62793001',
                    location: '校医院一层',
                    handlingMatters: '24小时校内急诊值班',
                  ),
                ];
              },
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Top units and category filter chips render cleanly.
        expect(find.text('93001 校内电话查号'), findsOneWidget);
        expect(find.text('教务处'), findsOneWidget);
        expect(find.text('计算机系'), findsOneWidget);
        expect(find.text('学生社区中心'), findsOneWidget);

        // Filter by 院系.
        await tester.tap(find.byKey(const ValueKey<String>('phonebook_filter_faculty')));
        await tester.pumpAndSettle();
        expect(find.text('计算机系'), findsOneWidget);
        expect(find.text('教务处'), findsNothing);
        expect(find.text('学生社区中心'), findsNothing);

        // Switch back to 全部 and drill down: 教务处 -> 注册中心 -> entries.
        await tester.tap(find.byKey(const ValueKey<String>('phonebook_filter_all')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('教务处'));
        await tester.pumpAndSettle();

        // 全部下属单位 immediately loads and groups all sub-unit phone entries.
        expect(
          find.byKey(const ValueKey<String>('phonebook-group-注册中心')),
          findsOneWidget,
        );
        expect(find.text('本科生注册中心'), findsOneWidget);
        expect(find.text('010-62781111'), findsOneWidget);
        expect(find.text('教务科'), findsOneWidget);

        // Tapping the sub-unit pill filters down to that specific sub-unit.
        await tester.tap(find.text('注册中心').first);
        await tester.pumpAndSettle();

        expect(find.text('本科生注册中心'), findsOneWidget);
        expect(find.text('010-62781111'), findsOneWidget);
        expect(find.text('010-62782222'), findsOneWidget);
        expect(find.textContaining('李兆基科技大楼 B101'), findsOneWidget);
        expect(find.textContaining('清华大学东门内'), findsOneWidget);
        expect(find.textContaining('学籍注册、成绩单与在学证明办理'), findsOneWidget);

        // Tap phone number to copy & show SnackBar feedback.
        await tester.tap(find.text('010-62781111'));
        await tester.pumpAndSettle();
        expect(copiedClipboardText, '010-62781111');
        expect(find.byType(SnackBar), findsOneWidget);
        expect(find.text('已复制号码：010-62781111'), findsOneWidget);

        // Search by alias keyword.
        await tester.enterText(
          find.byKey(const Key('phonebook_search_field')),
          '急诊',
        );
        await tester.tap(find.byKey(const Key('phonebook_search_button')));
        await tester.pumpAndSettle();

        expect(searchedQueries, <String>['急诊']);
        expect(find.text('校医院急诊'), findsOneWidget);
        expect(find.text('010-62793001'), findsOneWidget);
        expect(find.textContaining('24小时校内急诊值班'), findsOneWidget);
      },
    );
  });

  group('HospitalMedicinePage', () {
    testWidgets(
      'renders quick-action WebView cards, searches medicines by category, and paginates cleanly',
      (tester) async {
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.binding.setSurfaceSize(const Size(1200, 900));

        final openedFlows = <({String title, String url})>[];
        final resolvedFlowKeys = <String>[];
        final searchCalls =
            <({String query, HospitalMedicineCategory category, int page})>[];

        await tester.pumpWidget(
          _wrapPage(
            HospitalMedicinePage(
              resolveWebViewUrl: (flowKey) async {
                resolvedFlowKeys.add(flowKey);
                return switch (flowKey) {
                  'hospital_registration' =>
                    'https://hospital.tsinghua.edu.cn/register',
                  'hospital_reimbursement' =>
                    'https://hospital.tsinghua.edu.cn/reimburse',
                  _ => null,
                };
              },
              onOpenWebView: (
                context, {
                required title,
                required url,
                subtitle,
              }) async {
                openedFlows.add((title: title, url: url));
              },
              searchMedicines: ({
                required query,
                required category,
                int page = 1,
              }) async {
                searchCalls.add((query: query, category: category, page: page));
                if (category == HospitalMedicineCategory.westernMedicine) {
                  if (page == 1) {
                    return const <HospitalMedicineItem>[
                      HospitalMedicineItem(
                        sflbid: '5',
                        sflbmc: '西药费',
                        xmid: 'm-1',
                        xmmc: '布洛芬缓释胶囊',
                        gg: '0.3g*20粒',
                        cd: '中美天津史克制药',
                        dw: '盒',
                        dj: '18.50',
                      ),
                    ];
                  }
                  if (page == 2) {
                    return const <HospitalMedicineItem>[
                      HospitalMedicineItem(
                        sflbid: '5',
                        sflbmc: '西药费',
                        xmid: 'm-2',
                        xmmc: '布洛芬混悬液',
                        gg: '100ml',
                        cd: '上海强生制药',
                        dw: '瓶',
                        dj: '24.00',
                      ),
                    ];
                  }
                  return const <HospitalMedicineItem>[];
                }
                if (category ==
                    HospitalMedicineCategory.chinesePatentMedicine) {
                  return const <HospitalMedicineItem>[
                    HospitalMedicineItem(
                      sflbid: '6',
                      sflbmc: '中成药费',
                      xmid: 'm-3',
                      xmmc: '连花清瘟胶囊',
                      gg: '0.35g*24粒',
                      cd: '以岭药业',
                      dw: '盒',
                      dj: '14.80',
                    ),
                  ];
                }
                return const <HospitalMedicineItem>[];
              },
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Header quick-action menu renders and resolves canonical WebView URLs.
        expect(find.text('校医院药品查询'), findsOneWidget);
        expect(find.text('校医院服务'), findsOneWidget);

        await tester.tap(find.text('校医院服务'));
        await tester.pumpAndSettle();
        expect(find.text('校医院挂号预约'), findsOneWidget);
        expect(find.text('公费医疗报销'), findsOneWidget);

        await tester.tap(find.byKey(const Key('hospital_action_registration')));
        await tester.pumpAndSettle();

        await tester.tap(find.text('校医院服务'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('hospital_action_reimbursement')));
        await tester.pumpAndSettle();

        expect(resolvedFlowKeys, <String>[
          'hospital_registration',
          'hospital_reimbursement',
        ]);
        expect(openedFlows, <({String title, String url})>[
          (
            title: '校医院挂号预约',
            url: 'https://hospital.tsinghua.edu.cn/register',
          ),
          (
            title: '公费医疗报销',
            url: 'https://hospital.tsinghua.edu.cn/reimburse',
          ),
        ]);

        // Search medicines in default category (西成药).
        await tester.enterText(
          find.byKey(const Key('hospital_medicine_search_field')),
          '布洛芬',
        );
        await tester.tap(
          find.byKey(const Key('hospital_medicine_search_button')),
        );
        await tester.pumpAndSettle();

        expect(find.text('布洛芬缓释胶囊'), findsOneWidget);
        expect(find.text('西药费'), findsOneWidget);
        expect(find.text('规格：0.3g*20粒'), findsOneWidget);
        expect(find.text('产地：中美天津史克制药'), findsOneWidget);
        expect(find.text('单位：盒'), findsOneWidget);
        expect(find.text('¥18.50 / 盒'), findsOneWidget);

        // Paginate to page 2.
        await tester.tap(find.byKey(const Key('hospital_medicine_load_more')));
        await tester.pumpAndSettle();
        expect(find.text('布洛芬混悬液'), findsOneWidget);
        expect(find.text('¥24.00 / 瓶'), findsOneWidget);

        // Switch category chip to 中成药 and verify re-query.
        await tester.tap(
          find.byKey(
            const ValueKey<String>(
              'hospital_category_chinese_patent_medicine',
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('连花清瘟胶囊'), findsOneWidget);
        expect(find.text('中成药费'), findsOneWidget);
        expect(find.text('产地：以岭药业'), findsOneWidget);
        expect(find.text('¥14.80 / 盒'), findsOneWidget);

        expect(searchCalls.length, 3);
        expect(searchCalls[0].page, 1);
        expect(
          searchCalls[0].category,
          HospitalMedicineCategory.westernMedicine,
        );
        expect(searchCalls[1].page, 2);
        expect(
          searchCalls[2].category,
          HospitalMedicineCategory.chinesePatentMedicine,
        );
        expect(searchCalls[2].page, 1);
      },
    );
  });
}
