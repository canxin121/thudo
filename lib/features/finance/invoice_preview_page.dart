import 'dart:async';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:thukit/invoice.dart' as invoice_sdk;
import 'package:thukit/read.dart' show ReadResult;
import 'package:webview_all/webview_all.dart';

import '../../core/core.dart' hide ThudoColors;
import '../overview/overview_theme.dart';
import '../../state/campus_auth_controller.dart' show runtimeErrorMessage;
import '../../state/thukit_finance_controller.dart';
import '../learn_files/learn_course_files_dialog.dart'
    show openSavedLearnFileOnDesktop;

const List<FontFeature> _previewTabularFigures = [FontFeature.tabularFigures()];

/// Optional custom PDF viewer builder used in headless widget tests.
typedef InvoicePdfViewBuilder =
    Widget Function(
      BuildContext context,
      Uri previewUri,
      Uint8List bytes,
    );

/// Full-page in-app electronic invoice preview (`电子发票 App 内预览`).
///
/// Renders structured invoice metadata alongside an embedded PDF viewer powered
/// by a loopback HTTP server + `webview_all`, with save-to-disk and system-app
/// open fallbacks.
class InvoicePreviewPage extends ConsumerStatefulWidget {
  const InvoicePreviewPage({
    super.key,
    required this.record,
    this.initialDocument,
    this.documentLoader,
    this.pdfViewBuilder,
    this.fileOpener,
  });

  final invoice_sdk.InvoiceRecord record;
  final invoice_sdk.InvoiceDocument? initialDocument;
  final Future<ReadResult<invoice_sdk.InvoiceDocument>> Function(
    String referenceId,
  )?
  documentLoader;
  final InvoicePdfViewBuilder? pdfViewBuilder;
  final Future<bool> Function(String path)? fileOpener;

  @override
  ConsumerState<InvoicePreviewPage> createState() => _InvoicePreviewPageState();
}

class _InvoicePreviewPageState extends ConsumerState<InvoicePreviewPage> {
  bool _loading = false;
  invoice_sdk.InvoiceDocument? _document;
  String? _errorMessage;
  HttpServer? _previewServer;
  Uri? _previewUri;
  WebViewController? _webViewController;
  String? _webViewError;
  double _webViewProgress = 0.0;
  String? _savedPath;
  String? _tempPreviewPath;

  @override
  void initState() {
    super.initState();
    _document = widget.initialDocument;
    if (_document != null) {
      unawaited(_prepareEmbeddedPreview(_document!));
    } else if (widget.record.referenceId != null &&
        widget.record.referenceId!.isNotEmpty) {
      unawaited(_fetchDocument());
    }
  }

  @override
  void dispose() {
    unawaited(_closePreviewServer());
    super.dispose();
  }

  Future<void> _closePreviewServer() async {
    final server = _previewServer;
    _previewServer = null;
    if (server != null) {
      try {
        await server.close(force: true);
      } catch (_) {}
    }
  }

  String _suggestedFilename() {
    final raw = widget.record.invoiceNo.trim().isNotEmpty
        ? 'invoice_${widget.record.invoiceNo.trim()}'
        : (widget.record.businessNo.trim().isNotEmpty
              ? 'invoice_${widget.record.businessNo.trim()}'
              : 'invoice');
    final sanitized = raw.replaceAll(RegExp(r'[^A-Za-z0-9._-]+'), '_');
    final ext = _document?.fileExtension ?? 'pdf';
    return '$sanitized.$ext';
  }

  bool _isValidPdfHeader(Uint8List bytes) {
    if (bytes.length < 4) return false;
    return bytes[0] == 0x25 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x44 &&
        bytes[3] == 0x46;
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    final kb = bytes / 1024;
    if (kb < 1024) return '${kb.toStringAsFixed(1)} KB';
    return '${(kb / 1024).toStringAsFixed(2)} MB';
  }

