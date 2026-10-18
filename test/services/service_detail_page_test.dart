import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:shuimuli/core/core.dart';
import 'package:shuimuli/features/services/service_detail_page.dart';
import 'package:shuimuli/features/services/service_models.dart';
import 'package:shuimuli/features/services/widgets/service_state_views.dart';

void main() {
  testWidgets(
    'renders detail data and exposes navigation and action callbacks',
    (tester) async {
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.binding.setSurfaceSize(const Size(1200, 900));

      var backCount = 0;
      ServiceAction? selectedAction;
      const service = ServiceItem(
        id: 'network',
        title: '校园网',
        summary: '连接状态',
        category: ServiceCategory.connectivity,
        icon: ServiceIcon.wifi,
        status: ServiceStatus.available,
      );
      const data = ServiceDetailData(
        service: service,
        description: '查看当前连接情况。',
        updatedLabel: '刚刚更新',
        facts: [ServiceDetailEntry(label: '状态', value: '已连接')],
        sections: [
          ServiceDetailSection(
            title: '账户',
            entries: [ServiceDetailEntry(label: '设备', value: '当前设备')],
          ),
        ],
        actions: [
          ServiceAction(
            id: 'open',
            label: '打开服务',
            icon: Icons.open_in_new,
            style: ServiceActionStyle.primary,
          ),
        ],
      );

      await tester.pumpWidget(
        _host(
          ServiceDetailPage(
            state: const ServiceDetailState.ready(data),
            onBack: () => backCount++,
            onAction: (action) => selectedAction = action,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('校园网'), findsOneWidget);
      expect(find.text('已连接'), findsOneWidget);
      expect(find.text('刚刚更新'), findsOneWidget);
      expect(find.text('当前设备'), findsOneWidget);
      expect(find.byType(ServiceDetailPage), findsOneWidget);

      await tester.tap(find.text('打开服务'));
      await tester.pumpAndSettle();
      expect(selectedAction?.id, 'open');

      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();
      expect(backCount, 1);

      await tester.binding.setSurfaceSize(const Size(390, 844));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('renders loading and error states', (tester) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(390, 844));

    await tester.pumpWidget(
      _host(const ServiceDetailPage(state: ServiceDetailState.loading())),
    );
    await tester.pumpAndSettle();
    expect(find.byType(ServiceDetailLoadingView), findsOneWidget);

    var retryCount = 0;
    await tester.pumpWidget(
      _host(
        ServiceDetailPage(
          state: const ServiceDetailState.error('详情暂时无法显示'),
          onRetry: () => retryCount++,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(ServiceErrorState), findsOneWidget);
    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();
    expect(retryCount, 1);
  });

  testWidgets('renders safe catalog details with accessible callback actions', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(1200, 900));

    ServiceAction? selectedAction;
    const service = ServiceItem(
      id: 'registrar',
      title: '教务系统',
      summary: '课程与成绩',
      category: ServiceCategory.administration,
      status: ServiceStatus.available,
      capabilities: ['read_grades'],
    );

    await tester.pumpWidget(
      _host(
        ServiceDetailPage.fromService(
          service: service,
          onAction: (action) => selectedAction = action,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('可用功能'), findsOneWidget);
    expect(find.text('成绩'), findsOneWidget);
    expect(find.text('考试'), findsNothing);
    expect(find.text('课程与成绩'), findsOneWidget);
    expect(find.text('更新时间'), findsNothing);

    final action = tester.getSemantics(find.bySemanticsLabel('查看成绩'));
    expect(action.flagsCollection.isButton, anyOf(isTrue, ui.Tristate.isTrue));
    expect(action.flagsCollection.isEnabled, anyOf(isTrue, ui.Tristate.isTrue));

    await tester.tap(
      find.byKey(const ValueKey<String>('service-action-read_grades')),
    );
    await tester.pumpAndSettle();
    expect(selectedAction?.id, 'read_grades');

    await tester.binding.setSurfaceSize(const Size(390, 844));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('activates a mapped action with keyboard focus', (tester) async {
    var activated = false;
    const service = ServiceItem(
      id: 'library',
      title: '图书馆',
      category: ServiceCategory.library,
      status: ServiceStatus.available,
      capabilities: ['read_library_areas'],
    );

    await tester.pumpWidget(
      _host(
        ServiceDetailPage.fromService(
          service: service,
          onAction: (action) => activated = action.id == 'read_library_areas',
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();

    expect(activated, isTrue);
  });

  testWidgets('does not render mapped actions without a runtime callback', (
    tester,
  ) async {
    const service = ServiceItem(
      id: 'registrar',
      title: '教务系统',
      category: ServiceCategory.administration,
      status: ServiceStatus.available,
      capabilities: ['read_grades'],
    );

    await tester.pumpWidget(
      _host(ServiceDetailPage.fromService(service: service)),
    );
    await tester.pumpAndSettle();

    expect(find.text('成绩'), findsOneWidget);
    expect(find.text('查看成绩'), findsNothing);
    expect(
      find.byKey(const ValueKey<String>('service-action-read_grades')),
      findsNothing,
    );
  });

  testWidgets(
    'recovers the shared identity action when only an unauthenticated label remains',
    (tester) async {
      ServiceAction? selectedAction;
      const service = ServiceItem(
        id: 'info',
        title: '信息门户',
        category: ServiceCategory.other,
        status: ServiceStatus.unknown,
        statusLabel: '未登录',
        availability: 'unknown',
      );

      await tester.pumpWidget(
        _host(
          ServiceDetailPage.fromService(
            service: service,
            onAction: (action) => selectedAction = action,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('登录'), findsOneWidget);
      await tester.tap(
        find.byKey(const ValueKey('service-action-authenticate')),
      );
      await tester.pumpAndSettle();

      expect(selectedAction?.id, 'authenticate');
    },
  );

  testWidgets(
    'exposes the shared-session action for a service that reuses identity',
    (tester) async {
      ServiceAction? selectedAction;
      const service = ServiceItem(
        id: 'library',
        title: '图书馆',
        category: ServiceCategory.library,
        status: ServiceStatus.unknown,
        availability: 'requires_service_session',
        authenticationSource: 'service_session',
      );

      await tester.pumpWidget(
        _host(
          ServiceDetailPage.fromService(
            service: service,
            onAction: (action) => selectedAction = action,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('使用统一认证建立会话'), findsOneWidget);
      await tester.tap(
        find.byKey(const ValueKey('service-action-establish_identity_session')),
      );
      await tester.pumpAndSettle();

      expect(selectedAction?.id, 'establish_identity_session');
    },
  );

  testWidgets('exposes the second-factor continuation action', (tester) async {
    ServiceAction? selectedAction;
    const service = ServiceItem(
      id: 'learn',
      title: '网络学堂',
      category: ServiceCategory.academics,
      status: ServiceStatus.unknown,
      availability: 'requires_second_factor',
      authenticationSource: 'identity_session',
    );

    await tester.pumpWidget(
      _host(
        ServiceDetailPage.fromService(
          service: service,
          onAction: (action) => selectedAction = action,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('继续认证'), findsOneWidget);
    await tester.tap(
      find.byKey(const ValueKey('service-action-second_factor')),
    );
    await tester.pumpAndSettle();

    expect(selectedAction?.id, 'second_factor');
  });

  testWidgets('keeps independent login actions for USEREG and TUNet', (
    tester,
  ) async {
    ServiceAction? selectedAction;
    const services = [
      ServiceItem(
        id: 'usereg',
        title: '网络自助',
        category: ServiceCategory.connectivity,
        status: ServiceStatus.unknown,
        availability: 'requires_independent_login',
        authenticationSource: 'independent_login',
      ),
      ServiceItem(
        id: 'tunet',
        title: '校园网',
        category: ServiceCategory.connectivity,
        status: ServiceStatus.unknown,
        availability: 'requires_independent_login',
        authenticationSource: 'independent_login',
      ),
    ];

    for (final service in services) {
      await tester.pumpWidget(
        _host(
          ServiceDetailPage.fromService(
            service: service,
            onAction: (action) => selectedAction = action,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final expectedLabel = service.id == 'tunet' ? '登录校园网' : '登录网络自助';
      expect(find.text(expectedLabel), findsOneWidget);
      await tester.tap(
        find.byKey(const ValueKey('service-action-login_service')),
      );
      await tester.pumpAndSettle();
      expect(selectedAction?.id, 'login_service');
    }
  });

  testWidgets('does not invent an auth route for an unknown service', (
    tester,
  ) async {
    const service = ServiceItem(
      id: 'future_service',
      title: '未来服务',
      category: ServiceCategory.other,
      status: ServiceStatus.unknown,
      statusLabel: '未登录',
      availability: 'unknown',
    );

    await tester.pumpWidget(
      _host(ServiceDetailPage.fromService(service: service, onAction: (_) {})),
    );
    await tester.pumpAndSettle();

    expect(find.text('登录'), findsNothing);
    expect(find.byType(FButton), findsNothing);
  });
}

Widget _host(Widget child) {
  return MaterialApp(
    theme: ShuimuliTheme.light(),
    home: FTheme(
      data: FTheme.neutral.light.desktop,
      platform: FPlatformVariant.macOS,
      child: child,
    ),
  );
}
