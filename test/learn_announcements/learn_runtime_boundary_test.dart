import 'package:flutter_test/flutter_test.dart';
import 'package:shuimuli/data/campus_runtime.dart';

void main() {
  test(
    'maps the Rust announcement session expiry to a recoverable Learn error',
    () {
      expect(
        learnRuntimeErrorMessage(
          StateError('网络学堂公告: learn announcement session has expired'),
        ),
        '学习平台服务会话已过期，请重新建立',
      );
    },
  );

  test('keeps missing Learn session distinct from a malformed response', () {
    expect(
      learnRuntimeErrorMessage(StateError('学习平台服务会话未建立，请重新建立')),
      '学习平台服务会话未建立，请重新建立',
    );
    expect(
      learnRuntimeErrorMessage(StateError('learn course list: malformed JSON')),
      '网络学堂课程暂时无法显示，请稍后重试',
    );
  });

  test(
    'maps Learn todo transport failures without exposing raw diagnostics',
    () {
      expect(
        learnRuntimeErrorMessage(StateError('learn todo transport failed')),
        '网络学堂待办暂时无法显示，请稍后重试',
      );
      expect(
        learnRuntimeErrorMessage(StateError('identity transport failed')),
        isNull,
      );
    },
  );
}
