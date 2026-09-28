import 'package:tsinghua_kit/read.dart' as provenance;

/// Presentation helpers for SDK read evidence.
///
/// They only re-describe [provenance.ReadMetadata]; source, freshness, and
/// coverage decisions remain owned by the Rust runtime. A partial read must
/// never be rendered as a complete empty result, and a cached value must
/// never be labelled as live.
extension TsinghuaKitReadPresentation<T> on provenance.ReadResult<T> {
  /// Whether the requested collection was fully verified.
  bool get isComplete =>
      metadata.coverage == provenance.ReadCoverage.complete;

  /// Whether the shown value came from any cache rather than a live read.
  bool get fromCache => metadata.source != provenance.ReadSource.live;
}