  Future<void> _fetchDocument() async {
    final referenceId = widget.record.referenceId;
    if (referenceId == null || referenceId.isEmpty || _loading) return;
    setState(() {
      _loading = true;
      _errorMessage = null;
      _webViewError = null;
    });
    try {
      final result = widget.documentLoader != null
          ? await widget.documentLoader!(referenceId)
          : await ref
                .read(invoiceListProvider.notifier)
                .loadDocument(referenceId: referenceId);
      if (!mounted) return;
      setState(() {
        _document = result.data;
        _loading = false;
      });
      await _prepareEmbeddedPreview(result.data);
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = financeFailureMessage(error);
        _loading = false;
      });
    }
  }

  Future<void> _prepareEmbeddedPreview(invoice_sdk.InvoiceDocument doc) async {
    await _closePreviewServer();
    if (!mounted) return;
    final bytes = doc.bytes;
    final filename = _suggestedFilename();

    // If a test builder is provided, avoid binding real sockets in widget tests.
    if (widget.pdfViewBuilder != null) {
      setState(() {
        _previewUri = Uri.parse('http://127.0.0.1/preview/$filename');
        _webViewProgress = 1.0;
        _webViewError = null;
      });
      return;
    }

    if (kIsWeb) {
      setState(() {
        _webViewError = 'Web 端暂不支持内嵌 PDF 渲染，请保存或使用外部应用查看。';
      });
      return;
    }

    // Android WebView does not natively render raw application/pdf responses.
    if (defaultTargetPlatform == TargetPlatform.android) {
      await _writeTempPreviewFile(bytes, filename);
      if (!mounted) return;
      setState(() {
        _webViewError = 'Android 端请点击「系统应用打开」或「保存 PDF」查看完整票据文件。';
      });
      return;
    }

    try {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      _previewServer = server;
      unawaited(() async {
        await for (final request in server) {
          request.response.headers.set(
            HttpHeaders.contentTypeHeader,
            doc.mimeType,
          );
          request.response.headers.set(
            'content-disposition',
            'inline; filename="$filename"',
          );
          request.response.headers.set(
            HttpHeaders.cacheControlHeader,
            'no-store',
          );
          request.response.headers.contentLength = bytes.length;
          request.response.add(bytes);
          await request.response.close();
        }
      }());
      final uri = Uri.parse(
        'http://${InternetAddress.loopbackIPv4.address}:${server.port}/$filename',
      );

      final controller = WebViewController();
      await controller.setJavaScriptMode(JavaScriptMode.unrestricted);
      await controller.setNavigationDelegate(
        NavigationDelegate(
          onProgress: (progress) {
            if (!mounted) return;
            setState(() {
              _webViewProgress = (progress.clamp(0, 100)) / 100.0;
            });
          },
          onPageFinished: (_) {
            if (!mounted) return;
            setState(() => _webViewProgress = 1.0);
          },
          onWebResourceError: (error) {
            if (!mounted) return;
            if (error.isForMainFrame ?? true) {
              setState(() {
                _webViewError = '内嵌 PDF 预览加载失败（${error.description}），可使用下方「系统应用打开」查看。';
                _webViewProgress = 1.0;
              });
            }
          },
        ),
      );
      await controller.loadRequest(uri);
      if (!mounted) return;
      setState(() {
        _previewUri = uri;
        _webViewController = controller;
        _webViewError = null;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _webViewError = '内嵌 PDF 预览初始化失败：${runtimeErrorMessage(error)}';
      });
    }
  }

  Future<String?> _writeTempPreviewFile(
    Uint8List bytes,
    String filename,
  ) async {
    try {
      final tempDir = await getTemporaryDirectory();
      final previewDir = Directory(
        '${tempDir.path}${Platform.pathSeparator}thudo_invoice_preview',
      );
      if (!await previewDir.exists()) {
        await previewDir.create(recursive: true);
      }
      final file = File(
        '${previewDir.path}${Platform.pathSeparator}$filename',
      );
      await file.writeAsBytes(bytes, flush: true);
      _tempPreviewPath = file.path;
      return file.path;
    } on Object {
      return null;
    }
  }

  Future<void> _saveToDisk() async {
    final doc = _document;
    if (doc == null) return;
    final filename = _suggestedFilename();
    try {
      final location = await getSaveLocation(suggestedName: filename);
      if (!mounted || location == null || location.path.trim().isEmpty) {
        return;
      }
      final targetPath = location.path.trim();
      await File(targetPath).writeAsBytes(doc.bytes, flush: true);
      if (!mounted) return;
      setState(() => _savedPath = targetPath);
      showThudoToast(context, '已保存电子发票 PDF（${_formatBytes(doc.length)}）');
    } on Object {
      if (!mounted) return;
      showThudoToast(context, '无法保存文件，请检查目标目录权限', isError: true);
    }
  }

  Future<void> _openInExternalApp() async {
    final doc = _document;
    if (doc == null) return;
    final path =
        _savedPath ??
        _tempPreviewPath ??
        await _writeTempPreviewFile(doc.bytes, _suggestedFilename());
    if (path == null || path.isEmpty) {
      if (mounted) {
        showThudoToast(context, '无法创建临时预览文件，请先点击「保存 PDF」', isError: true);
      }
      return;
    }
    final opener = widget.fileOpener ?? openSavedLearnFileOnDesktop;
    final opened = await opener(path);
    if (!mounted) return;
    if (!opened) {
      showThudoToast(context, '无法直接拉起系统 PDF 应用，请点击「保存 PDF」后手动打开', isError: true);
    }
  }

  Future<void> _copyField(String label, String value) async {
    if (value.trim().isEmpty) return;
    await Clipboard.setData(ClipboardData(text: value.trim()));
    if (!mounted) return;
    showThudoToast(context, '已复制$label');
  }

  @override
  Widget build(BuildContext context) {
    final record = widget.record;
    final colors = ThudoColors.of(context);
    final theme = Theme.of(context);
    final title = record.title.isNotEmpty
        ? record.title
        : (record.paymentItem.isNotEmpty ? record.paymentItem : '电子发票');

    return ThudoPageScaffold(
      title: Text(
        title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      actions: [
        if (_document != null) ...[
          ThudoIconButton(
            key: const Key('invoice_preview_save_button'),
            tooltip: '保存 PDF',
            icon: const Icon(Icons.save_alt_rounded, size: 18),
            onPressed: _saveToDisk,
          ),
          ThudoIconButton(
            key: const Key('invoice_preview_external_open_button'),
            tooltip: '系统应用打开',
            icon: const Icon(Icons.open_in_new_rounded, size: 18),
            onPressed: _openInExternalApp,
          ),
        ],
        ThudoIconButton(
          key: const Key('invoice_preview_webview_fallback_button'),
          tooltip: '财务平台网页版',
          icon: const Icon(Icons.open_in_browser_outlined, size: 18),
          onPressed: () => openAuthenticatedWebView(
            context,
            title: '电子发票 · 财务平台',
            url: CampusWebViewRegistry.financePlatformUrl,
            subtitle: '财务服务 · 免登录直达',
          ),
        ),
      ],
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 860;
          final metadataPanel = _buildMetadataPanel(context, colors, theme);
          final previewPanel = _buildPdfPreviewPanel(context, colors, theme);

          if (isWide) {
            return Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    width: 340,
                    child: SingleChildScrollView(child: metadataPanel),
                  ),
                  const SizedBox(width: 14),
                  Expanded(child: previewPanel),
                ],
              ),
            );
          }

          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 240),
                  child: SingleChildScrollView(child: metadataPanel),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: previewPanel,
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildMetadataPanel(
    BuildContext context,
    OverviewColors colors,
    ThemeData theme,
  ) {
    final record = widget.record;
    return ThudoSurface(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Expanded(
                child: Text(
                  formatFinanceCents(record.invoiceAmountCents),
                  style: theme.textTheme.headlineSmall?.copyWith(
                    color: record.redLetter ? colors.danger : colors.primary,
                    fontWeight: FontWeight.w800,
                    fontFeatures: _previewTabularFigures,
                  ),
                ),
              ),
              ThudoStatusPill(
                label: record.redLetter
                    ? '红字票据'
                    : (record.reimbursable ? '可报销' : '已开具'),
                tone: record.redLetter
                    ? ThudoStatusTone.danger
                    : (record.reimbursable
                          ? ThudoStatusTone.success
                          : ThudoStatusTone.primary),
                compact: true,
              ),
            ],
          ),
          const SizedBox(height: 10),
          _PreviewMetaRow(
            label: '账单金额',
            value: formatFinanceCents(record.billAmountCents),
          ),
          _PreviewMetaRow(
            label: '税额',
            value: formatFinanceCents(record.taxAmountCents),
          ),
          if (record.invoiceNo.isNotEmpty)
            _PreviewMetaRow(
              label: '发票号码',
              value: record.invoiceNo,
              onCopy: () => _copyField('发票号码', record.invoiceNo),
            ),
          if (record.businessNo.isNotEmpty)
            _PreviewMetaRow(
              label: '业务编号',
              value: record.businessNo,
              onCopy: () => _copyField('业务编号', record.businessNo),
            ),
          if (record.issuedOn.isNotEmpty)
            _PreviewMetaRow(label: '开票日期', value: record.issuedOn),
          if (record.issuerDepartment.isNotEmpty)
            _PreviewMetaRow(label: '开票单位', value: record.issuerDepartment),
          if (record.paymentItem.isNotEmpty)
            _PreviewMetaRow(label: '收费项目', value: record.paymentItem),
          if (record.kind.isNotEmpty)
            _PreviewMetaRow(label: '票据类型', value: record.kind),
          _PreviewMetaRow(
            label: '报销状态',
            value: record.reimbursable ? '可报销' : '不可报销',
          ),
          if (record.redLetter)
            const _PreviewMetaRow(label: '红字标记', value: '红字冲销票据'),
          if (record.note.isNotEmpty)
            _PreviewMetaRow(label: '备注', value: record.note),
          if (_document != null) ...[
            const SizedBox(height: 10),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 6,
              children: [
                ThudoButton(
                  variant: FButtonVariant.primary,
                  size: FButtonSizeVariant.sm,
                  mainAxisSize: MainAxisSize.min,
                  onPress: _saveToDisk,
                  prefix: const Icon(Icons.save_alt_rounded, size: 15),
                  child: const Text('保存 PDF'),
                ),
                ThudoButton(
                  variant: FButtonVariant.outline,
                  size: FButtonSizeVariant.sm,
                  mainAxisSize: MainAxisSize.min,
                  onPress: _openInExternalApp,
                  prefix: const Icon(Icons.open_in_new_rounded, size: 15),
                  child: const Text('系统应用打开'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPdfPreviewPanel(
    BuildContext context,
    OverviewColors colors,
    ThemeData theme,
  ) {
    final hasReference =
        widget.record.referenceId != null &&
        widget.record.referenceId!.isNotEmpty;

    return ThudoSurface(
      key: const Key('invoice_pdf_preview_panel'),
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: colors.border.withValues(alpha: 0.6),
                ),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.picture_as_pdf_rounded,
                  size: 16,
                  color: colors.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _document != null
                        ? '电子发票 PDF 预览 · ${_formatBytes(_document!.length)}'
                        : '电子发票 PDF 预览',
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                      fontFeatures: _previewTabularFigures,
                    ),
                  ),
                ),
                if (_document != null && _isValidPdfHeader(_document!.bytes))
                  const ThudoStatusPill(
                    label: 'PDF 已就绪',
                    tone: ThudoStatusTone.success,
                    compact: true,
                  ),
              ],
            ),
          ),
          if (_loading || (_webViewProgress > 0 && _webViewProgress < 1.0))
            LinearProgressIndicator(
              minHeight: 2,
              value: _loading ? null : _webViewProgress,
              color: colors.primary,
              backgroundColor: colors.primary.withValues(alpha: 0.12),
            ),
          Expanded(
            child: _buildPreviewBody(context, colors, theme, hasReference),
          ),
        ],
      ),
    );
  }

  Widget _buildPreviewBody(
    BuildContext context,
    OverviewColors colors,
    ThemeData theme,
    bool hasReference,
  ) {
    if (!hasReference && _document == null) {
      return _buildCenteredMessage(
        context,
        colors,
        theme,
        icon: Icons.description_outlined,
        title: '暂无可预览的 PDF 文件',
        subtitle: '该条电子发票暂未返回可下载的电子版文件，可在上方财务平台网页版核实。',
      );
    }

    if (_loading) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ThudoActivityIndicator(size: 24),
            SizedBox(height: 12),
            Text('正在加载电子发票 PDF…'),
          ],
        ),
      );
    }

    if (_errorMessage != null) {
      return _buildCenteredMessage(
        context,
        colors,
        theme,
        icon: Icons.error_outline_rounded,
        title: '电子发票加载失败',
        subtitle: _errorMessage!,
        action: ThudoButton(
          variant: FButtonVariant.primary,
          size: FButtonSizeVariant.sm,
          mainAxisSize: MainAxisSize.min,
          onPress: _fetchDocument,
          prefix: const Icon(Icons.refresh_rounded, size: 15),
          child: const Text('重试加载'),
        ),
      );
    }

    final doc = _document;
    if (doc == null) {
      return _buildCenteredMessage(
        context,
        colors,
        theme,
        icon: Icons.picture_as_pdf_outlined,
        title: '等待加载票据文件',
        subtitle: '点击下方按钮拉取电子发票 PDF 进行 App 内预览。',
        action: ThudoButton(
          variant: FButtonVariant.primary,
          size: FButtonSizeVariant.sm,
          mainAxisSize: MainAxisSize.min,
          onPress: _fetchDocument,
          child: const Text('立即加载 PDF'),
        ),
      );
    }

    if (widget.pdfViewBuilder != null && _previewUri != null) {
      return widget.pdfViewBuilder!(context, _previewUri!, doc.bytes);
    }

    if (_webViewError != null || _webViewController == null) {
      return _buildCenteredMessage(
        context,
        colors,
        theme,
        icon: Icons.picture_as_pdf_rounded,
        title: '已获取电子发票 PDF（${_formatBytes(doc.length)}）',
        subtitle:
            _webViewError ??
            '当前平台暂不支持内嵌 PDF 渲染，可直接保存本地或拉起系统 PDF 阅读器查看。',
        action: Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.center,
          children: [
            ThudoButton(
              variant: FButtonVariant.primary,
              size: FButtonSizeVariant.sm,
              mainAxisSize: MainAxisSize.min,
              onPress: _openInExternalApp,
              prefix: const Icon(Icons.open_in_new_rounded, size: 15),
              child: const Text('系统应用打开'),
            ),
            ThudoButton(
              variant: FButtonVariant.outline,
              size: FButtonSizeVariant.sm,
              mainAxisSize: MainAxisSize.min,
              onPress: _saveToDisk,
              prefix: const Icon(Icons.save_alt_rounded, size: 15),
              child: const Text('保存 PDF'),
            ),
          ],
        ),
      );
    }

    return WebViewWidget(controller: _webViewController!);
  }

  Widget _buildCenteredMessage(
    BuildContext context,
    OverviewColors colors,
    ThemeData theme, {
    required IconData icon,
    required String title,
    required String subtitle,
    Widget? action,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 32, color: colors.muted),
              const SizedBox(height: 10),
              Text(
                title,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.muted,
                  height: 1.45,
                ),
              ),
              if (action != null) ...[
                const SizedBox(height: 14),
                action,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _PreviewMetaRow extends StatelessWidget {
  const _PreviewMetaRow({
    required this.label,
    required this.value,
    this.onCopy,
  });

  final String label;
  final String value;
  final VoidCallback? onCopy;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = ThudoColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 70,
            child: Text(
              label,
              style: theme.textTheme.labelSmall?.copyWith(color: colors.muted),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: theme.textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w500,
                fontFeatures: _previewTabularFigures,
              ),
            ),
          ),
          if (onCopy != null)
            InkWell(
              onTap: onCopy,
              borderRadius: BorderRadius.circular(4),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                child: Icon(
                  Icons.copy_rounded,
                  size: 13,
                  color: colors.muted,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
