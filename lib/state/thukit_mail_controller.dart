import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thukit/core.dart' show ThuKitClient;

import '../core/service_data_sync.dart';
import '../data/thukit_failure.dart';
import 'swr_async_value.dart';
import 'thukit_client_provider.dart';

/// Gateway wrapping `ThuKitClient.mail` for shared inbox glance and reader state.
abstract class ThuKitMailGateway {
  Future<List<Map<String, dynamic>>> folders();

  Future<Map<String, dynamic>> messages({
    required int folderId,
    int start = 0,
    int limit = 10,
  });
}

class LiveThuKitMailGateway implements ThuKitMailGateway {
  const LiveThuKitMailGateway(this._client);

  final ThuKitClient _client;

  @override
  Future<List<Map<String, dynamic>>> folders() =>
      ThuKitFailure.guard(_client.mail.folders);

  @override
  Future<Map<String, dynamic>> messages({
    required int folderId,
    int start = 0,
    int limit = 10,
  }) => ThuKitFailure.guard(
    () => _client.mail.messages(
      folderId: folderId,
      start: start,
      limit: limit,
    ),
  );
}

final thuKitMailGatewayProvider =
    FutureProvider.autoDispose<ThuKitMailGateway>((ref) async {
      final client = await ref.watch(thuKitClientProvider.future);
      return LiveThuKitMailGateway(client);
    });

/// Compact inbox summary for the 清华邮箱 service glance card.
class MailInboxSummary {
  const MailInboxSummary({
    required this.inboxFolderId,
    required this.unreadCount,
    required this.totalCount,
    required this.fetchedAt,
    this.latestSubject,
    this.latestFrom,
    this.latestTime,
  });

  final int inboxFolderId;
  final int unreadCount;
  final int totalCount;
  final DateTime fetchedAt;
  final String? latestSubject;
  final String? latestFrom;
  final String? latestTime;

  bool get isEmpty => totalCount == 0 && (latestSubject == null || latestSubject!.isEmpty);
}

int? _mailOptInt(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is BigInt) return value.toInt();
  if (value is String) return int.tryParse(value.trim());
  return null;
}

String? _mailOptStr(Object? value) {
  if (value == null) return null;
  final text = value.toString().trim();
  return text.isEmpty ? null : text;
}

/// Shared Riverpod provider for 清华邮箱 inbox summary (unread count, total,
/// and latest email metadata).
final thuKitMailInboxProvider =
    AsyncNotifierProvider.autoDispose<ThuKitMailInboxController, MailInboxSummary>(
      ThuKitMailInboxController.new,
      retry: (_, _) => null,
    );

class ThuKitMailInboxController extends AsyncNotifier<MailInboxSummary> {
  Future<void>? _activeRequest;
  int _generation = 0;

  @override
  Future<MailInboxSummary> build() async {
    final generation = ++_generation;
    _activeRequest = null;
    var lastResetGen = ServiceDataSyncBus.instance.resetGeneration;
    var lastMailRev = ServiceDataSyncBus.instance.revisionOf('campus_mail');

    void handleSync() {
      if (!ref.mounted || generation != _generation) return;
      final nextResetGen = ServiceDataSyncBus.instance.resetGeneration;
      final nextMailRev = ServiceDataSyncBus.instance.revisionOf('campus_mail');
      if (nextResetGen == lastResetGen && nextMailRev == lastMailRev) return;
      lastResetGen = nextResetGen;
      lastMailRev = nextMailRev;
      ref.invalidateSelf();
    }

    ServiceDataSyncBus.instance.addListener(handleSync);
    ref.onDispose(() {
      _generation++;
      ServiceDataSyncBus.instance.removeListener(handleSync);
    });

    final gateway = await ref.watch(thuKitMailGatewayProvider.future);
    final summary = await _fetchSummary(gateway);
    if (!ref.mounted || generation != _generation) {
      throw StateError('清华邮箱读取状态已变化');
    }
    return summary;
  }

  Future<void> refresh() {
    if (_activeRequest != null) return _activeRequest!;
    if (state.isLoading) return Future<void>.value();
    final generation = ++_generation;
    state = state.toSwrLoading();
    final future = () async {
      try {
        final gateway = await ref.read(thuKitMailGatewayProvider.future);
        if (!ref.mounted || generation != _generation) return;
        final summary = await _fetchSummary(gateway);
        if (ref.mounted && generation == _generation) {
          state = AsyncData(summary);
        }
      } on Object catch (error, stack) {
        if (ref.mounted && generation == _generation) {
          state = state.toSwrError(error, stack);
        }
      } finally {
        if (generation == _generation) {
          _activeRequest = null;
        }
      }
    }();
    _activeRequest = future;
    return future;
  }

  Future<MailInboxSummary> _fetchSummary(ThuKitMailGateway gateway) async {
    final folders = await gateway.folders();
    Map<String, dynamic>? inbox;
    for (final folder in folders) {
      final id = _mailOptInt(folder['id']);
      final name = (_mailOptStr(folder['name']) ?? '').toLowerCase();
      if (id == 1 || name.contains('收件箱') || name == 'inbox') {
        inbox = folder;
        break;
      }
    }
    inbox ??= folders.isNotEmpty ? folders.first : null;
    final inboxId = _mailOptInt(inbox?['id']) ?? 1;
    final folderTotal = _mailOptInt(
      inbox?['message_count'] ?? inbox?['messageCount'],
    );
    final folderUnread = _mailOptInt(
      inbox?['unread_count'] ?? inbox?['unreadCount'],
    );

    final rawMessagesPage = await gateway.messages(
      folderId: inboxId,
      start: 0,
      limit: 10,
    );
    final rawList = rawMessagesPage['messages'];
    final messages = rawList is List<dynamic>
        ? rawList
              .whereType<Map>()
              .map((m) => Map<String, dynamic>.from(m))
              .toList(growable: false)
        : const <Map<String, dynamic>>[];

    final latest = messages.isNotEmpty ? messages.first : null;
    final latestSubject = _mailOptStr(latest?['subject']);
    final latestFrom = _mailOptStr(latest?['from']);
    final latestTime =
        _mailOptStr(latest?['received_at'] ?? latest?['receivedAt']) ??
        _mailOptStr(latest?['sent_at'] ?? latest?['sentAt']);

    final computedUnread =
        folderUnread ?? messages.where((m) => m['unread'] == true).length;
    final computedTotal = folderTotal ?? messages.length;

    return MailInboxSummary(
      inboxFolderId: inboxId,
      unreadCount: computedUnread < 0 ? 0 : computedUnread,
      totalCount: computedTotal < messages.length
          ? messages.length
          : computedTotal,
      fetchedAt: DateTime.now().toUtc(),
      latestSubject: latestSubject,
      latestFrom: latestFrom,
      latestTime: latestTime,
    );
  }
}
