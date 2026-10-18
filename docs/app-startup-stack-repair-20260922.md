# macOS Debug 启动栈溢出修复

> 历史工具说明：本文提及的 Shuimuli 后端检查命令/脚本已迁移并退休，不是当前指引；Rust 后端回归与真实只读验收请参照 [TsinghuaKit 后端验收指南](../../TsinghuaKit/docs/backend-check.md)。

用户要求运行 App。首次打开现有 Debug 产物后，进程立即退出；构建和签名通过并不等于启动通过。macOS 报告 `EXC_BAD_ACCESS / SIGBUS`，故障地址位于 2 MiB Tokio worker 的栈保护区，调用链为概览 cache miss → Identity 恢复 → `resume_restored_session` → `telemetry::observe`。

只读反汇编确认 `observe` 的这一实例仅入口栈探测就保留约 368 KiB；原实现只对最外层 observer 进行装箱，内部完整业务 future 仍按值进入计时和 task-local 包装，嵌套恢复时叠加耗尽线程栈。

## 修改与本地证据

在 `rust/src/telemetry.rs` 中先对输入业务 future 使用 `Box::pin`，再建立原有观测包装。只改变 future 的内存布局，没有增大工作线程栈、禁用恢复、清理用户存储、修改 Flutter 展示或调整认证/HTTP/重试边界。

新增两项隔离回归，均使用显式 2 MiB 线程栈及本地 fixture：

- `backend_repair_startup_overview_recovery_fits_default_worker_stack`：旧实现先复现 stack overflow；修复后 cache miss 经过恢复冷却闸门返回明确错误，零请求。
- `backend_repair_startup_worker_stack_keeps_recovery_probe_once_only`：嵌套恢复遇到 loopback 503 后仍返回错误，第一次仅一次前置探测，第二次读取零请求，没有 Identity/OAuth 提交。

本地回归仅执行新增/失败项；2 项通过，历史已通过项未重跑。当前源码指纹 `e5959db312e31b2fa52122e936cc88b9c0445f9c44fc81385f98451a62982b39`，累计 878 passed / 0 failed，其中当前源码 2 项，其他均为历史本地证据。

`cargo fmt --manifest-path rust/Cargo.toml --all -- --check`、`git diff --check`、macOS Debug 构建和严格签名校验通过。桥接接口未变，没有手工修改生成文件。未重建终端验收产物，其旧构建记录不冒充此修复后的二进制。

## 实际启动与边界

修复后仅打开一次 App，确认唯一进程 PID 8851 与屏幕上的 800×632 主窗口；截至 2026-09-22 12:43:54 UTC 已持续运行超过一分钟，没有新增 App 崩溃报告。Rust 脱敏日志显示 App 自己的登录/会话恢复成功；也记录到一次 WebVPN 请求超时，因此启动成功不是所有业务均通过的证据。

没有主动启动额外真实账号验收批次或手动重复认证，没有读取/导出密码、Cookie、ticket、CSRF。修复前的启动只记录到第一个概览操作，故障发生在恢复观测构造阶段；未发现 HTTP 派发记录。修复后正常 App 启动实际发生了自动恢复和业务请求，不能宣称本轮没有真实请求。研究生考试、USEREG 验证码、校外 auth4 等先前未完成的专项线上验证仍未因此完成。

当前产物：`build/macos/Build/Products/Debug/shuimuli.app`。脱敏启动记录：`.local/app-startup-stack-repair-20260922/verification.json`。
