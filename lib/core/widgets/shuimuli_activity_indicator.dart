import 'package:flutter/material.dart';

/// Compact progress without implementation text. The accessible name still
/// explains what is loading to screen readers.
class ShuimuliActivityIndicator extends StatelessWidget {
  const ShuimuliActivityIndicator({
    super.key,
    this.size = 20,
    this.label = '正在加载',
  });
  final double size;
  final String label;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: CircularProgressIndicator(strokeWidth: 2, semanticsLabel: label),
  );
}
