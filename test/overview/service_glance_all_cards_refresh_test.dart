import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/data/experience_preferences.dart';
import 'package:thudo/features/overview/widgets/service_glance_preview.dart';
import 'package:thudo/state/thukit_academic_extra_controller.dart';
import 'package:thudo/state/thukit_finance_controller.dart';
import 'package:thukit/bank.dart' as bank_sdk;
import 'package:thukit/program.dart' as prog_sdk;
import 'package:thukit/read.dart'
    show CacheFreshness, ReadCoverage, ReadMetadata, ReadResult, ReadSource;

ReadMetadata _liveMeta() => ReadMetadata(
  source: ReadSource.live,
  freshness: CacheFreshness.fresh,
  observedAt: DateTime.utc(2026, 12, 18, 12, 0),
  coverage: ReadCoverage.complete,
);

void main() {
  group('Finance monthly and yearly aggregation (#5)', () {
    test(
      'summarizeGraduateIncomeByPeriod computes this-month and this-year totals',
      () {
        final page = bank_sdk.GraduateIncomePage(
          total: BigInt.from(3),
          records: [
            bank_sdk.GraduateIncomeRecord(
              id: '1',
              year: '2026',
              month: '12',
              name: '12月助研津贴',
              department: '自动化系',
              date: '2026-12-10',
              yearMonth: '2026-12',
              beforeTaxCents: BigInt.from(350000),
              afterTaxCents: BigInt.from(350000),
              taxCents: BigInt.zero,
            ),
            bank_sdk.GraduateIncomeRecord(
              id: '2',
              year: '2026',
              month: '11',
              name: '11月助研津贴',
              department: '自动化系',
              date: '2026-11-10',
              yearMonth: '2026-11',
              beforeTaxCents: BigInt.from(300000),
              afterTaxCents: BigInt.from(300000),
              taxCents: BigInt.zero,
            ),
            bank_sdk.GraduateIncomeRecord(
              id: '3',
              year: '2025',
              month: '12',
              name: '去年12月津贴',
              department: '自动化系',
              date: '2025-12-10',
              yearMonth: '2025-12',
              beforeTaxCents: BigInt.from(200000),
              afterTaxCents: BigInt.from(200000),
              taxCents: BigInt.zero,
            ),
          ],
        );

        final summary = summarizeGraduateIncomeByPeriod(
          page,
          now: DateTime(2026, 12, 18),
        );
        expect(summary.monthCents, BigInt.from(350000));
        expect(summary.yearCents, BigInt.from(650000));
        expect(formatFinanceCents(summary.monthCents), '¥3,500.00');
        expect(formatFinanceCents(summary.yearCents), '¥6,500.00');
      },
    );

    test(
      'BankCombinedLedgerSnapshot.summarizeByPeriod sums main + foundation by month and year',
      () {
        final mainLedger = bank_sdk.BankPaymentLedger(
          receiptCount: BigInt.from(2),
          months: [
            bank_sdk.BankReceiptMonth(
              month: '2026-12',
              receipts: [
                bank_sdk.BankReceipt(
                  department: '研究生院',
                  time: '2026-12-05',
                  project: '学业奖学金',
                  usage: '奖学金',
                  description: '2026年12月奖学金',
                  bank: '工商银行',
                  totalCents: BigInt.from(500000),
                  deductionCents: BigInt.zero,
                  actualCents: BigInt.from(500000),
                  depositCents: BigInt.from(500000),
                  cashCents: BigInt.zero,
                ),
              ],
            ),
            bank_sdk.BankReceiptMonth(
              month: '2026-06',
              receipts: [
                bank_sdk.BankReceipt(
                  department: '自动化系',
                  time: '2026-06-05',
                  project: '助教津贴',
                  usage: '津贴',
                  description: '2026年6月津贴',
                  bank: '工商银行',
                  totalCents: BigInt.from(120000),
                  deductionCents: BigInt.zero,
                  actualCents: BigInt.from(120000),
                  depositCents: BigInt.from(120000),
                  cashCents: BigInt.zero,
                ),
              ],
            ),
          ],
        );
        final snap = BankCombinedLedgerSnapshot(
          main: ReadResult(data: mainLedger, metadata: _liveMeta()),
        );
        final summary = snap.summarizeByPeriod(now: DateTime(2026, 12, 18));
        expect(summary.monthCents, BigInt.from(500000));
        expect(summary.yearCents, BigInt.from(620000));
      },
    );
  });

  group('Training plan progress bar & card refresh (#3, #6, #12)', () {
    testWidgets(
      'academic_program glance displays credit progress bar and percentage',
      (tester) async {
        final completion = prog_sdk.ProgramCompletion(
          completedCredit: 24.0,
          compulsoryCredit: 16.0,
          restrictedCredit: 4.0,
          electiveCredit: 4.0,
          duplicatedCourses: const [],
          excludedCredit: null,
          courseSets: [
            prog_sdk.ProgramCourseSet(
              name: '学位课',
              kind: prog_sdk.ProgramCourseSetKind.compulsory,
              requiredCredit: 32.0,
              completedCredit: 24.0,
              requiredCourseCount: 8,
              completedCourseCount: 6,
              fullCompleted: false,
              courses: const [],
            ),
          ],
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              programCompletionProvider.overrideWith((ref) async => completion),
            ],
            child: MaterialApp(
              theme: ThudoTheme.light(),
              home: const Scaffold(
                body: ServiceGlancePreview(
                  serviceId: 'academic_program',
                  enabled: true,
                ),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(seconds: 2));
        await tester.pumpAndSettle();

        expect(find.textContaining('24.0 / 32.0 学分'), findsOneWidget);
        expect(find.textContaining('75%'), findsWidgets);
      },
    );

    testWidgets(
      'clicking refresh on classroom card triggers live refresh callback (#3)',
      (tester) async {
        var loadCount = 0;
        var refreshCount = 0;
        await tester.pumpWidget(
          MaterialApp(
            theme: ThudoTheme.light(),
            home: Scaffold(
              body: ServiceGlancePreview(
                serviceId: 'classroom',
                enabled: true,
                useSharedProvider: false,
                load: (id) async {
                  loadCount++;
                  return ServiceGlanceData(
                    headline: '12 栋教学楼',
                    detail: '一教 · 二教 · 三教',
                    source: 'live',
                    status: 'ok',
                    generatedAt: DateTime.utc(
                      2026,
                      12,
                      18,
                      12,
                      0,
                    ).toIso8601String(),
                  );
                },
                refresh: (id) async {
                  refreshCount++;
                  return ServiceGlanceData(
                    headline: '13 栋教学楼',
                    detail: '六教 · 一教 · 二教',
                    source: 'live',
                    status: 'ok',
                    generatedAt: DateTime.utc(
                      2026,
                      12,
                      18,
                      12,
                      1,
                    ).toIso8601String(),
                  );
                },
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(loadCount, 1);
        expect(find.text('12 栋教学楼'), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('glance-refresh-icon')));
        await tester.pumpAndSettle();
        expect(refreshCount, 1);
        expect(find.text('13 栋教学楼'), findsOneWidget);
      },
    );
  });
}
