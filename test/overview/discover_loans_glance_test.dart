import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/data/experience_preferences.dart';
import 'package:thudo/data/extra_services_repository.dart';
import 'package:thudo/features/overview/widgets/service_glance_preview.dart';

void main() {
  final now = DateTime(2026, 12, 19, 10, 0);
  const generatedAt = '2026-12-19T02:00:00.000Z';

  group('buildDiscoverLoansGlanceData', () {
    test('shows empty borrowing state with no search-scope chips when 0 loans', () {
      final data = buildDiscoverLoansGlanceData(
        const [],
        generatedAt: generatedAt,
        now: now,
      );
      expect(data.headline, '当前无在借图书');
      expect(data.detail, contains('馆藏'));
      expect(data.visualSpec, isNull);
    });

    test('shows borrowed count, earliest due countdown, and renewable count', () {
      final data = buildDiscoverLoansGlanceData(
        const [
          DiscoverLoanDto(
            loanId: 'L2',
            title: '算法导论（第三版）',
            dueDate: '2027-01-20',
            renewable: true,
          ),
          DiscoverLoanDto(
            loanId: 'L1',
            title: '深入理解计算机系统',
            dueDate: '2026-12-24',
            renewable: true,
          ),
          DiscoverLoanDto(
            loanId: 'L3',
            title: '编译原理',
            dueDate: '2027/01/05',
            renewable: false,
          ),
        ],
        generatedAt: generatedAt,
        now: now,
      );

      expect(data.headline, '3 本在借');
      expect(data.detail, contains('12-24'));
      expect(data.detail, contains('深入理解计算机系统'));
      final spec = data.visualSpec! as GlanceChipsSpec;
      expect(spec.headerChip, '5 天后到期');
      expect(spec.chips, contains('最近 12-24 到期'));
      expect(spec.chips, contains('可续借 2 本'));
      expect(spec.chips, contains('深入理解计算机系统'));
    });

    test('prioritizes overdue books and formats compact YYYYMMDD due dates', () {
      final data = buildDiscoverLoansGlanceData(
        const [
          DiscoverLoanDto(
            loanId: 'L1',
            title: '数值分析',
            dueDate: '20261217',
            renewable: false,
          ),
          DiscoverLoanDto(
            loanId: 'L2',
            title: '概率论与数理统计',
            dueDate: '2026-12-30',
            renewable: true,
          ),
        ],
        generatedAt: generatedAt,
        now: now,
      );

      expect(data.headline, '2 本在借');
      final spec = data.visualSpec! as GlanceChipsSpec;
      expect(spec.headerChip, '已逾期 2 天');
      expect(spec.chips, contains('最近 12-17 到期'));
      expect(spec.chips, contains('可续借 1 本'));
    });

    test('formats due today and due tomorrow labels accurately', () {
      final todayData = buildDiscoverLoansGlanceData(
        const [
          DiscoverLoanDto(
            loanId: 'L1',
            title: '线性代数',
            dueDate: '2026-12-19',
          ),
        ],
        generatedAt: generatedAt,
        now: now,
      );
      expect((todayData.visualSpec! as GlanceChipsSpec).headerChip, '今日到期');

      final tomorrowData = buildDiscoverLoansGlanceData(
        const [
          DiscoverLoanDto(
            loanId: 'L2',
            title: '离散数学',
            dueDate: '2026-12-20',
          ),
        ],
        generatedAt: generatedAt,
        now: now,
      );
      expect((tomorrowData.visualSpec! as GlanceChipsSpec).headerChip, '明日到期');
    });
  });
}
