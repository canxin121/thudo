# 后端验证中的企业微信验证码获取流程

## 目的与边界

本文记录 THYou 后端真实账号验证时，如何从企业微信当前界面取得刚刚发送的二次认证验证码。该流程只服务于 Rust backend-only live runner，不读取 Flutter 会话，不读取旧 Cookie、ticket、CSRF 或浏览器登录状态。

验证码和密码都是一次性敏感输入：不能写入源码、命令行参数、环境变量、聊天、日志、live ledger、剪贴板持久内容或任何文件。后端 Runtime 退出后，内存会话也不能继续声称可复用。

## 启动一次验证批次

先在项目根目录确认计划和编译状态，再只启动一个 runner：

```sh
python3 tools/backend_live.py --status
python3 tools/backend_live.py --plan
python3 tools/backend_live.py --build-only
THYOU_REQUEST_INTERVAL_MS=3000 python3 tools/backend_live.py \
  --credentials-stdin --send-wechat-once
```

实际验证时：

1. 在 runner 的不回显提示中输入校园账号和密码。
2. 初始验证码提示可以留空；不要预填历史验证码。
3. 等待 Rust 输出本次真实挑战已经发送的固定状态，例如 `second_factor_code_requested`，并确认 `send_attempts` 仍为 `1`。
4. 只有收到这个状态后，才从企业微信读取当前消息。
5. 将验证码直接送入当前 runner 的隐藏输入；不要在终端回显或复制到聊天。

主身份登录、Portal 或其他固定服务的二次认证都遵循同一规则。每次新的 `second_factor_code_requested` 都必须重新查看企业微信当前第一条消息，不能跨挑战复用验证码，也不能因为失败自动重发或自动重放一次性请求。

## 在企业微信中定位当前消息

打开企业微信的“公共信息/公共消息”界面。后端刚刚发送的消息应位于列表最前面；只使用本次挑战之后出现的第一条消息，并同时检查用途文字与当前目标服务相符，例如：

```text
验证码: [数字], 用于二次认证登录 WEBVPN, 3 分钟内有效。
验证码: [数字], 用于二次认证登录清华大学信息门户, 3 分钟内有效。
```

上面的 `[数字]` 只是占位符，不是可使用的验证码。旧消息可能仍然可见，不能因为格式相同就选中旧消息。

在当前 macOS 企业微信 CEF 界面中，辅助功能树通常能看到以下结构：

```text
window
└─ AXSplitGroup
   └─ 公共信息对应的 AXSplitGroup
      └─ 消息区域 AXSplitGroup
         └─ AXScrollArea
            └─ AXTable
               └─ row 1
                  └─ AXCell
                     └─ AXTextArea
```

这里的数字索引是一次界面观察结果，不是稳定 API；后续使用时必须先确认窗口标题、消息区域和第一行内容，不能盲目依赖固定索引。目标 `AXTextArea` 的值应同时包含“验证码”和当前服务用途。只在内存中读取该值，并从中提取数字验证码。

## 安全输入方式

推荐的自动化边界是：

```text
企业微信当前第一条 AXTextArea
        ↓ 进程内正则提取数字
当前 runner 的 stdin/TTY
        ↓
Rust Runtime 提交一次性验证码
```

提取过程必须满足：

- 不把 AXTextArea 原文打印到终端；
- 不把提取结果放入文件、环境变量、测试台账或剪贴板；
- 不从 `pbpaste`、通知历史、企业微信本地缓存或旧日志寻找候选验证码；
- 注入前确认 runner 仍然是同一个 fresh backend Runtime，且仍停在验证码提示；
- 注入后等待后端的登录结果，不手动重复提交同一个验证码。

如果需要通过终端 TTY 写入，应先动态查找当前 runner 的 TTY；不要把某次运行的 PID、TTY 路径或验证码硬编码到脚本。写入成功只表示输入已交给 runner，不代表登录或服务 handoff 已经成功。

注意：直接执行 `printf ... > /dev/ttys*` 通常只是向终端的输出方向写入，可能把验证码回显出来，却没有送到正在等待输入的 Python/Rust runner。必须使用启动 runner 时保留的 stdin/PTY 主端通道，并在写入后确认 runner 输出了后续状态。验证码超过消息注明的有效期后，应停止本次 Runtime；不能用同一条旧消息继续尝试。

## 权限与失败处理

优先使用企业微信的辅助功能树读取 `AXTextArea`，不需要截图，也不需要读取企业微信存储。若界面只有图片、没有可访问的正文：

1. 不猜验证码，不使用列表中的旧消息；
2. 检查企业微信窗口是否已经打开“公共信息”；
3. 检查运行终端是否拥有 macOS 辅助功能权限；
4. 若必须使用 OCR，先确认屏幕录制权限，并只在内存中处理当前窗口；
5. 权限未恢复时停止当前一次性认证流程，不自动重发验证码。

验证码过期、用途不匹配、账号登录状态不明确或 runner 已退出时，都不能继续提交。后端明确失败后，保留脱敏的 category/reason；不要手工把 `failed` 或 `blocked` 改成 `passed`。

## 验证完成后的会话规则

验证码通过后，所有基础只读检查必须继续复用同一个 Rust Runtime，并按依赖顺序串行执行。通过的 live case 不重复执行；依赖未满足的 case 记录为 `blocked/dependency`，不增加真实失败尝试次数。

允许的线上检查限于课程、待办、课表、成绩、考试、新闻、图书馆读取、教室读取、电费读取、校园卡账户和交易等只读功能。不要自动执行支付、预约、挂失、修改密码、修改额度、踢设备、断网、TUNet 或 USEREG 状态变更流程。

## 相关入口

- `tools/backend_live.py`：单进程 fresh-login runner 和脱敏 live ledger 入口；
- `rust/examples/backend_live.rs`：后端登录、验证码状态和 live batch 执行；
- `rust/src/api/runtime.rs`：standalone backend Runtime 以及服务 handoff；
- `rust/src/live_validation.rs`：passed、failed、blocked/dependency 的记录契约；
- `.local/backend-live-fresh/results.json`：只保存脱敏结果，不保存凭证或验证码；
- `docs/backend-fresh-login-20260914.md`：fresh Runtime、会话生命周期和线上验收边界。
