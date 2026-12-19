import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/app.dart';
import 'package:thudo/data/thukit_workspace_models.dart';
import 'package:thudo/features/services/p2_campus_read_views.dart'
    show cleanHtmlToReadableText;

void main() {
  group('Campus card debit/credit normalization (#4)', () {
    test(
      'normalizes positive consumption rows using balance deltas and keywords',
      () {
        final txs = <CampusCardTransaction>[
          const CampusCardTransaction(
            transactionId: 'tx-4',
            summary: '水控POS消费流水',
            transactionName: 'POS消费',
            occurredAt: '2026-12-18 12:30:00',
            postBalanceCents: 19473,
            amountCents: 2,
            merchantAddress: '南区24号楼',
            merchantName: '南区24号楼_饮水_自营',
          ),
          const CampusCardTransaction(
            transactionId: 'tx-3',
            summary: '实体卡',
            transactionName: 'POS消费',
            occurredAt: '2026-12-18 12:10:00',
            postBalanceCents: 19475,
            amountCents: 550,
            merchantAddress: '丁香园',
            merchantName: '丁香园_10号风味小吃',
          ),
          const CampusCardTransaction(
            transactionId: 'tx-2',
            summary: '实体卡',
            transactionName: 'POS消费',
            occurredAt: '2026-12-18 12:05:00',
            postBalanceCents: 20025,
            amountCents: 250,
            merchantAddress: '丁香园',
            merchantName: '丁香园_冷饮组',
          ),
          const CampusCardTransaction(
            transactionId: 'tx-1',
            summary: '实体卡',
            transactionName: 'POS消费',
            occurredAt: '2026-12-18 12:00:00',
            postBalanceCents: 20275,
            amountCents: 1600,
            merchantAddress: '丁香园',
            merchantName: '丁香园_1号南粉北面',
          ),
          const CampusCardTransaction(
            transactionId: 'tx-0',
            summary: '微信充值',
            transactionName: '校园卡充值',
            occurredAt: '2026-12-17 09:00:00',
            postBalanceCents: 21875,
            amountCents: 10000,
            merchantAddress: '',
            merchantName: '线上充值',
          ),
        ];

        final signed = normalizeCampusCardSignedAmounts(txs);
        expect(signed, [
          BigInt.from(-2),
          BigInt.from(-550),
          BigInt.from(-250),
          BigInt.from(-1600),
          BigInt.from(10000),
        ]);
        expect(formatCampusCardSignedCents(signed[0]), '-¥0.02');
        expect(formatCampusCardSignedCents(signed[3]), '-¥16.00');
        expect(formatCampusCardSignedCents(signed[4]), '+¥100.00');

        final spendTotal = signed
            .where((a) => a.isNegative)
            .fold<BigInt>(BigInt.zero, (s, a) => s + a);
        expect(spendTotal, BigInt.from(-2402));
        expect(21875 + spendTotal.toInt(), 19473);
      },
    );
  });

  group('Coremail HTML body cleaning (#2)', () {
    test('extracts readable text from real library notification HTML', () {
      const html =
          '<style>.x{color:red;}</style>'
          '<PRE style="WORD-WRAP: break-word">'
          '尊敬的同学：<br>您的预约已生效 -&gt; 逸夫馆 203 室。&nbsp;请按时签到。'
          '</PRE><script>alert(1)</script>';
      final cleaned = cleanHtmlToReadableText(html);
      expect(cleaned, contains('尊敬的同学'));
      expect(cleaned, contains('-> 逸夫馆 203 室'));
      expect(cleaned, isNot(contains('<PRE')));
      expect(cleaned, isNot(contains('color:red')));
      expect(cleaned, isNot(contains('alert(1)')));
    });
  });
}
